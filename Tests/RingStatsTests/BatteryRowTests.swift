import Foundation
import Testing
@testable import RingStats
@testable import RingStatsCore

/// What the battery row says for each charging state.
@MainActor
struct BatteryRowTests {
    private func row(_ battery: BatteryReading?, needsPermission: Bool = false) -> BatteryRow {
        BatteryRow(battery: battery, loading: false, needsPermission: needsPermission, theme: .ringStats)
    }

    @Test func notChargingShowsNoText() {
        #expect(BatteryRow.chargeState(for: BatteryReading(level: 76, isCharging: false)) == nil)
        #expect(BatteryRow.chargeState(for: BatteryReading(level: 100, isCharging: false)) == nil)
    }

    @Test func chargingReadsChargingUntilFull() {
        #expect(BatteryRow.chargeState(for: BatteryReading(level: 99, isCharging: true)) == "Charging")
        #expect(BatteryRow.chargeState(for: BatteryReading(level: nil, isCharging: true)) == "Charging")
        #expect(BatteryRow.chargeState(for: BatteryReading(level: 100, isCharging: true)) == "Charged")
    }

    @Test func voiceOverAlwaysHearsTheChargingState() {
        #expect(row(BatteryReading(level: 76, isCharging: false)).accessibilityDescription
            == "Battery 76%, Not charging")
        #expect(row(BatteryReading(level: 64, isCharging: true)).accessibilityDescription
            == "Battery 64%, Charging")
        #expect(row(BatteryReading(level: 100, isCharging: true)).accessibilityDescription
            == "Battery 100%, Charged")
    }

    @Test func theIconWarnsBelowTheChosenLevel() {
        #expect(BatteryStatusIcon.isLow(25, storedThreshold: 30))
        #expect(!BatteryStatusIcon.isLow(30, storedThreshold: 30))
        #expect(!BatteryStatusIcon.isLow(15, storedThreshold: 10))
        // A level the picker does not offer falls back to the default, 20%.
        #expect(BatteryStatusIcon.isLow(19, storedThreshold: 0))
        #expect(!BatteryStatusIcon.isLow(20, storedThreshold: 0))
        // An unknown level warns, whatever the choice.
        #expect(BatteryStatusIcon.isLow(nil, storedThreshold: 10))
    }

    @Test func missingReadingsStillExplainThemselves() {
        #expect(row(nil).accessibilityDescription == "Battery, Unavailable")
        #expect(row(nil, needsPermission: true).accessibilityDescription == "Battery, Needs access")
    }

    @Test func theIconFillFollowsTheLevel() {
        #expect(BatteryGlyph.fillFraction(nil) == 0)
        #expect(BatteryGlyph.fillFraction(0) == 0)
        // A nearly empty ring still shows a sliver, unlike an empty one.
        #expect(BatteryGlyph.fillFraction(1) == 0.08)
        #expect(BatteryGlyph.fillFraction(64) == 0.64)
        #expect(BatteryGlyph.fillFraction(100) == 1)
        #expect(BatteryGlyph.fillFraction(130) == 1)
    }
}
