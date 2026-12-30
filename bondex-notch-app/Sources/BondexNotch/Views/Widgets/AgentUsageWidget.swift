import SwiftUI

/// The Agents tab: plan limits, API-equivalent spend, recent sessions and a
/// breakdown for Claude Code and Codex, read from their local logs.
///
/// Laid out as a small dashboard — two provider cards, spend beside the
/// sessions, then trend, projects or models — and measured from its content
/// like Home, so the panel is exactly as tall as what it shows. Every card has
/// a bounded height (a provider shows at most three limit rows, sessions and
/// breakdowns at most three lines), which keeps the worst case inside the
/// panel's height ceiling.
struct AgentUsageWidget: View {

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var usage: AgentUsageService
    @ObservedObject private var settings: SettingsStore
    @ObservedObject private var agents: AgentActivityService

    /// Not persisted: each opening starts on the trend, which is the view that
    /// answers "how much today" at a glance.
    @State private var breakdown: UsageBreakdown = .trend

    /// `breakdown` exists for the preview tool, which renders each view.
    init(environment: AppEnvironment, breakdown: UsageBreakdown = .trend) {
        self.environment = environment
        self.usage = environment.agentUsage
        self.settings = environment.settings
        self.agents = environment.agents
        _breakdown = State(initialValue: breakdown)
    }

    private var snapshot: AgentUsageSnapshot { usage.snapshot }
    private var range: UsageRange { settings.preferences.agentUsageRange }

    var body: some View {
        Group {
            if snapshot.scannedAt == nil {
                loading
            } else if snapshot.visibleProviders.isEmpty {
                EmptyStateView(
                    systemImage: "cpu",
                    title: "No agent usage yet",
                    subtitle: "Claude Code, Codex, and Antigravity usage on this Mac appears here. Nothing leaves your device."
                )
            } else {
                dashboard
            }
        }
        .onAppear { usage.refresh(ifOlderThan: 15) }
    }

    private var loading: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Reading agent logs…")
                .font(.system(size: Theme.TextSize.body, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private var dashboard: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let now = timeline.date
            let summary = snapshot.summary(for: range)
            VStack(spacing: Theme.widgetSpacing) {
                let isCompactProviderRow = snapshot.visibleProviders.count >= 3
                HStack(alignment: .top, spacing: Theme.widgetSpacing) {
                    ForEach(snapshot.visibleProviders) { provider in
                        ProviderUsageCard(
                            provider: provider,
                            status: snapshot.status(for: provider),
                            today: snapshot.summary(for: .today).byProvider[provider] ?? UsageTally(),
                            isCompact: isCompactProviderRow,
                            now: now
                        )
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: Theme.widgetSpacing) {
                    SpendingCard(
                        summary: summary,
                        providers: snapshot.visibleProviders,
                        range: rangeBinding
                    )
                    SessionsCard(
                        rows: sessionRows(now: now),
                        now: now,
                        showsActivityHint: !settings.preferences.agentActivityEnabled,
                        enableActivity: { settings.preferences.agentActivityEnabled = true },
                        onFocusAgent: { _ = environment.focusAgent($0) }
                    )
                }
                .fixedSize(horizontal: false, vertical: true)

                BreakdownCard(
                    summary: summary,
                    providers: snapshot.visibleProviders,
                    breakdown: $breakdown
                )
            }
        }
    }

    private var rangeBinding: Binding<UsageRange> {
        Binding(
            get: { settings.preferences.agentUsageRange },
            set: { settings.preferences.agentUsageRange = $0 }
        )
    }

    /// The latest sessions from the logs, with live status from the agent
    /// hooks laid over each matching session. Concurrent sessions of the same
    /// agent match by session ID or project first, and any working agent
    /// without a log match still gets a live row of its own.
    private func sessionRows(now: Date) -> [SessionsCard.Row] {
        let working = agents.active.filter(\.isHookReported)
        var claimed = Set<String>()
        var rows: [SessionsCard.Row] = snapshot.sessions.map { session in
            let kind = session.provider.kind
            var live: String?
            var waiting = false
            var matchedAgent: AgentActivity?
            if now.timeIntervalSince(session.lastActivity) < 15 * 60 {
                let candidates = working.filter { $0.kind == kind && !claimed.contains($0.id) }
                let matched = candidates.first(where: { agent in
                    guard let sid = agent.sessionID else { return false }
                    return session.id.lowercased() == "\(session.provider.rawValue):\(sid)"
                }) ?? candidates.first(where: { agent in
                    agent.project != nil && agent.project == session.project
                }) ?? candidates.first

                if let agent = matched {
                    live = agent.status ?? "Working"
                    waiting = agent.needsAttention
                    matchedAgent = agent
                    claimed.insert(agent.id)
                }
            }
            return SessionsCard.Row(
                id: session.id,
                kind: kind,
                project: session.project,
                model: session.model.map(AgentModelName.display),
                lastActivity: session.lastActivity,
                liveStatus: live,
                needsAttention: waiting,
                liveAgent: matchedAgent
            )
        }
        rows += working
            .filter { !claimed.contains($0.id) }
            .map { agent in
                SessionsCard.Row(
                    id: "live:" + agent.id,
                    kind: agent.kind,
                    project: agent.project,
                    model: nil,
                    lastActivity: nil,
                    liveStatus: agent.status ?? "Working",
                    needsAttention: agent.needsAttention,
                    liveAgent: agent
                )
            }

        let sorted = rows.sorted { lhs, rhs in
            if (lhs.liveStatus != nil) != (rhs.liveStatus != nil) { return lhs.liveStatus != nil }
            return (lhs.lastActivity ?? .distantPast) > (rhs.lastActivity ?? .distantPast)
        }
        return Array(sorted.prefix(settings.preferences.agentActivityEnabled ? 3 : 2))
    }
}

private extension Theme {
    /// The same warm red the System widget uses for a gauge near its limit.
    static let limitWarning = Color(red: 0.98, green: 0.35, blue: 0.35)
}

// MARK: - Card chrome

/// The icon-and-title row every card opens with.
private struct CardHeader<Accessory: View>: View {
    let title: String
    var systemImage: String?
    var kind: AgentKind?
    /// Secondary text after the title, such as the model in use.
    var detail: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 7) {
            if let kind {
                PixelMark(kind: kind)
                    .frame(width: 15, height: 15)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 15)
            }
            Text(title)
                .font(.system(size: Theme.TextSize.title, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .fixedSize()
            if let detail {
                Text(detail)
                    .font(.system(size: Theme.TextSize.body, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 4)
            accessory()
        }
        // Fixed, so a card with a plan badge or range chips in its header
        // starts its rows level with the card beside it.
        .frame(height: 19)
    }
}

private extension CardHeader where Accessory == EmptyView {
    init(title: String, systemImage: String? = nil, kind: AgentKind? = nil, detail: String? = nil) {
        self.init(title: title, systemImage: systemImage, kind: kind, detail: detail) { EmptyView() }
    }
}

private extension View {
    /// Card chrome for the dashboard.
    ///
    /// - Parameter fillsRow: stretch to the tallest card beside it, so a row
    ///   of cards ends level. Only for cards inside a row that is itself
    ///   `fixedSize`d: anywhere else, unlimited height would claim every point
    ///   the panel offers and pin it at its height ceiling.
    func dashboardCard(fillsRow: Bool = true, tint: Color? = nil) -> some View {
        frame(maxWidth: .infinity, maxHeight: fillsRow ? .infinity : nil, alignment: .topLeading)
            .notchCard(padding: 10, tint: tint)
    }
}

/// Small segmented chips for switching a card's view, with a sliding selection pill.
private struct ChipPicker<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var fontSize: CGFloat = 9.5

    @Namespace private var pillNamespace
    @State private var hovered: Option?

    var body: some View {
        HStack(spacing: 1) {
            ForEach(options) { option in
                let isSelected = selection == option
                Button {
                    withAnimation(Motion.tabPill(.standard)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundStyle(isSelected ? Theme.primaryText : (hovered == option ? Theme.secondaryText : Theme.tertiaryText))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.16))
                                    .overlay(
                                        Capsule(style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6)
                                    )
                                    .matchedGeometryEffect(id: "chip-pill", in: pillNamespace)
                            } else if hovered == option {
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(NotchTileButtonStyle(pressedScale: 0.94))
                .onHover { isInside in
                    withAnimation(Motion.hover) {
                        hovered = isInside ? option : (hovered == option ? nil : hovered)
                    }
                }
                .accessibilityLabel(title(option))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(1.5)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
    }
}

// MARK: - Provider

private struct ProviderUsageCard: View {
    let provider: UsageProvider
    let status: ProviderStatus
    let today: UsageTally
    var isCompact = false
    let now: Date

    /// More than this and the row would push the dashboard past the panel.
    private static let maximumWindows = 3
    /// A reading older than this is labelled with its age.
    private static let freshness: TimeInterval = 15 * 60

    private var tint: Color { provider.kind.tint }
    private var modelName: String? { status.model.map(AgentModelName.display) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                CardHeader(
                    title: provider.displayName,
                    kind: provider.kind,
                    detail: isCompact ? nil : modelName
                ) {
                    if let plan = status.plan {
                        Text(plan)
                            .font(.system(size: Theme.TextSize.footnote, weight: .semibold))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(tint.opacity(0.17)))
                            .fixedSize()
                            .help(badgeHelp(for: plan))
                    }
                }
                if isCompact, let modelName {
                    Text(modelName)
                        .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            if let limits = status.limits, !limits.windows.isEmpty {
                ForEach(limits.windows.prefix(Self.maximumWindows)) { window in
                    LimitRow(window: window, tint: tint, now: now)
                }
                if now.timeIntervalSince(limits.observedAt) > Self.freshness {
                    Text("Updated \(limits.observedAt.shortRelativeString(from: now))")
                        .font(.system(size: Theme.TextSize.footnote))
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                }
            } else if provider == .antigravity, let activity = status.activity, activity.monthTokens > 0 {
                antigravityActivity(activity)
            } else {
                noLimits
            }
        }
        .dashboardCard(tint: tint.opacity(0.65))
        .accessibilityElement(children: .combine)
    }

    private func badgeHelp(for plan: String) -> String {
        guard provider == .antigravity else { return "\(provider.displayName) \(plan) plan" }
        switch plan {
        case "Pro": return "Google AI Pro plan."
        case "Ultra": return "Google AI Ultra plan."
        case "Plus": return "Google AI Plus plan."
        case "Free": return "Antigravity Free plan."
        case "Team": return "Gemini for business Team plan."
        case "Enterprise": return "Gemini Enterprise plan."
        case "Credits": return "AI credit overages enabled in Antigravity settings."
        case "Cloud": return "Signed in with a Google Cloud / Enterprise account."
        default: return "\(provider.displayName) \(plan) plan"
        }
    }

    @ViewBuilder
    private func antigravityActivity(_ activity: ProviderActivity) -> some View {
        let resetsAt = activity.fiveHourTokens > 0 ? activity.fiveHourResetsAt : nil
        ActivityMetricRow(
            label: "5h",
            countdown: resetsAt.flatMap { $0 > now ? $0.timeIntervalSince(now).countdownString : nil },
            secondary: nil,
            value: activity.fiveHourTokens.compactTokenString,
            fraction: activity.fiveHourFraction,
            pace: nil,
            tint: tint,
            helpText: fiveHourHelp(activity)
        )
        ActivityMetricRow(
            label: "Week",
            countdown: nil,
            secondary: activity.sessionsWeek > 0
                ? "\(activity.sessionsWeek) \(activity.sessionsWeek == 1 ? "chat" : "chats")"
                : nil,
            value: activity.weekTokens.compactTokenString,
            fraction: activity.weekOfMonthFraction,
            pace: 7.0 / 30.0,
            tint: tint,
            helpText: weekHelp(activity)
        )
        if let footer = activityFooter(activity) {
            Text(footer)
                .font(.system(size: Theme.TextSize.footnote))
                .foregroundStyle(Theme.tertiaryText)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private func fiveHourHelp(_ activity: ProviderActivity) -> String {
        var text = "Rolling 5-hour usage: \(activity.fiveHourTokens.compactTokenString) tokens"
        if activity.peakFiveHourTokens > 0 {
            text += " (bar scales to your 30-day 5h peak of \(activity.peakFiveHourTokens.compactTokenString))"
        }
        text += ". Antigravity does not persist server quota percentages locally."
        return text
    }

    private func weekHelp(_ activity: ProviderActivity) -> String {
        "Last 7 days: \(activity.weekTokens.compactTokenString) tokens across \(activity.sessionsWeek) \(activity.sessionsWeek == 1 ? "conversation" : "conversations") (bar shows share of your 30-day total of \(activity.monthTokens.compactTokenString); white tick marks steady 7/30 pace)."
    }

    private func activityFooter(_ activity: ProviderActivity) -> String? {
        var parts: [String] = []
        if let last = status.lastActivity {
            parts.append("Active \(last.shortRelativeString(from: now))")
        }
        if let share = activity.cacheShare {
            parts.append("\(Int((share * 100).rounded()))% cached")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Without an allowance reading the card still says something true —
    /// today's volume — and where limits would come from.
    private var noLimits: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(today.tokens.total.compactTokenString)
                    .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                Text("tokens today")
                    .font(.system(size: Theme.TextSize.footnote))
                    .foregroundStyle(Theme.tertiaryText)
            }
            Text(limitsHint)
                .font(.system(size: Theme.TextSize.footnote))
                .foregroundStyle(Theme.tertiaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var limitsHint: String {
        switch provider {
        case .claude: return "Plan limits appear while the Claude app is running."
        case .codex: return "Plan limits appear after your next Codex turn."
        case .antigravity: return "Start a conversation in Antigravity to track local usage here."
        }
    }
}

private struct ActivityMetricRow: View {
    let label: String
    let countdown: String?
    let secondary: String?
    let value: String
    let fraction: Double
    let pace: Double?
    let tint: Color
    let helpText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: Theme.TextSize.body, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if let countdown {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 8, weight: .semibold))
                        Text(countdown)
                            .font(.system(size: Theme.TextSize.footnote).monospacedDigit())
                            .lineLimit(1)
                    }
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize(horizontal: true, vertical: false)
                } else if let secondary {
                    Text(secondary)
                        .font(.system(size: Theme.TextSize.footnote).monospacedDigit())
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                Text(value)
                    .font(.system(size: Theme.TextSize.title, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            LimitBar(value: fraction, pace: pace, tint: tint)
        }
        .help(helpText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) usage")
        .accessibilityValue("\(value) tokens")
    }
}

private struct LimitRow: View {
    let window: UsageLimitWindow
    let tint: Color
    let now: Date

    private var isNearLimit: Bool { window.usedPercent >= 90 }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(window.label)
                    .font(.system(size: Theme.TextSize.body, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if let resetsAt = window.resetsAt {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 8, weight: .semibold))
                        Text(resetsAt.timeIntervalSince(now).countdownString)
                            .font(.system(size: Theme.TextSize.footnote).monospacedDigit())
                            .lineLimit(1)
                    }
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize(horizontal: true, vertical: false)
                    .help("Renews \(resetsAt.formatted(date: .abbreviated, time: .shortened))")
                }
                Spacer(minLength: 4)
                Text("\(Int(window.usedPercent.rounded()))%")
                    .font(.system(size: Theme.TextSize.title, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isNearLimit ? Theme.limitWarning : Theme.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            LimitBar(
                value: window.fraction,
                pace: window.elapsedFraction(at: now),
                tint: isNearLimit ? Theme.limitWarning : tint
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(window.label) limit")
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        var value = "\(Int(window.usedPercent.rounded())) percent used"
        if let resetsAt = window.resetsAt {
            value += ", renews in \(resetsAt.timeIntervalSince(now).countdownString)"
        }
        return value
    }
}

/// A usage bar with a tick for how far through its window the clock is: fill
/// past the tick means the allowance is being spent faster than it renews.
private struct LimitBar: View {
    let value: Double
    let pace: Double?
    let tint: Color

    var body: some View {
        let clamped = min(max(value, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.11))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.74), tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(proxy.size.width * clamped, clamped > 0 ? 5 : 0))
                    .shadow(color: tint.opacity(clamped > 0 ? 0.28 : 0), radius: 3)
                if let pace {
                    RoundedRectangle(cornerRadius: 0.75)
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 1.5, height: proxy.size.height + 4)
                        .offset(x: min(max(proxy.size.width * pace - 0.75, 0), proxy.size.width - 1.5))
                }
            }
        }
        .frame(height: 6)
        .padding(.vertical, 2)
        .animation(Motion.value(.standard), value: clamped)
    }
}

// MARK: - Spending

private struct SpendingCard: View {
    let summary: UsageRangeSummary
    let providers: [UsageProvider]
    @Binding var range: UsageRange

    var body: some View {
        let total = summary.total
        VStack(alignment: .leading, spacing: 7) {
            CardHeader(title: "Spending", systemImage: "dollarsign.circle") {
                ChipPicker(options: UsageRange.allCases, selection: $range, title: \.shortTitle)
            }

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                let isUnpricedOnly = total.cost <= 0 && total.tokens.total > 0
                Text(isUnpricedOnly ? total.tokens.total.compactTokenString : ((summary.isLowerBound ? "≥ " : "") + total.cost.usdString))
                    .font(.system(size: 25, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(isUnpricedOnly ? "tokens" : "API value")
                    .font(.system(size: Theme.TextSize.footnote))
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize()
            }
            .animation(Motion.value(.standard), value: range)
            .help(spendHelp)

            let shareUsesTokens = total.cost <= 0 || providers.contains {
                let tally = summary.byProvider[$0] ?? UsageTally()
                return tally.tokens.total > 0 && tally.cost <= 0
            }
            ShareBar(segments: providers.map { provider in
                let tally = summary.byProvider[provider] ?? UsageTally()
                // Fall back to token share whenever an active provider has no
                // published list price, so it never vanishes to 0 px in the bar.
                return (provider.kind.tint, shareUsesTokens ? Double(tally.tokens.total) : tally.cost)
            })
            .animation(Motion.value(.standard), value: range)

            // Which colour is which, and what each came to. With three
            // providers, stack each label over its figure so long names like
            // "Antigravity" never truncate in a half-width card.
            if providers.count > 2 {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(providers) { provider in
                        let tally = summary.byProvider[provider] ?? UsageTally()
                        let label = (tally.cost <= 0 && tally.unpricedTokens > 0)
                            ? tally.tokens.total.compactTokenString
                            : tally.cost.usdString
                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 3.5) {
                                Circle()
                                    .fill(provider.kind.tint)
                                    .frame(width: 6, height: 6)
                                Text(provider.displayName)
                                    .font(.system(size: Theme.TextSize.footnote))
                                    .foregroundStyle(Theme.secondaryText)
                                    .lineLimit(1)
                            }
                            Text(label)
                                .font(.system(size: Theme.TextSize.footnote, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Theme.primaryText)
                                .contentTransition(.numericText())
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .animation(Motion.value(.standard), value: range)
            } else {
                HStack(spacing: 10) {
                    ForEach(providers) { provider in
                        let tally = summary.byProvider[provider] ?? UsageTally()
                        let label = (tally.cost <= 0 && tally.unpricedTokens > 0)
                            ? tally.tokens.total.compactTokenString
                            : tally.cost.usdString
                        HStack(spacing: 3.5) {
                            Circle()
                                .fill(provider.kind.tint)
                                .frame(width: 6, height: 6)
                            Text(provider.displayName)
                                .font(.system(size: Theme.TextSize.footnote))
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(1)
                            Text(label)
                                .font(.system(size: Theme.TextSize.footnote, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Theme.primaryText)
                                .contentTransition(.numericText())
                                .lineLimit(1)
                        }
                        .minimumScaleFactor(0.8)
                    }
                }
                .animation(Motion.value(.standard), value: range)
            }

            Text(detail)
                .font(.system(size: Theme.TextSize.footnote))
                .foregroundStyle(Theme.tertiaryText)
                .lineLimit(1)
        }
        .dashboardCard()
    }

    private var detail: String {
        var parts = ["\(summary.total.tokens.total.compactTokenString) tokens"]
        if let share = summary.cacheShare {
            parts.append("\(Int((share * 100).rounded()))% from cache")
        }
        return parts.joined(separator: " · ")
    }

    private var spendHelp: String {
        var text = "What these tokens would cost at public API list prices. Subscription plans are not billed per token."
        if summary.isLowerBound {
            text += " Some usage came from a model without a known price, so this is a minimum."
        }
        return text
    }
}

private extension UsageRange {
    var shortTitle: String {
        switch self {
        case .today: return "1D"
        case .week: return "7D"
        case .month: return "30D"
        }
    }
}

/// Proportions of a whole, as adjoining capsules.
private struct ShareBar: View {
    let segments: [(color: Color, value: Double)]

    var body: some View {
        let visible = segments.filter { $0.value > 0 }
        let total = visible.reduce(0) { $0 + $1.value }
        GeometryReader { proxy in
            HStack(spacing: 3) {
                if visible.isEmpty {
                    Capsule().fill(Color.white.opacity(0.11))
                } else {
                    let gaps = CGFloat(visible.count - 1) * 3
                    ForEach(Array(visible.enumerated()), id: \.offset) { _, segment in
                        Capsule()
                            .fill(segment.color)
                            .frame(width: max((proxy.size.width - gaps) * segment.value / total, 4))
                    }
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

// MARK: - Sessions

private struct SessionsCard: View {
    struct Row: Identifiable, Equatable {
        let id: String
        let kind: AgentKind
        let project: String?
        /// Already readable, e.g. "Sonnet 5.5".
        let model: String?
        let lastActivity: Date?
        /// What a hook says the agent is doing right now, if it is working.
        let liveStatus: String?
        /// The agent is stopped, waiting on the user.
        var needsAttention = false
        /// When live, clicking the row focuses the agent's terminal or IDE.
        var liveAgent: AgentActivity? = nil
    }

    let rows: [Row]
    let now: Date
    /// Agent activity is what reports live work; without it every session
    /// reads as idle, so the card says how to turn it on.
    let showsActivityHint: Bool
    let enableActivity: () -> Void
    var onFocusAgent: ((AgentActivity) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardHeader(title: "Sessions", systemImage: "waveform.path.ecg")

            if rows.isEmpty {
                Text("No recent sessions")
                    .font(.system(size: Theme.TextSize.body))
                    .foregroundStyle(Theme.tertiaryText)
            }
            ForEach(rows) { row in
                SessionRow(row: row, now: now, onFocusAgent: onFocusAgent)
            }
            if showsActivityHint {
                Button(action: enableActivity) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text("Show live work in the notch")
                            .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                    }
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Turns on Agent activity, which shows agents working beside the notch.")
            }
        }
        .dashboardCard()
    }
}

private struct SessionRow: View {
    let row: SessionsCard.Row
    let now: Date
    var onFocusAgent: ((AgentActivity) -> Void)? = nil

    @State private var isHovering = false

    var body: some View {
        Group {
            if let liveAgent = row.liveAgent, let onFocusAgent {
                Button {
                    onFocusAgent(liveAgent)
                } label: {
                    content
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(isHovering ? 0.08 : 0))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.white.opacity(isHovering ? 0.10 : 0), lineWidth: 0.6)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(NotchTileButtonStyle(pressedScale: 0.98))
                .onHover { isHovering = $0 }
                .animation(Motion.hover, value: isHovering)
                .help("Jump to \(row.kind.displayName)")
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var content: some View {
        HStack(spacing: 8) {
            Group {
                if row.liveStatus != nil {
                    // The same mark the peek shows, spinning while the agent
                    // works, so a running session reads as running here too.
                    AgentOrb(kind: row.kind, size: 20, needsAttention: row.needsAttention)
                } else {
                    PixelMark(kind: row.kind)
                        .frame(width: 13, height: 13)
                }
            }
            .frame(width: 20, height: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(row.project ?? row.kind.displayName)
                    .font(.system(size: Theme.TextSize.title, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let status = row.liveStatus {
                    Text(status)
                        .font(.system(size: Theme.TextSize.footnote, weight: .medium))
                        .foregroundStyle(row.needsAttention ? Theme.attention : row.kind.tint)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if let model = row.model {
                    Text(model)
                        .font(.system(size: Theme.TextSize.footnote))
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Group {
                if row.needsAttention {
                    Text("Needs you")
                        .foregroundStyle(Theme.attention)
                } else if row.liveStatus != nil {
                    Text(row.model ?? "Working")
                } else if let last = row.lastActivity {
                    Text(last.shortRelativeString(from: now))
                } else {
                    Text("—")
                }
            }
            .font(.system(size: Theme.TextSize.footnote).monospacedDigit())
            .foregroundStyle(Theme.tertiaryText)
            .lineLimit(1)
            .fixedSize()
        }
    }
}

// MARK: - Breakdown

enum UsageBreakdown: String, CaseIterable, Identifiable {
    case trend
    case projects
    case models

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trend: return "Trend"
        case .projects: return "Projects"
        case .models: return "Models"
        }
    }
}

private struct BreakdownCard: View {
    let summary: UsageRangeSummary
    let providers: [UsageProvider]
    @Binding var breakdown: UsageBreakdown

    @State private var hoveredBarStart: Date?

    /// Every view gets the same height, so switching between them does not
    /// resize the panel under the pointer.
    private static let contentHeight: CGFloat = 64
    private static let chartHeight: CGFloat = 44
    private static let listRows = 3

    private var hoveredBar: UsageTrendBar? {
        guard breakdown == .trend, let hoveredBarStart else { return nil }
        return summary.trend.first { $0.start == hoveredBarStart }
    }

    private var headerSummary: String {
        if let bar = hoveredBar {
            return help(for: bar)
        }
        return "\(summary.range.title) · \(summary.total.tokens.total.compactTokenString) tokens"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 15)
                ChipPicker(
                    options: UsageBreakdown.allCases,
                    selection: $breakdown,
                    title: \.title,
                    fontSize: 10.5
                )
                Spacer(minLength: 4)
                Text(headerSummary)
                    .font(.system(size: Theme.TextSize.footnote, weight: hoveredBar != nil ? .medium : .regular).monospacedDigit())
                    .foregroundStyle(hoveredBar != nil ? Theme.secondaryText : Theme.tertiaryText)
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }
            .frame(height: 19)
            .animation(Motion.hover, value: hoveredBarStart)

            Group {
                switch breakdown {
                case .trend:
                    VStack(spacing: 7) {
                        bars
                        labels
                    }
                    .transition(.opacity)
                case .projects:
                    list(summary.byProject, empty: "No project usage in this range")
                        .transition(.opacity)
                case .models:
                    list(summary.byModel, empty: "No model usage in this range")
                        .transition(.opacity)
                }
            }
            .frame(height: Self.contentHeight, alignment: .top)
            .animation(Motion.content(.standard), value: breakdown)
            .animation(Motion.value(.standard), value: summary.range)
        }
        .dashboardCard(fillsRow: false)
        .onChange(of: summary.range) { _, _ in hoveredBarStart = nil }
        .onChange(of: breakdown) { _, _ in hoveredBarStart = nil }
    }

    private var icon: String {
        switch breakdown {
        case .trend: return "chart.bar.fill"
        case .projects: return "folder.fill"
        case .models: return "cpu"
        }
    }

    // MARK: Trend

    private var peak: Int { max(summary.trend.map(\.totalTokens).max() ?? 0, 1) }

    private var spacing: CGFloat { summary.trend.count > 12 ? 2.5 : 5 }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(summary.trend) { bar in
                let isHovered = hoveredBarStart == bar.start
                let isDimmed = hoveredBarStart != nil && !isHovered
                VStack(spacing: 1) {
                    if bar.totalTokens == 0 {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.white.opacity(isHovered ? 0.2 : 0.07))
                            .frame(height: 2)
                    } else {
                        // Stacked with the first provider at the base, so each
                        // colour keeps its place from bar to bar.
                        ForEach(providers.reversed()) { provider in
                            if let tokens = bar.tokens[provider], tokens > 0 {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(provider.kind.tint)
                                    .frame(height: max(Self.chartHeight * CGFloat(tokens) / CGFloat(peak), 2))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: Self.chartHeight, alignment: .bottom)
                .opacity(isDimmed ? 0.45 : 1)
                .brightness(isHovered ? 0.14 : 0)
                .contentShape(Rectangle())
                .onHover { isInside in
                    withAnimation(Motion.hover) {
                        hoveredBarStart = isInside ? bar.start : (hoveredBarStart == bar.start ? nil : hoveredBarStart)
                    }
                }
                .help(help(for: bar))
            }
        }
        .frame(height: Self.chartHeight, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Usage trend, \(summary.range.title)")
        .accessibilityValue("\(summary.total.tokens.total.compactTokenString) tokens")
    }

    /// One label per few bars, so a 30-bar chart does not turn into a ruler.
    private var labels: some View {
        let step = summary.range == .today ? 6 : (summary.range == .week ? 1 : 5)
        return HStack(spacing: spacing) {
            ForEach(Array(summary.trend.enumerated()), id: \.element.id) { index, bar in
                Text(index % step == 0 ? label(for: bar.start) : "")
                    .font(.system(size: Theme.TextSize.micro).monospacedDigit())
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: 10)
    }

    private func label(for date: Date) -> String {
        switch summary.range {
        case .today: return date.formatted(.dateTime.hour(.defaultDigits(amPM: .narrow)))
        case .week: return date.formatted(.dateTime.weekday(.narrow))
        case .month: return date.formatted(.dateTime.day())
        }
    }

    private func help(for bar: UsageTrendBar) -> String {
        let when = summary.range == .today
            ? bar.start.formatted(date: .omitted, time: .shortened)
            : bar.start.formatted(date: .abbreviated, time: .omitted)
        let cost = bar.cost.values.reduce(0, +)
        return "\(when): \(bar.totalTokens.compactTokenString) tokens · \(cost.usdString)"
    }

    // MARK: Lists

    @ViewBuilder
    private func list(_ items: [UsageBreakdownItem], empty: String) -> some View {
        if items.isEmpty {
            Text(empty)
                .font(.system(size: Theme.TextSize.body))
                .foregroundStyle(Theme.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let shown = Array(items.prefix(Self.listRows))
            let others = items.dropFirst(Self.listRows)
            let maxCost = items.map(\.tally.cost).max() ?? 0
            let maxTokens = max(items.map(\.tally.tokens.total).max() ?? 0, 1)
            let allPriced = maxCost > 0 && items.allSatisfy { $0.tally.cost > 0 || $0.tally.tokens.total == 0 }
            VStack(spacing: 3) {
                ForEach(shown) { item in
                    BreakdownRow(
                        name: item.name,
                        tint: item.provider.kind.tint,
                        tally: item.tally,
                        share: allPriced
                            ? item.tally.cost / maxCost
                            : Double(item.tally.tokens.total) / Double(maxTokens)
                    )
                }
                if !others.isEmpty {
                    let rest = others.reduce(UsageTally()) { $0 + $1.tally }
                    let restCost = (rest.cost <= 0 && rest.unpricedTokens > 0) ? "" : " · \(rest.cost.usdString)"
                    Text("+\(others.count) more · \(rest.tokens.total.compactTokenString) tokens\(restCost)")
                        .font(.system(size: Theme.TextSize.caption))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

private struct BreakdownRow: View {
    let name: String
    let tint: Color
    let tally: UsageTally
    /// Relative to the top row, for the inline bar.
    let share: Double

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(name)
                .font(.system(size: Theme.TextSize.body, weight: .medium))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 6)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(tint.opacity(0.85))
                        .frame(width: max(proxy.size.width * min(share, 1), share > 0 ? 3 : 0))
                }
            }
            .frame(width: 64, height: 4)
            Text(tally.tokens.total.compactTokenString)
                .font(.system(size: Theme.TextSize.footnote).monospacedDigit())
                .foregroundStyle(Theme.tertiaryText)
                .frame(width: 38, alignment: .trailing)
            Text((tally.unpricedTokens > 0 && tally.cost == 0) ? "—" : tally.cost.usdString)
                .font(.system(size: Theme.TextSize.body, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .frame(width: 58, alignment: .trailing)
        }
        .frame(height: 14)
        .accessibilityElement(children: .combine)
    }
}
