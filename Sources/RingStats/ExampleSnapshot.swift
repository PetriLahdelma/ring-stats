import Foundation
import RingStatsCore

/// Made-up values for trying the popover before connecting. They are drawn by
/// the popover only and never enter the model's snapshot, so Shortcuts,
/// notifications, and the menu bar value cannot mistake them for the user's.
enum ExampleSnapshot {
    static func make(now: Date = Date()) -> HealthSnapshot {
        let today = QueryDates.dayString(for: now)
        return HealthSnapshot(
            readings: [
                .readiness: MetricReading(value: "82", detail: "Good", score: 82, sourceDay: today),
                .sleep: MetricReading(value: "76", detail: "Good", score: 76, sourceDay: today),
                .activity: MetricReading(value: "88", detail: "Optimal", score: 88, sourceDay: today),
                .heartRate: MetricReading(
                    value: "61",
                    detail: "bpm",
                    score: nil,
                    observedAt: now.addingTimeInterval(-5 * 60)
                ),
                .stress: MetricReading(value: "35m", detail: "Normal", score: nil, sourceDay: today),
                .resilience: MetricReading(value: "Solid", detail: "Long-term", score: nil, sourceDay: today),
            ],
            battery: BatteryReading(level: 68, isCharging: false),
            fetchedAt: now
        )
    }
}
