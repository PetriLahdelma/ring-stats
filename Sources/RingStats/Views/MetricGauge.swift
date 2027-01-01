import SwiftUI
import RingStatsCore

/// Fixed geometry for one metric tile. Every tile has the same zones in the
/// same order, so themes and metrics vary content, never layout:
///
/// 1. Visual zone (`visualSize` square): score ring, or icon above the value.
/// 2. Value baseline: every value sits on the baseline of a `valueFontSize`
///    reference line, whatever its own size, so mixed sizes still line up.
/// 3. Title line, `labelTopSpacing` below the visual zone.
/// 4. Detail line: score band, source day, sample age, or failure state.
struct MetricTileAnatomy: Equatable, Sendable {
    static let standard = MetricTileAnatomy(scale: 1)

    let scale: CGFloat

    private func scaled(_ value: CGFloat) -> CGFloat { (value * scale).rounded() }

    var width: CGFloat { MetricStripLayout(scale: scale).itemWidth }
    var visualSize: CGFloat { scaled(84) }
    var scoreStrokeWidth: CGFloat { scaled(8) }
    var iconFontSize: CGFloat { scaled(18) }
    var iconValueSpacing: CGFloat { scaled(3) }
    var valueFontSize: CGFloat { scaled(28) }
    var compactValueFontSize: CGFloat { scaled(18) }
    var labelTopSpacing: CGFloat { scaled(12) }
    var titleDetailSpacing: CGFloat { scaled(2) }
    var titleFontSize: CGFloat { scaled(12) }
    var detailFontSize: CGFloat { scaled(11) }

    func valueFontSize(for metric: Metric) -> CGFloat {
        metric == .resilience ? compactValueFontSize : valueFontSize
    }

    static var width: CGFloat { standard.width }
    static var detailFontSize: CGFloat { standard.detailFontSize }
    static var valueFontSize: CGFloat { standard.valueFontSize }
}

struct MetricGauge: View {
    @Environment(\.popoverIsPresented) private var isPresented
    @Environment(\.colorSchemeContrast) private var contrast
    let metric: Metric
    let reading: MetricReading?
    let pending: Bool
    let theme: AppTheme
    @Environment(\.textScale) private var textScale

    private var anatomy: MetricTileAnatomy { MetricTileAnatomy(scale: textScale) }

    private var fraction: Double {
        Double(max(0, min(reading?.score ?? 0, 100))) / 100
    }

    private var displayValue: String { reading?.value ?? "—" }

    /// How far a stale value fades. At 62% the Signal Blue arc measured
    /// 2.93:1; at 70% it is 3.47:1. The word "Stale" carries the meaning.
    static let staleOpacity = 0.7

    private var isStale: Bool { reading?.availability == .stale }

    /// The detail line. Both themes show the same text so neither loses meaning.
    /// A value from an earlier day says so instead of showing its band, because
    /// the date matters more than the label and both do not fit the tile.
    nonisolated static func detailText(
        reading: MetricReading?,
        pending: Bool,
        now: Date,
        calendar: Calendar = .current
    ) -> String {
        guard let reading else { return pending ? "Updating…" : "No data" }
        if reading.availability == .unavailable {
            // A failed stat with nothing to show offers the action itself;
            // the status line's Retry only reads as a link after a full
            // failure.
            return pending ? "Updating…" : "Retry"
        }
        if reading.availability == .stale {
            // Sighted users need the age as much as VoiceOver users hear it.
            // "Not updated · 23h" is 96 points at the detail size and the
            // tile is 92, so one short word, "Stale", is used everywhere an
            // age is shown.
            guard let since = reading.lastFetchedAt else { return "Not updated" }
            return "Stale · \(staleAge(since: since, now: now))"
        }
        if let earlier = earlierDayLabel(sourceDay: reading.sourceDay, now: now, calendar: calendar) {
            return "From \(earlier)"
        }
        guard let observedAt = reading.observedAt else { return reading.detail ?? "No data" }
        let age = max(0, now.timeIntervalSince(observedAt))
        let compactAge = age < 3_600
            ? "\(max(1, Int(age / 60)))m ago"
            : "\(Int(age / 3_600))h ago"
        return [reading.detail, compactAge].compactMap { $0 }.joined(separator: " · ")
    }

    /// A compact age for a stale value: "15m", "2h", "3d".
    nonisolated static func staleAge(since date: Date, now: Date) -> String {
        let age = max(0, now.timeIntervalSince(date))
        return switch age {
        case ..<3_600: "\(max(1, Int(age / 60)))m"
        case ..<86_400: "\(Int(age / 3_600))h"
        default: "\(Int(age / 86_400))d"
        }
    }

    /// "yesterday" or a short date for a source day before today; nil for today.
    nonisolated static func earlierDayLabel(sourceDay: String?, now: Date, calendar: Calendar = .current) -> String? {
        guard let sourceDay, sourceDay != QueryDates.dayString(for: now, calendar: calendar) else { return nil }
        let parser = DateFormatter()
        parser.calendar = calendar
        parser.timeZone = calendar.timeZone
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let day = parser.date(from: sourceDay) else { return sourceDay }
        if calendar.isDate(day, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: now) ?? now) {
            return "yesterday"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: day)
    }

    nonisolated static func accessibilityLabel(
        metric: Metric,
        reading: MetricReading?,
        pending: Bool,
        now: Date = Date()
    ) -> String {
        if pending { return "\(metric.title) updating" }
        guard let reading else { return "\(metric.title), no data" }
        guard reading.hasValue || reading.availability == .unavailable else {
            // The dash on the tile stands for nothing; say only why.
            return "\(metric.title), \(reading.detail ?? "no data")"
        }
        if reading.availability == .unavailable {
            return "\(metric.title), unavailable. Retry."
        }
        let value = SpokenText.value(reading.value, of: metric)
        // "58 bpm" is one quantity, not a value and a comment on it.
        let detail = reading.detail.map { metric == .heartRate ? " \($0)" : ", \($0)" } ?? ""
        if reading.availability == .stale {
            let since = reading.lastFetchedAt.map {
                " from \(SpokenText.age(since: $0, now: now))"
            } ?? ""
            return "\(metric.title), \(value)\(detail). Not updated; showing the last known value\(since)."
        }
        if let earlier = earlierDayLabel(sourceDay: reading.sourceDay, now: now) {
            return "\(metric.title), \(value)\(detail), from \(earlier)"
        }
        // The tile shows a sample's age ("7m ago"), so VoiceOver says it too.
        let age = reading.observedAt.map { ", \(SpokenText.age(since: $0, now: now))" } ?? ""
        return "\(metric.title), \(value)\(detail)\(age)"
    }

    /// A value on the shared tile baseline. The hidden reference sets the
    /// baseline for every size, replacing per-metric offsets.
    private var baselineAlignedValue: some View {
        ZStack(alignment: Alignment(horizontal: .center, vertical: .lastTextBaseline)) {
            Text("0")
                .font(.system(size: anatomy.valueFontSize, weight: .medium, design: .rounded))
                .hidden()
            Text(displayValue)
                .font(
                    .system(
                        size: anatomy.valueFontSize(for: metric),
                        weight: .medium,
                        design: .rounded
                    )
                )
                .monospacedDigit()
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if pending {
                    ScoreLoadingSpinner(theme: theme, diameter: (18 * textScale).rounded())
                } else if theme == .landscape || !metric.isDailyScore {
                    VStack(spacing: anatomy.iconValueSpacing) {
                        Image(systemName: metric.symbolName)
                            .font(.system(size: anatomy.iconFontSize, weight: .regular))
                        baselineAlignedValue
                    }
                    .foregroundStyle(theme.primaryContent)
                } else {
                    if reading?.score != nil {
                        Circle()
                            .inset(by: anatomy.scoreStrokeWidth / 2)
                            .trim(from: 0, to: fraction)
                            .stroke(
                                theme.score,
                                style: StrokeStyle(
                                    lineWidth: anatomy.scoreStrokeWidth,
                                    lineCap: .round
                                )
                            )
                            .rotationEffect(.degrees(-90))
                    }
                    baselineAlignedValue
                        .foregroundStyle(theme.primaryContent)
                }
            }
            .opacity(isStale && contrast != .increased ? Self.staleOpacity : 1)
            .frame(width: anatomy.visualSize, height: anatomy.visualSize)
            .accessibilityHidden(true)
            VStack(spacing: anatomy.titleDetailSpacing) {
                Text(metric.title)
                    .font(.system(size: anatomy.titleFontSize, weight: .semibold))
                // Ages tick while the popover is open, like the status line.
                TimelineView(.animation(minimumInterval: 30, paused: !isPresented)) { context in
                    Text(Self.detailText(reading: reading, pending: pending, now: context.date))
                        .font(.system(size: anatomy.detailFontSize))
                        .foregroundStyle(isStale ? theme.alert : theme.secondaryContent)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
            }
            .padding(.top, anatomy.labelTopSpacing)
        }
        .frame(width: anatomy.width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(metric: metric, reading: reading, pending: pending))
    }
}

struct ScoreLoadingSpinner: View {
    let theme: AppTheme
    var diameter: CGFloat = 18
    var lineWidth: CGFloat = 2.5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.popoverIsPresented) private var isPresented

    var body: some View {
        // The closed popover keeps its views, and a repeating animation would
        // keep drawing them until the refresh ends. Changing the identity is
        // what ends it: SwiftUI has no way to stop a repeating animation.
        SpinningArc(theme: theme, diameter: diameter, lineWidth: lineWidth, spins: isPresented && !reduceMotion)
            .id(isPresented)
    }
}

private struct SpinningArc: View {
    let theme: AppTheme
    let diameter: CGFloat
    let lineWidth: CGFloat
    let spins: Bool
    @State private var rotating = false

    var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.72)
            .stroke(
                theme.primaryContent.opacity(theme == .landscape ? 0.72 : 0.56),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(rotating ? 360 : 0))
            .onAppear {
                guard spins else { return }
                withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                    rotating = true
                }
            }
    }
}

struct BatteryRow: View {
    let battery: BatteryReading?
    let loading: Bool
    var stale = false
    /// When a stale reading was fetched, shown as its age beside "Stale".
    var staleSince: Date?
    var needsPermission = false
    let theme: AppTheme

    @Environment(\.popoverIsPresented) private var isPresented

    private func staleText(now: Date) -> String {
        guard let staleSince else { return "Not updated" }
        return "Stale · \(MetricGauge.staleAge(since: staleSince, now: now))"
    }

    private var batteryStatus: String {
        guard let battery else { return "Battery" }
        return battery.level.map { "Battery \($0)%" } ?? "Battery —"
    }

    private var spokenBatteryStatus: String {
        battery != nil && battery?.level == nil ? "Battery level unknown" : batteryStatus
    }

    /// The visible text beside the level. Not charging is the usual state, so
    /// it shows nothing; the bolt in the icon and this text mark the exception.
    private var chargingStatus: String? {
        guard let battery else {
            if needsPermission { return "Needs access" }
            return loading ? "Updating…" : "Unavailable"
        }
        return Self.chargeState(for: battery)
    }

    /// "Charged" once a ring in its charger reaches 100%, "Charging" before
    /// that, and nothing when it is not charging.
    static func chargeState(for battery: BatteryReading) -> String? {
        guard battery.isCharging else { return nil }
        return (battery.level ?? 0) >= 100 ? "Charged" : "Charging"
    }

    /// VoiceOver cannot see the bolt, so it always hears the charging state.
    var accessibilityDescription: String {
        var parts = [spokenBatteryStatus, chargingStatus ?? "Not charging"]
        if stale {
            parts.append(staleSince.map { "not updated, last read \(SpokenText.age(since: $0, now: Date()))" } ?? "not updated")
        }
        return parts.joined(separator: ", ")
    }

    private func statusLine(showsCharging: Bool, showsTrailing: Bool) -> some View {
        HStack(spacing: 8) {
            Text(batteryStatus)
                .monospacedDigit()
                .foregroundStyle(theme.primaryContent)
            if showsCharging, let chargingStatus {
                Text(chargingStatus)
                    .foregroundStyle(theme.chargingContent)
            }
            if showsTrailing, stale {
                TimelineView(.animation(minimumInterval: 30, paused: !isPresented)) { context in
                    Text(staleText(now: context.date))
                        .foregroundStyle(theme.alert)
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    var body: some View {
        HStack(spacing: 7) {
            BatteryStatusIcon(
                level: battery?.level,
                charging: battery?.isCharging == true,
                theme: theme
            )
            // Never wrap: drop the least important text when space is tight.
            // VoiceOver still hears everything through the label below.
            ViewThatFits(in: .horizontal) {
                statusLine(showsCharging: true, showsTrailing: true)
                statusLine(showsCharging: true, showsTrailing: false)
                statusLine(showsCharging: false, showsTrailing: false)
            }
        }
        .scaledFont(size: 12, weight: .medium)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityAddTraits(.isStaticText)
    }
}

struct BatteryStatusIcon: View {
    let level: Int?
    let charging: Bool
    let theme: AppTheme
    @Environment(\.textScale) private var textScale
    @AppStorage(LowBatteryPreference.thresholdKey) private var storedThreshold = LowBatteryAlert.threshold

    /// Whether the icon warns. It uses the level the user chose for the low
    /// battery alert, so the icon, the alert, and the menu bar agree on "low".
    static func isLow(_ level: Int?, storedThreshold: Int) -> Bool {
        guard let level else { return true }
        return level < LowBatteryPreference.resolvedThreshold(storedThreshold)
    }

    private var symbolName: String {
        guard let level else { return "battery.0" }
        return switch level {
        case ..<13: "battery.0"
        case ..<38: "battery.25"
        case ..<63: "battery.50"
        case ..<88: "battery.75"
        default: "battery.100"
        }
    }

    private var tint: Color {
        if theme == .landscape { return .white }
        // Alert red is too light for 3:1 on the pastel foil, so Holographic
        // uses its darker text red for the icon too.
        let low = theme == .holographic ? theme.alert : Palette.alert
        return Self.isLow(level, storedThreshold: storedThreshold) ? low : theme.action
    }

    var body: some View {
        ZStack {
            Image(systemName: symbolName)
                .scaledFont(size: 17, weight: .medium)
            if charging {
                // Cut a slightly larger bolt out of the fill, then draw the
                // bolt inside the gap, as macOS does, so it stays visible at
                // every level instead of vanishing into a full battery.
                Image(systemName: "bolt.fill")
                    .scaledFont(size: 10, weight: .black)
                    .offset(x: -1)
                    .blendMode(.destinationOut)
                Image(systemName: "bolt.fill")
                    .scaledFont(size: 8, weight: .bold)
                    .offset(x: -1)
            }
        }
        .compositingGroup()
        .frame(width: (22 * textScale).rounded(), height: (20 * textScale).rounded())
        .foregroundStyle(tint)
        .accessibilityHidden(true)
    }
}
