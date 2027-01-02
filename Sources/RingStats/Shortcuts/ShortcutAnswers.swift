import Foundation
import RingStatsCore

/// What a Shortcuts action returns: a value for the next action and a
/// sentence for Siri or the Shortcuts result.
struct ShortcutAnswer<Value: Sendable & Equatable>: Sendable, Equatable {
    let value: Value
    let dialog: String
}

/// Why a Shortcuts action could not answer. Each case tells the user what to
/// do, and none carries a health value.
enum ShortcutFailure: Error, Equatable {
    case notConnected
    case authorizationExpired
    case needsAccess(Metric)
    case needsBatteryAccess
    case noData(Metric)
    case unavailable(Metric)
    case batteryUnavailable
    /// The provider has no ring battery to report, so retrying cannot help.
    case batteryNotReported

    /// The sentence Shortcuts shows, naming the provider.
    func message(provider: String) -> String {
        switch self {
        case .notConnected:
            "Ring Stats is not connected to \(provider). Open Ring Stats to connect."
        case .authorizationExpired:
            "Your \(provider) authorization has expired. Open Ring Stats to reauthorize."
        case .needsAccess(let metric):
            "Ring Stats does not have \(provider) permission for \(metric.title). Reauthorize in Ring Stats with that stat shown."
        case .needsBatteryAccess:
            "Ring Stats does not have \(provider) permission for the ring battery. Reauthorize in Ring Stats."
        case .noData(let metric):
            "\(provider) has no \(metric.title) data yet. Open the \(provider) phone app to sync."
        case .unavailable(let metric):
            "\(metric.title) could not be fetched from \(provider). Try again shortly."
        case .batteryUnavailable:
            "The ring battery could not be fetched from \(provider). Try again shortly."
        case .batteryNotReported:
            "\(provider) does not share the ring battery level."
        }
    }
}

/// Answers Shortcuts actions from the running app's model. Values are read from
/// memory, after the same refresh a popover open would do, so nothing is
/// written to disk. The refresh includes the stats the popover and the menu bar
/// show, so a Shortcut does not leave either with a partial snapshot.
@MainActor
enum ShortcutAnswers {
    static func reading(
        for metric: Metric,
        model: AppViewModel,
        requested: Set<Metric>,
        now: () -> Date = { Date() }
    ) async throws(ShortcutFailure) -> ShortcutAnswer<String> {
        try await refresh(model: model, metrics: requested.union([metric]))
        guard let reading = model.snapshot.readings[metric] else {
            throw .unavailable(metric)
        }
        switch reading.availability {
        case .available, .stale:
            return ShortcutAnswer(value: reading.value, dialog: dialog(for: metric, reading: reading, now: now()))
        case .permissionRequired:
            throw .needsAccess(metric)
        case .noData:
            throw .noData(metric)
        case .unavailable:
            throw .unavailable(metric)
        }
    }

    static func battery(model: AppViewModel, requested: Set<Metric>) async throws(ShortcutFailure) -> ShortcutAnswer<Int> {
        guard model.descriptor.capabilities.reportsBattery else { throw .batteryNotReported }
        try await refresh(model: model, metrics: requested)
        guard let battery = model.snapshot.battery, let level = battery.level else {
            throw model.snapshot.batteryNeedsPermission ? .needsBatteryAccess : .batteryUnavailable
        }
        var sentence = "Ring battery \(level)%"
        if battery.isCharging {
            sentence += level >= 100 ? ", charged" : ", charging"
        }
        if model.snapshot.batteryIsStale {
            sentence += ". The latest refresh failed, so this is the last known level"
        }
        return ShortcutAnswer(value: level, dialog: sentence + ".")
    }

    private static func refresh(model: AppViewModel, metrics: Set<Metric>) async throws(ShortcutFailure) {
        if !model.connected {
            await model.updateConnectionState()
        }
        if model.state == .authorizationExpired { throw .authorizationExpired }
        guard model.connected else { throw .notConnected }
        await model.refreshOnOpen(metrics: metrics)
        if model.state == .authorizationExpired { throw .authorizationExpired }
    }

    private static func dialog(for metric: Metric, reading: MetricReading, now: Date) -> String {
        var sentence = switch metric {
        case .heartRate: "\(metric.title) \(reading.value) bpm"
        default: "\(metric.title) \(SpokenText.value(reading.value, of: metric))" + (reading.detail.map { ", \($0)" } ?? "")
        }
        // Before the morning sync the newest score is an earlier day's. The
        // popover labels it; a spoken answer must too.
        if let earlier = MetricGauge.earlierDayLabel(sourceDay: reading.sourceDay, now: now) {
            sentence += ", from \(earlier)"
        }
        if reading.availability == .stale {
            sentence += ". The latest refresh failed, so this is the last known value"
        }
        return sentence + "."
    }
}
