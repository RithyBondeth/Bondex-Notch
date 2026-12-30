import SwiftUI

/// What the peek's marks open into: one row per working agent, saying what it is
/// doing and how long it has been at it.
///
/// This is the other half of the peek. The strip beside the notch answers *who*
/// is working, in as little space as that needs; everything it deliberately
/// leaves out lives here, one hover away, where there is room to show it without
/// truncating. It sits at the top of Home — the default tab — so hovering the
/// notch while an agent is running lands on it without a click.
///
/// Absent entirely when no agent is working, rather than showing an empty state:
/// the panel is measured from its content, so a card with nothing in it would
/// make Home permanently taller for a feature most sessions never trigger.
struct AgentActivityCard: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var agents: AgentActivityService
    @ObservedObject private var usage: AgentUsageService

    init(environment: AppEnvironment) {
        self.environment = environment
        self.agents = environment.agents
        self.usage = environment.agentUsage
    }

    /// The session behind a working agent, from the usage logs: which project
    /// it is in and which model it is running. Prefers an exact session-ID or
    /// project match when concurrent sessions of the same agent are running,
    /// falling back to the provider's newest recent session.
    private func session(for agent: AgentActivity) -> AgentSession? {
        guard let provider = UsageProvider(rawValue: agent.kind.id) else { return nil }
        let now = Date()
        let recent = usage.snapshot.sessions.filter {
            $0.provider == provider && now.timeIntervalSince($0.lastActivity) < 15 * 60
        }
        if let sessionID = agent.sessionID,
           let exact = recent.first(where: { $0.id.lowercased() == "\(provider.rawValue):\(sessionID)" }) {
            return exact
        }
        if let project = agent.project,
           let matchingProject = recent.first(where: { $0.project == project }) {
            return matchingProject
        }
        return recent.first
    }

    /// Beyond this the card stops listing and starts counting.
    ///
    /// The panel is measured from its content, so an unbounded list would push
    /// Home past the height ceiling and get silently cut off at the bottom —
    /// which reads as a padding bug rather than as clipping, and takes the media
    /// row and the gauges with it. Three is chosen because it covers every
    /// plausible session (a couple of agents plus one more) while keeping the
    /// worst case a fixed, known height.
    private static let maximumRows = 3

    private var visible: [AgentActivity] { Array(agents.active.prefix(Self.maximumRows)) }
    private var overflow: Int { max(agents.active.count - Self.maximumRows, 0) }

    private var hasAttention: Bool { visible.contains(where: \.needsAttention) }

    var body: some View {
        VStack(spacing: 7) {
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, agent in
                if index > 0 {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 1)
                }
                row(agent)
            }

            if overflow > 0 {
                Text("+\(overflow) more working")
                    .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .notchCard(padding: Theme.compactCardPadding, tint: hasAttention ? Theme.attention : nil)
        .animation(Motion.ambient, value: hasAttention)
    }

    private func row(_ agent: AgentActivity) -> some View {
        AgentActivityRowButton(
            agent: agent,
            session: session(for: agent),
            hostAppName: agents.hostAppName(for: agent),
            onFocus: { _ = environment.focusAgent(agent) }
        )
    }
}

private struct AgentActivityRowButton: View {
    let agent: AgentActivity
    let session: AgentSession?
    let hostAppName: String?
    let onFocus: () -> Void

    @State private var isHovering = false

    private var focusHint: String {
        if let hostAppName {
            return "Jump to \(hostAppName)"
        }
        return "Jump to \(agent.kind.displayName)"
    }

    var body: some View {
        Button(action: onFocus) {
            HStack(spacing: 10) {
                // The same mark the peek was showing a moment ago, spinning only
                // while a hook reports real work.
                AgentOrb(
                    kind: agent.kind,
                    size: 26,
                    isAnimating: agent.isHookReported,
                    needsAttention: agent.needsAttention
                )

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(agent.kind.displayName)
                            .font(.system(size: Theme.TextSize.title, weight: .semibold))
                            .foregroundStyle(Theme.primaryText)
                            .lineLimit(1)
                            .fixedSize()
                        if let project = agent.project ?? session?.project {
                            Text(project)
                                .font(.system(size: Theme.TextSize.body, weight: .medium))
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if let model = session?.model {
                            Text(AgentModelName.display(model))
                                .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                                .foregroundStyle(agent.kind.tint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(agent.kind.tint.opacity(0.15)))
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }

                    // What it is doing, when the agent bothered to say. This is the
                    // part no heuristic could ever have recovered, and it is the
                    // reason the signal file carries a payload at all.
                    Text(agent.status ?? (agent.needsAttention ? "Waiting for you" : "Working"))
                        .font(.system(
                            size: Theme.TextSize.footnote,
                            weight: agent.needsAttention ? .medium : .regular
                        ))
                        .foregroundStyle(agent.needsAttention ? Theme.attention : Theme.secondaryText)
                        .lineLimit(1)
                        // Middle, not tail: "Editing PeekView.swift" cut at the tail
                        // becomes "Editing…", which drops the only word worth
                        // showing.
                        .truncationMode(.middle)
                }

                Spacer(minLength: 4)

                // The clock is why this is worth opening: "Claude is working" is
                // something the peek already told you, and "for 6:20" is what tells
                // you whether to go and look. One tick a second — the panel is only
                // on screen while you are looking at it, and a seconds clock gains
                // nothing from finer steps.
                if agent.needsAttention {
                    Text("Needs you")
                        .font(.system(size: Theme.TextSize.caption, weight: .semibold))
                        .foregroundStyle(Theme.attention)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Theme.attention.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(Theme.attention.opacity(0.3), lineWidth: 0.7))
                        .fixedSize()
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        Text(agent.elapsed(at: timeline.date).clockString)
                            .font(.system(size: Theme.TextSize.body, weight: .medium).monospacedDigit())
                            .foregroundStyle(agent.kind.tint)
                            .fixedSize()
                    }
                }

                if isHovering {
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(agent.needsAttention ? Theme.attention : Theme.secondaryText)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                    .fill(
                        agent.needsAttention
                            ? Theme.attention.opacity(isHovering ? 0.14 : 0.08)
                            : Color.white.opacity(isHovering ? 0.075 : 0)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                    .strokeBorder(
                        agent.needsAttention
                            ? Theme.attention.opacity(isHovering ? 0.34 : 0.22)
                            : Color.white.opacity(isHovering ? 0.10 : 0),
                        lineWidth: 0.7
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
        }
        .buttonStyle(NotchTileButtonStyle(pressedScale: 0.985))
        .onHover { isHovering = $0 }
        .animation(Motion.hover, value: isHovering)
        .help(focusHint)
        .accessibilityHint("Brings the app running \(agent.kind.displayName) to the front")
    }
}
