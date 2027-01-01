import Foundation
import Testing
@testable import RingStats
@testable import RingStatsCore

/// The optional value beside the menu-bar icon.
struct MenuBarValueTests {
    private let now = Date(timeIntervalSince1970: 30_000)

    private func snapshot(battery: BatteryReading?, batteryIsStale: Bool = false) -> HealthSnapshot {
        HealthSnapshot(
            readings: [
                .readiness: MetricReading(value: "84", detail: "Good", score: 84),
                .heartRate: MetricReading(value: "58", detail: "bpm", score: nil, observedAt: now),
                .sleep: MetricReading(value: "78", detail: "Good", score: 78).markedStale(fetchedAt: now),
                .activity: MetricReading.placeholder(for: nil),
            ],
            battery: battery,
            fetchedAt: now,
            batteryIsStale: batteryIsStale
        )
    }

    @Test func offByDefaultAndUnknownValuesFallBackToNothing() {
        #expect(MenuBarValuePreference.resolve(nil) == .nothing)
        #expect(MenuBarValuePreference.resolve("bogus") == .nothing)
        #expect(MenuBarValuePreference.nothing.text(for: snapshot(battery: nil)) == nil)
    }

    @Test func showsTheChosenStatAndKeepsAStaleOne() {
        let snapshot = snapshot(battery: nil)
        #expect(MenuBarValuePreference.readiness.text(for: snapshot) == "84")
        #expect(MenuBarValuePreference.heartRate.text(for: snapshot) == "58 bpm")
        #expect(MenuBarValuePreference.sleep.text(for: snapshot) == "78")
        // A placeholder has no value to show.
        #expect(MenuBarValuePreference.activity.text(for: snapshot) == nil)
        // Values that would not read on their own are not offered.
        #expect(MenuBarValuePreference.resolve("stress") == .nothing)
        #expect(MenuBarValuePreference.readiness.accessibilityLabel(for: snapshot) == "Ring Stats, Readiness 84")
    }

    @Test func batteryShowsOnlyWhenLowAndCurrent() {
        #expect(MenuBarValuePreference.batteryWhenLow.text(for: snapshot(battery: BatteryReading(level: 76, isCharging: false))) == nil)
        #expect(MenuBarValuePreference.batteryWhenLow.text(for: snapshot(battery: BatteryReading(level: 15, isCharging: false))) == "15%")
        #expect(MenuBarValuePreference.batteryWhenLow.text(for: snapshot(battery: BatteryReading(level: 15, isCharging: false), batteryIsStale: true)) == nil)
        #expect(MenuBarValuePreference.batteryWhenLow.accessibilityLabel(for: snapshot(battery: BatteryReading(level: 15, isCharging: false))) == "Ring Stats, battery low, 15%")
        #expect(MenuBarValuePreference.nothing.accessibilityLabel(for: snapshot(battery: nil)) == "Ring Stats")
    }

    @Test func offersOnlyWhatTheProviderSupplies() {
        let everything = ProviderCapabilities(supportedMetrics: Set(Metric.allCases), reportsBattery: true, hasSandbox: false)
        #expect(MenuBarValuePreference.choices(for: everything) == MenuBarValuePreference.allCases)
        let heartRateOnly = ProviderCapabilities(supportedMetrics: [.heartRate], reportsBattery: false, hasSandbox: false)
        #expect(MenuBarValuePreference.choices(for: heartRateOnly) == [.nothing, .heartRate])
    }

    /// The menu bar stat may be hidden in the popover; it is still fetched,
    /// and its permission is still requested.
    @Test func requestedStatsIncludeTheMenuBarOne() {
        let configuration = MetricConfiguration(order: Metric.allCases, hidden: [.heartRate, .resilience]).encoded
        #expect(!RequestedMetrics.resolve(configuration: configuration, menuBarValue: nil).contains(.heartRate))
        let requested = RequestedMetrics.resolve(configuration: configuration, menuBarValue: "heart-rate")
        #expect(requested == [.readiness, .sleep, .activity, .stress, .heartRate])
    }

    @Test func everyChoiceHasATitle() {
        for choice in MenuBarValuePreference.allCases {
            #expect(!choice.title.isEmpty && choice.title != choice.rawValue, "\(choice)")
        }
    }
}
