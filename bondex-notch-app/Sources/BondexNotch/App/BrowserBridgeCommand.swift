import AppKit
import Darwin
import Foundation

/// `--browser-bridge`: Native Messaging host process launched directly by
/// Chromium browsers (Dia, Chrome, Arc, Brave, Edge, Vivaldi, Opera) and
/// Firefox when the Bondex Companion Extension connects.
///
/// Speaks the standard 4-byte little-endian length-prefixed JSON protocol over
/// `stdin`/`stdout`, publishes track state into `~/.bondex-notch/media/states/`
/// and relays commands from `~/.bondex-notch/media/commands/` back to the
/// browser extension in real time via `DispatchSource`.
enum BrowserBridgeCommand {

    static let maximumFrameBytes = 1_048_576

    static func run(
        rootDirectory: URL = BrowserExtensionMediaService.rootDirectory
    ) -> Int32 {
        let pid = getpid()
        let sessionID = "bridge-\(pid)"
        let hostBundleID = AgentActivityService.hostAppBundleIdentifier(startingFrom: pid)
            ?? "com.bondex.browser"
        let hostName = MediaApp.matching(bundleIdentifier: hostBundleID)?.displayName
            ?? appName(forBundleIdentifier: hostBundleID)
            ?? "Browser"

        let statesDir = BrowserExtensionMediaService.statesDirectory(root: rootDirectory)
        let commandsDir = BrowserExtensionMediaService.commandsDirectory(root: rootDirectory)
        try? FileManager.default.createDirectory(at: statesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: commandsDir, withIntermediateDirectories: true)

        let stateURL = statesDir.appendingPathComponent("\(sessionID).json")
        let commandURL = commandsDir.appendingPathComponent("\(sessionID).json")

        let writer = NativeMessageWriter(handle: .standardOutput)
        let commandWatcher = CommandDirectoryWatcher(
            directory: commandsDir,
            commandFile: commandURL,
            onCommand: { data in
                _ = writer.write(data)
            }
        )
        commandWatcher.start()

        defer {
            commandWatcher.stop()
            try? FileManager.default.removeItem(at: stateURL)
            try? FileManager.default.removeItem(at: commandURL)
        }

        var state = BrowserBridgeState(
            sessionID: sessionID,
            pid: pid,
            browserBundleID: hostBundleID,
            browserName: hostName,
            track: nil,
            updatedAt: Date()
        )
        writeState(state, to: stateURL)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        while let frame = readNativeMessage(from: .standardInput) {
            guard let object = (try? JSONSerialization.jsonObject(with: frame)) as? [String: Any],
                  let type = object["type"] as? String
            else { continue }

            switch type {
            case "hello":
                if let hint = cleanString(object["browserName"], limit: 40),
                   state.browserBundleID == "com.bondex.browser" {
                    state.browserName = hint
                }
                state.updatedAt = Date()
                writeState(state, to: stateURL)
                _ = writer.write(Data(#"{"type":"ack","version":1}"#.utf8))

            case "state":
                state.track = parseTrack(object["track"] as? [String: Any])
                state.updatedAt = Date()
                writeState(state, to: stateURL)

            case "ping":
                state.updatedAt = Date()
                writeState(state, to: stateURL)
                _ = writer.write(Data(#"{"type":"pong"}"#.utf8))

            default:
                break
            }
        }

        return 0
    }

    // MARK: Native Messaging framing

    /// Encodes a JSON payload into a Native Messaging frame (4-byte LE length + body).
    static func encodeFrame(_ payload: Data) -> Data? {
        guard !payload.isEmpty, payload.count <= maximumFrameBytes else { return nil }
        var length = UInt32(payload.count).littleEndian
        var frame = Data(bytes: &length, count: 4)
        frame.append(payload)
        return frame
    }

    /// Decodes the first Native Messaging frame from `data`, returning the JSON
    /// payload and total bytes consumed, or `nil` when incomplete/invalid.
    static func decodeFrame(from data: Data) -> (payload: Data, consumed: Int)? {
        guard data.count >= 4 else { return nil }
        let length = data.withUnsafeBytes { raw -> UInt32 in
            UInt32(littleEndian: raw.loadUnaligned(as: UInt32.self))
        }
        guard length > 0, length <= UInt32(maximumFrameBytes) else { return nil }
        let total = 4 + Int(length)
        guard data.count >= total else { return nil }
        return (data.subdata(in: 4..<total), total)
    }

    private static func readNativeMessage(from handle: FileHandle) -> Data? {
        guard let header = readExact(4, from: handle) else { return nil }
        let length = header.withUnsafeBytes { raw -> UInt32 in
            UInt32(littleEndian: raw.loadUnaligned(as: UInt32.self))
        }
        guard length > 0, length <= UInt32(maximumFrameBytes) else { return nil }
        return readExact(Int(length), from: handle)
    }

    private static func readExact(_ count: Int, from handle: FileHandle) -> Data? {
        var buffer = Data()
        buffer.reserveCapacity(count)
        while buffer.count < count {
            let remaining = count - buffer.count
            guard let chunk = try? handle.read(upToCount: remaining), !chunk.isEmpty else {
                return nil
            }
            buffer.append(chunk)
        }
        return buffer
    }

    // MARK: Parsing & Persistence

    static func parseTrack(_ raw: [String: Any]?) -> BrowserBridgeTrack? {
        guard let raw,
              let title = cleanString(raw["title"], limit: 240),
              !title.isEmpty
        else { return nil }

        let artist = cleanString(raw["artist"], limit: 160) ?? ""
        let album = cleanString(raw["album"], limit: 160) ?? ""
        let isPlaying = (raw["isPlaying"] as? Bool) ?? false
        let duration = doubleValue(raw["duration"]) ?? 0
        let position = doubleValue(raw["position"]) ?? 0
        let artworkURL = cleanString(raw["artworkURL"], limit: 1_024)
        let pageURL = cleanString(raw["pageURL"], limit: 1_024)
        let tabID = (raw["tabID"] as? NSNumber)?.intValue
        let sampledAt: Date
        if let ts = doubleValue(raw["sampledAt"]), ts > 0 {
            sampledAt = Date(timeIntervalSince1970: ts > 1e12 ? ts / 1_000 : ts)
        } else {
            sampledAt = Date()
        }

        return BrowserBridgeTrack(
            title: title,
            artist: artist,
            album: album,
            isPlaying: isPlaying,
            duration: duration.isFinite && duration > 0 ? duration : 0,
            position: position.isFinite && position >= 0 ? position : 0,
            artworkURL: artworkURL,
            pageURL: pageURL,
            tabID: tabID,
            sampledAt: sampledAt
        )
    }

    private static func writeState(_ state: BrowserBridgeState, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func appName(forBundleIdentifier bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return url.deletingPathExtension().lastPathComponent
    }

    private static func cleanString(_ value: Any?, limit: Int) -> String? {
        guard let raw = value as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(limit))
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite
        else { return nil }
        return number.doubleValue
    }
}

private final class NativeMessageWriter: @unchecked Sendable {
    private let handle: FileHandle
    private let lock = NSLock()

    init(handle: FileHandle) {
        self.handle = handle
    }

    @discardableResult
    func write(_ payload: Data) -> Bool {
        guard let frame = BrowserBridgeCommand.encodeFrame(payload) else { return false }
        lock.lock()
        defer { lock.unlock() }
        do {
            try handle.write(contentsOf: frame)
            return true
        } catch {
            return false
        }
    }
}

private final class CommandDirectoryWatcher: @unchecked Sendable {
    private let directory: URL
    private let commandFile: URL
    private let onCommand: @Sendable (Data) -> Void
    private let queue = DispatchQueue(label: "com.bondex.notch.bridge.commands", qos: .userInitiated)
    private var source: DispatchSourceFileSystemObject?

    init(directory: URL, commandFile: URL, onCommand: @escaping @Sendable (Data) -> Void) {
        self.directory = directory
        self.commandFile = commandFile
        self.onCommand = onCommand
    }

    func start() {
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let dispatchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename],
            queue: queue
        )
        dispatchSource.setEventHandler { [weak self] in
            self?.drainCommandFile()
        }
        dispatchSource.setCancelHandler {
            close(fd)
        }
        source = dispatchSource
        dispatchSource.resume()
        drainCommandFile()
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    private func drainCommandFile() {
        guard FileManager.default.fileExists(atPath: commandFile.path),
              let data = try? Data(contentsOf: commandFile)
        else { return }
        try? FileManager.default.removeItem(at: commandFile)
        guard let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = payload["action"] as? String
        else { return }

        var outgoing: [String: Any] = ["type": "command", "action": action]
        if let position = payload["position"] as? Double {
            outgoing["position"] = position
        }
        if let encoded = try? JSONSerialization.data(withJSONObject: outgoing) {
            onCommand(encoded)
        }
    }
}
