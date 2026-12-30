import AppKit
import CoreAudio
import Darwin
import Foundation

/// Detects which macOS applications are actively outputting audio right now
/// using CoreAudio's public per-process API (`kAudioProcessPropertyIsRunningOutput`).
///
/// Requires zero permissions and resolves nested helper processes (such as
/// Chromium / ArcCore / Dia GPU and audio helpers, or Safari WebKit content
/// processes) back to their owning browser `.app` bundle identifier.
enum BrowserAudioMonitor {

    /// Returns the lowercased bundle identifiers of every app currently
    /// outputting audio. Safe to call off the main thread.
    nonisolated static func activeOutputBundleIdentifiers(
        runningBundleIDs: Set<String> = []
    ) -> Set<String> {
        guard let processes = PrivacyActivityService.audioProcessObjectIDs() else {
            return []
        }
        var active = Set<String>()
        for process in processes {
            guard isRunningOutput(process) else { continue }
            if let pid = processID(of: process), pid > 0,
               let resolved = resolveOwningBundleID(pid: pid) {
                active.insert(resolved.lowercased())
            }
            if let rawBundleID = bundleID(of: process), !rawBundleID.isEmpty {
                let lowered = rawBundleID.lowercased()
                active.insert(lowered)
                if let mapped = mappedBrowserBundleID(
                    forHelperBundleID: lowered,
                    runningBundleIDs: runningBundleIDs
                ) {
                    active.insert(mapped.lowercased())
                }
            }
        }
        return active
    }

    /// Maps system-hosted browser audio helper bundle IDs (such as Safari's
    /// WebKit GPU/WebContent XPC processes or Chromium helper bundles whose
    /// executable path is outside the main app) to the owning browser bundle ID.
    nonisolated static func mappedBrowserBundleID(
        forHelperBundleID helperID: String,
        runningBundleIDs: Set<String>
    ) -> String? {
        let lower = helperID.lowercased()
        if lower == "com.apple.webkit.gpu" || lower == "com.apple.webkit.webcontent" {
            if runningBundleIDs.isEmpty
                || runningBundleIDs.contains(MediaApp.safari.bundleIdentifier.lowercased()) {
                return MediaApp.safari.bundleIdentifier
            }
        }
        if lower.hasPrefix("company.thebrowser.browser.helper") {
            let dia = MediaApp.dia.bundleIdentifier.lowercased()
            let arc = MediaApp.arc.bundleIdentifier.lowercased()
            let diaRunning = runningBundleIDs.contains(dia)
            let arcRunning = runningBundleIDs.contains(arc)
            if diaRunning && !arcRunning { return MediaApp.dia.bundleIdentifier }
            if arcRunning && !diaRunning { return MediaApp.arc.bundleIdentifier }
        }
        return nil
    }

    private nonisolated static func resolveOwningBundleID(pid: pid_t) -> String? {
        if let path = executablePath(of: pid),
           let appURL = AgentActivityService.enclosingAppBundleURL(forExecutablePath: path),
           let bundleID = Bundle(url: appURL)?.bundleIdentifier {
            return bundleID
        }
        return AgentActivityService.hostAppBundleIdentifier(startingFrom: pid)
    }

    private nonisolated static func executablePath(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
    }

    private nonisolated static func isRunningOutput(_ process: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(
            process, &address, 0, nil, &size, &running
        ) == noErr && running != 0
    }

    private nonisolated static func processID(of process: AudioObjectID) -> pid_t? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(
            process, &address, 0, nil, &size, &pid
        ) == noErr else { return nil }
        return pid
    }

    private nonisolated static func bundleID(of process: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(process, &address) else { return nil }
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(
            process, &address, 0, nil, &size, &unmanaged
        ) == noErr,
              let value = unmanaged?.takeRetainedValue() as String? else { return nil }
        return value
    }
}
