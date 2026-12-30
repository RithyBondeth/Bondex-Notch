import Darwin
import Foundation
import IOKit.ps

struct SystemSnapshot: Equatable, Sendable {
    var cpuUsage: Double = 0            // 0...1
    var memoryUsed: UInt64 = 0          // bytes
    var memoryTotal: UInt64 = 0
    var memoryPressure: Double = 0      // 0...1
    var batteryLevel: Double?           // 0...1, nil on desktops
    var isCharging = false
    var isPluggedIn = false
    var minutesRemaining: Int?
    var downloadRate: Double = 0        // bytes/sec
    var uploadRate: Double = 0

    var memoryFraction: Double {
        guard memoryTotal > 0 else { return 0 }
        return Double(memoryUsed) / Double(memoryTotal)
    }
}

/// Samples CPU, memory, power and network throughput.
///
/// Power-source transitions (`startPowerMonitoring`) are purely event-driven via
/// `IOPSNotificationCreateRunLoopSource` — zero polling wakeups — so battery HUD
/// alerts and Smart Profile power rules never force periodic CPU/memory/network
/// sampling while the System gauges are off screen.
@MainActor
final class SystemMetricsService: ObservableObject {

    nonisolated static let historyCapacity = 24

    @Published private(set) var snapshot = SystemSnapshot()
    /// Lightweight rolling histories populated strictly while the System panel
    /// is visible — zero idle memory growth or background work when closed.
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var memoryHistory: [Double] = []
    @Published private(set) var downloadHistory: [Double] = []
    @Published private(set) var uploadHistory: [Double] = []

    var isPollingMetrics: Bool { timer != nil }
    var isMonitoringPower: Bool { powerRunLoopSource != nil }

    private var timer: Timer?
    private var warmupWorkItem: DispatchWorkItem?
    private var powerRunLoopSource: CFRunLoopSource?
    private let sampler = MetricsSampler()
    private let queue = DispatchQueue(label: "com.bondex.notch.metrics", qos: .utility)
    private let events: EventCenter
    private var didWarnLowBattery = false
    private var metricsGeneration = 0
    private var powerGeneration = 0

    init(events: EventCenter) {
        self.events = events
    }

    // MARK: Event-driven power monitoring

    /// Watches AC power / battery state changes via IOKit notifications with
    /// zero timer wakeups. Safe to keep running all day for System HUD battery
    /// transitions and Smart Profile power rules.
    func startPowerMonitoring() {
        guard powerRunLoopSource == nil else { return }
        powerGeneration &+= 1
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let service = Unmanaged<SystemMetricsService>
                .fromOpaque(context)
                .takeUnretainedValue()
            onMainActor { service.samplePowerOnly() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerRunLoopSource = source
        }
        samplePowerOnly()
    }

    func stopPowerMonitoring() {
        powerGeneration &+= 1
        if let source = powerRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            powerRunLoopSource = nil
        }
    }

    private func samplePowerOnly() {
        let generation = powerGeneration
        let sampler = self.sampler
        queue.async { [weak self] in
            let power = sampler.samplePower()
            onMainActor {
                guard let self, self.powerGeneration == generation else { return }
                var next = self.snapshot
                next.batteryLevel = power.batteryLevel
                next.isCharging = power.isCharging
                next.isPluggedIn = power.isPluggedIn
                next.minutesRemaining = power.minutesRemaining
                if next != self.snapshot {
                    self.apply(next, recordHistory: false)
                }
            }
        }
    }

    // MARK: Full metrics polling (only when visible)

    /// Idempotent: an extra sample moments after the last one measures CPU and
    /// network over a sliver of time and reports noise.
    func start(interval: TimeInterval = 2.0) {
        guard timer == nil else { return }
        metricsGeneration &+= 1
        sample()

        // CPU and network throughput are deltas between two readings. When
        // polling starts as the user opens the System tab, take one quick
        // second sample so live numbers appear right away instead of sitting
        // at 0% for the first full interval.
        if interval >= 1.0 {
            let work = DispatchWorkItem { [weak self] in
                self?.warmupWorkItem = nil
                self?.sample()
            }
            warmupWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }

        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            onMainActor { self?.sample() }
        }
        timer.tolerance = interval * 0.2
        // `.common` keeps sampling alive while a menu or drag tracking loop runs.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        metricsGeneration &+= 1
        warmupWorkItem?.cancel()
        warmupWorkItem = nil
        timer?.invalidate()
        timer = nil
    }

    private func sample() {
        let sampler = self.sampler
        let generation = metricsGeneration
        queue.async { [weak self] in
            let next = sampler.sample()
            onMainActor {
                guard let self, self.metricsGeneration == generation else { return }
                self.apply(next, recordHistory: true)
            }
        }
    }

    private func apply(_ next: SystemSnapshot, recordHistory: Bool) {
        snapshot = next
        if recordHistory {
            cpuHistory = Self.appendingHistory(cpuHistory, value: next.cpuUsage)
            memoryHistory = Self.appendingHistory(memoryHistory, value: next.memoryFraction)
            downloadHistory = Self.appendingHistory(downloadHistory, value: next.downloadRate)
            uploadHistory = Self.appendingHistory(uploadHistory, value: next.uploadRate)
        }
        checkBatteryWarning(next)
    }

    nonisolated static func appendingHistory(
        _ current: [Double],
        value: Double,
        capacity: Int = historyCapacity
    ) -> [Double] {
        guard capacity > 0 else { return [] }
        let safe = value.isFinite ? max(value, 0) : 0
        var updated = current
        updated.append(safe)
        if updated.count > capacity {
            updated.removeFirst(updated.count - capacity)
        }
        return updated
    }

    /// Seeds deterministic sparkline histories for offscreen preview renders.
    func seedHistoryForPreview(
        cpu: [Double],
        memory: [Double],
        download: [Double],
        upload: [Double]
    ) {
        cpuHistory = Array(cpu.suffix(Self.historyCapacity))
        memoryHistory = Array(memory.suffix(Self.historyCapacity))
        downloadHistory = Array(download.suffix(Self.historyCapacity))
        uploadHistory = Array(upload.suffix(Self.historyCapacity))
    }

    /// Throughput between two summed counter readings.
    ///
    /// `if_data`'s byte counters are 32-bit, so each interface's wraps every
    /// 4 GB, and the sum also drops whenever an interface goes away (a VPN
    /// disconnecting, Wi-Fi handing over, sleep). A drop is not negative
    /// traffic, and the wrapping subtraction this used to do turned it into a
    /// rate near 2^64 bytes/s — which the System tab then converted to `Int64`
    /// and crashed on. A sample where the total went down is skipped instead.
    nonisolated static func networkRate(
        from previous: UInt64,
        to current: UInt64,
        over elapsed: TimeInterval
    ) -> Double {
        guard elapsed > 0, current >= previous else { return 0 }
        return Double(current - previous) / elapsed
    }

    private func checkBatteryWarning(_ next: SystemSnapshot) {
        guard let level = next.batteryLevel else { return }
        if level <= 0.15, !next.isPluggedIn, !didWarnLowBattery {
            didWarnLowBattery = true
            events.post(NotchEvent(
                kind: .system,
                title: "Low Battery",
                subtitle: "\(Int(level * 100))% remaining"
            ))
        } else if level > 0.25 || next.isPluggedIn {
            didWarnLowBattery = false
        }
    }
}

/// The actual sampling. Isolated from the main actor and free of shared mutable
/// state apart from the deltas it needs to compute rates.
private final class MetricsSampler: @unchecked Sendable {

    private let lock = NSLock()
    private var previousCPUTicks: [UInt32] = []
    private var previousNetBytes: (input: UInt64, output: UInt64)?
    private var previousNetSampleAt: Date?

    func samplePower() -> SystemSnapshot {
        var snapshot = SystemSnapshot()
        applyPower(to: &snapshot)
        return snapshot
    }

    func sample() -> SystemSnapshot {
        lock.lock()
        defer { lock.unlock() }

        var snapshot = SystemSnapshot()
        snapshot.cpuUsage = readCPUUsage()
        let memory = readMemory()
        snapshot.memoryUsed = memory.used
        snapshot.memoryTotal = memory.total
        snapshot.memoryPressure = memory.pressure
        applyPower(to: &snapshot)
        applyNetwork(to: &snapshot)
        return snapshot
    }

    // MARK: CPU

    /// Aggregate busy fraction across all cores, measured as a delta of the
    /// per-core tick counters between samples.
    private func readCPUUsage() -> Double {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &info,
            &infoCount
        )
        guard result == KERN_SUCCESS, let info else { return 0 }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(UInt(bitPattern: info)),
                vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            )
        }

        var ticks: [UInt32] = []
        ticks.reserveCapacity(Int(cpuCount) * Int(CPU_STATE_MAX))
        for index in 0..<Int(cpuCount) * Int(CPU_STATE_MAX) {
            ticks.append(UInt32(bitPattern: info[index]))
        }

        defer { previousCPUTicks = ticks }
        guard previousCPUTicks.count == ticks.count else { return 0 }

        var busy: Double = 0
        var total: Double = 0
        for core in 0..<Int(cpuCount) {
            let base = core * Int(CPU_STATE_MAX)
            let user = delta(ticks, previousCPUTicks, base + Int(CPU_STATE_USER))
            let system = delta(ticks, previousCPUTicks, base + Int(CPU_STATE_SYSTEM))
            let nice = delta(ticks, previousCPUTicks, base + Int(CPU_STATE_NICE))
            let idle = delta(ticks, previousCPUTicks, base + Int(CPU_STATE_IDLE))
            busy += user + system + nice
            total += user + system + nice + idle
        }
        guard total > 0 else { return 0 }
        return min(max(busy / total, 0), 1)
    }

    private func delta(_ current: [UInt32], _ previous: [UInt32], _ index: Int) -> Double {
        Double(current[index] &- previous[index])
    }

    // MARK: Memory

    private func readMemory() -> (used: UInt64, total: UInt64, pressure: Double) {
        let total = ProcessInfo.processInfo.physicalMemory

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total, 0) }

        var rawPageSize: vm_size_t = 0
        let pageSize: UInt64 = host_page_size(mach_host_self(), &rawPageSize) == KERN_SUCCESS
            ? UInt64(rawPageSize)
            : UInt64(getpagesize())
        // Matches how Activity Monitor reports "Memory Used".
        let used = (UInt64(stats.active_count)
                    + UInt64(stats.wire_count)
                    + UInt64(stats.compressor_page_count)) * pageSize

        let pressure = total > 0 ? min(Double(used) / Double(total), 1) : 0
        return (used, total, pressure)
    }

    // MARK: Power

    private func applyPower(to snapshot: inout SystemSnapshot) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            guard description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }

            if let current = description[kIOPSCurrentCapacityKey] as? Int,
               let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 {
                snapshot.batteryLevel = Double(current) / Double(max)
            }
            snapshot.isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
            snapshot.isPluggedIn =
                (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue

            let remaining = snapshot.isPluggedIn
                ? description[kIOPSTimeToFullChargeKey] as? Int
                : description[kIOPSTimeToEmptyKey] as? Int
            // -1 means "still calculating".
            if let remaining, remaining > 0 { snapshot.minutesRemaining = remaining }
            break
        }
    }

    // MARK: Network

    /// Throughput derived from the byte counters of every up, non-loopback
    /// interface.
    private func applyNetwork(to snapshot: inout SystemSnapshot) {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0, let first = addresses else { return }
        defer { freeifaddrs(addresses) }

        var input: UInt64 = 0
        var output: UInt64 = 0

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            defer { pointer = current.pointee.ifa_next }

            let flags = Int32(current.pointee.ifa_flags)
            guard flags & IFF_UP == IFF_UP, flags & IFF_LOOPBACK == 0 else { continue }
            guard current.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK) else { continue }
            guard let data = current.pointee.ifa_data?
                .assumingMemoryBound(to: if_data.self) else { continue }

            input += UInt64(data.pointee.ifi_ibytes)
            output += UInt64(data.pointee.ifi_obytes)
        }

        let now = Date()
        if let previous = previousNetBytes, let previousAt = previousNetSampleAt {
            let elapsed = now.timeIntervalSince(previousAt)
            if elapsed > 0.05 {
                snapshot.downloadRate = SystemMetricsService.networkRate(
                    from: previous.input, to: input, over: elapsed
                )
                snapshot.uploadRate = SystemMetricsService.networkRate(
                    from: previous.output, to: output, over: elapsed
                )
            }
        }
        previousNetBytes = (input, output)
        previousNetSampleAt = now
    }
}
