import SwiftUI

struct FileActivityWidget: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var service: FileActivityService
    @ObservedObject private var settings: SettingsStore

    init(environment: AppEnvironment) {
        self.environment = environment
        self.service = environment.files
        self.settings = environment.settings
    }

    private var accent: Color { settings.effectiveAccentColor }

    var body: some View {
        if service.accessDenied {
            EmptyStateView(
                systemImage: "folder.badge.questionmark",
                title: "\(service.watchedFolderName) folder not readable",
                subtitle: "Grant access in System Settings ›\nPrivacy & Security › Files and Folders."
            )
        } else if service.activities.isEmpty {
            EmptyStateView(
                systemImage: "arrow.down.circle",
                title: "No recent transfers",
                subtitle: "Transfers in \(service.watchedFolderName) appear here as they arrive."
            )
        } else {
            list
        }
    }

    private var list: some View {
        VStack(spacing: 6) {
            NotchListHeader(
                "\(service.activities.count) transfer\(service.activities.count == 1 ? "" : "s")"
            ) {
                if service.hasFinished {
                    NotchTextButton("Clear finished") { service.clearFinished() }
                }
            }

            ScrollingStack(spacing: 6) {
                ForEach(service.activities) { activity in
                    row(activity)
                }
            }
        }
    }

    private func row(_ activity: FileActivity) -> some View {
        HStack(spacing: 9) {
            Image(nsImage: activity.icon)
                .resizable()
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(activity.displayName)
                    .font(.system(size: Theme.TextSize.body, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if activity.isComplete {
                    Text(activity.byteCount.formattedBytes)
                        .font(.system(size: Theme.TextSize.caption))
                        .foregroundStyle(Theme.tertiaryText)
                } else {
                    // No public API reports a download's expected total size,
                    // so progress is shown as bytes received plus live rate
                    // rather than a percentage that would have to be invented.
                    HStack(spacing: 5) {
                        Text(activity.byteCount.formattedBytes)
                        if activity.bytesPerSecond > 1024 {
                            Text("· \(Int64(activity.bytesPerSecond).formattedBytes)/s")
                        }
                    }
                    .font(.system(size: Theme.TextSize.caption).monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                }
            }

            Spacer(minLength: 4)

            if activity.isComplete {
                NotchButton(systemImage: "magnifyingglass", size: 10, tint: Theme.secondaryText) {
                    service.reveal(activity)
                }
                .accessibilityLabel("Reveal \(activity.displayName) in Finder")
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(accent)
            }
        }
        .notchRow()
    }
}
