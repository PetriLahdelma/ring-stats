import AppKit
import SwiftUI
import RingStatsCore

/// What the top-right status shows. `label` stays populated while hidden so
/// the text can fade out instead of vanishing. `accessibility` says the same
/// in words: it starts with the visible text, so Voice Control can find it,
/// and spells out what reads badly aloud ("15m" is heard as meters).
struct RefreshStatusPresentation: Equatable {
    enum Tone: Equatable {
        case neutral
        case alert
    }

    let label: String
    let accessibility: String
    let isVisible: Bool
    let showsSpinner: Bool
    let tone: Tone
    /// Whether the status offers to run a refresh when clicked.
    var isRetryable = false
}

enum PopoverTimestampText {
    /// How long "Updated just now" stays after a successful refresh.
    static let confirmationDuration: TimeInterval = 3

    static func refreshStatus(
        isRefreshing: Bool,
        outcome: RefreshOutcome,
        lastUpdatedAt: Date?,
        now: Date,
        refreshInterval: TimeInterval,
        nothingPublished: Bool = false
    ) -> RefreshStatusPresentation? {
        if isRefreshing {
            return RefreshStatusPresentation(
                label: "Refreshing…",
                accessibility: "Refreshing stats",
                isVisible: true,
                showsSpinner: true,
                tone: .neutral
            )
        }
        switch outcome {
        case .none:
            return nil
        case .failed:
            guard let lastUpdatedAt else {
                return RefreshStatusPresentation(
                    label: "Update failed · Retry",
                    accessibility: "Update failed. Retry.",
                    isVisible: true,
                    showsSpinner: false,
                    tone: .alert,
                    isRetryable: true
                )
            }
            return RefreshStatusPresentation(
                label: "Update failed · \(relativeAge(since: lastUpdatedAt, now: now)) · Retry",
                accessibility: "Update failed. Showing values from \(SpokenText.age(since: lastUpdatedAt, now: now)). Retry.",
                isVisible: true,
                showsSpinner: false,
                tone: .alert,
                isRetryable: true
            )
        case .partial(let at):
            return RefreshStatusPresentation(
                label: "Some stats stale · \(relativeAge(since: at, now: now)) · Retry",
                accessibility: "Some stats stale. Updated \(SpokenText.age(since: at, now: now)); stats that could not be updated show their last known values. Retry.",
                isVisible: true,
                showsSpinner: false,
                tone: .alert,
                isRetryable: true
            )
        case .succeeded(let at):
            // "Updated just now" confirms the refresh for a moment and then
            // fades, so the popover is not captioned all the time. The age
            // returns once the data is older than the refresh interval,
            // where it is a freshness warning worth the space.
            // A successful fetch that returned no scores must not read as
            // "updated" above a strip of empty tiles, and that warning never
            // fades.
            let sinceRefresh = max(0, now.timeIntervalSince(at))
            let label = nothingPublished
                ? "Checked \(relativeAge(since: at, now: now)) · nothing published yet"
                : "Updated \(relativeAge(since: at, now: now))"
            let spokenAge = SpokenText.age(since: at, now: now)
            let isVisible = nothingPublished
                || sinceRefresh < confirmationDuration
                || sinceRefresh >= refreshInterval
            return RefreshStatusPresentation(
                label: label,
                accessibility: nothingPublished
                    ? "Checked \(spokenAge), nothing published yet"
                    : "Updated \(spokenAge)",
                isVisible: isVisible,
                showsSpinner: false,
                tone: .neutral,
                isRetryable: true
            )
        }
    }

    static func relativeAge(since date: Date, now: Date) -> String {
        let age = max(0, now.timeIntervalSince(date))
        return switch age {
        case ..<60: "just now"
        case ..<3_600: "\(Int(age / 60))m ago"
        case ..<86_400: "\(Int(age / 3_600))h ago"
        default: "\(Int(age / 86_400))d ago"
        }
    }
}

/// Words for what the popover abbreviates, for VoiceOver and Siri.
enum SpokenText {
    /// "just now", "1 minute ago", "3 hours ago", "2 days ago".
    static func age(since date: Date, now: Date) -> String {
        let age = max(0, now.timeIntervalSince(date))
        return switch age {
        case ..<60: "just now"
        case ..<3_600: "\(count(Int(age / 60), "minute")) ago"
        case ..<86_400: "\(count(Int(age / 3_600), "hour")) ago"
        default: "\(count(Int(age / 86_400), "day")) ago"
        }
    }

    /// A stat's value. Stress is a number of minutes shown as "42m".
    static func value(_ value: String, of metric: Metric) -> String {
        guard metric == .stress, value.hasSuffix("m"), let minutes = Int(value.dropLast()) else { return value }
        return count(minutes, "minute")
    }

    private static func count(_ number: Int, _ unit: String) -> String {
        "\(number) \(unit)\(number == 1 ? "" : "s")"
    }
}

/// What VoiceOver says when a refresh someone asked for finishes. The status
/// label changes silently, so without this a VoiceOver user gets no answer.
enum RefreshAnnouncement {
    static func text(for outcome: RefreshOutcome) -> String? {
        switch outcome {
        case .none: nil
        case .succeeded: "Stats updated"
        case .partial: "Some stats could not be updated and show their last known values"
        case .failed: "Update failed"
        }
    }

    @MainActor static func post(for outcome: RefreshOutcome) {
        guard let text = text(for: outcome) else { return }
        AccessibilityNotification.Announcement(text).post()
    }
}

/// The top-right refresh status. It redraws every second so relative ages
/// stay truthful while the popover is open.
struct RefreshStatusView: View {
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.textScale) private var textScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.popoverIsPresented) private var isPresented
    let theme: AppTheme
    var nothingPublished = false
    var requestRefresh: () -> Void = {}
    /// Whether the keyboard is on the status. It then stays shown: fading it
    /// out would drop the focus.
    @State private var keyboardFocused = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isPresented)) { context in
            if let status = PopoverTimestampText.refreshStatus(
                isRefreshing: model.isRefreshing,
                outcome: model.lastRefreshOutcome,
                lastUpdatedAt: model.lastUpdatedAt,
                now: context.date,
                refreshInterval: model.refreshInterval,
                nothingPublished: nothingPublished
            ) {
                let isVisible = status.isVisible || keyboardFocused
                // Ignored while a refresh runs rather than disabled, which
                // would drop keyboard and VoiceOver focus mid-retry.
                let refresh = { if status.isRetryable { requestRefresh() } }
                // The status is the retry control: clicking "Updated 2m ago"
                // refreshes, and a failure says "Retry" in the line itself.
                Button(action: refresh) {
                    HStack(spacing: 5) {
                        if status.showsSpinner {
                            ScoreLoadingSpinner(theme: theme, diameter: (9 * textScale).rounded(), lineWidth: 1.5)
                        }
                        // "Retry" is the action, so it is the only word that
                        // looks like one.
                        statusText(status.label)
                            .scaledFont(size: 10)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            // At the Largest text size the longest status is a
                            // little wider than the narrowest popover.
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(status.tone == .alert ? theme.alert : theme.secondaryContent)
                    .expandedHitArea()
                }
                .buttonStyle(StatusLineButtonStyle())
                // Before keyboardActivatable, whose focus wrapper would
                // otherwise take the label too and be read as a second stop.
                .accessibilityLabel(status.accessibility)
                .accessibilityHint(status.isRetryable ? "Refreshes the stats now" : "")
                .accessibilitySortPriority(1)
                .accessibilityHidden(!isVisible)
                .linkCursor(status.isRetryable && isVisible)
                .keyboardActivatable(
                    theme: theme,
                    cornerRadius: 4,
                    onKeyboardFocus: { keyboardFocused = $0 },
                    action: refresh
                )
                .disabled(!isVisible)
                .opacity(isVisible ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: isVisible)
            }
        }
    }
}

/// The plain style fades a disabled label, which dimmed "Refreshing…" below
/// readable contrast. This one draws the label as given.
private struct StatusLineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private func statusText(_ label: String) -> Text {
    let action = "Retry"
    guard label.hasSuffix(" · " + action) else { return Text(label) }
    return Text(String(label.dropLast(action.count))) + Text(action).fontWeight(.semibold).underline()
}

extension View {
    /// A pointing hand over a clickable line of text, where macOS supports it.
    @ViewBuilder
    func linkCursor(_ active: Bool) -> some View {
        if #available(macOS 15, *), active {
            pointerStyle(.link)
        } else {
            self
        }
    }
}
