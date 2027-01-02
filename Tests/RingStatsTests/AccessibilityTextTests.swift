import AppKit
import Foundation
import SwiftUI
import Testing
@testable import RingStats
@testable import RingStatsCore

/// What VoiceOver, Voice Control, and Siri are given to say.
@MainActor
struct AccessibilityTextTests {
    private let now = Date(timeIntervalSince1970: 1_790_467_200)

    /// "15m ago" is heard as fifteen meters, "2h" as two aitch.
    @Test func agesAreSpokenInWords() {
        func age(_ seconds: TimeInterval) -> String { SpokenText.age(since: now.addingTimeInterval(-seconds), now: now) }
        #expect(age(5) == "just now")
        #expect(age(-5) == "just now")
        #expect(age(60) == "1 minute ago")
        #expect(age(900) == "15 minutes ago")
        #expect(age(3_600) == "1 hour ago")
        #expect(age(3 * 86_400) == "3 days ago")
    }

    @Test func stressIsSpokenAsMinutes() {
        #expect(SpokenText.value("42m", of: .stress) == "42 minutes")
        #expect(SpokenText.value("1m", of: .stress) == "1 minute")
        #expect(SpokenText.value("—", of: .stress) == "—")
        #expect(SpokenText.value("84", of: .sleep) == "84")
        let reading = MetricReading(value: "42m", detail: "Normal", score: nil)
        #expect(MetricGauge.accessibilityLabel(metric: .stress, reading: reading, pending: false, now: now)
            == "Stress, 42 minutes, Normal")
    }

    /// The tile shows how old a heart-rate sample is, so it is spoken too.
    @Test func heartRateSpeaksItsUnitAndAge() {
        let reading = MetricReading(value: "58", detail: "bpm", score: nil, observedAt: now.addingTimeInterval(-420))
        #expect(MetricGauge.accessibilityLabel(metric: .heartRate, reading: reading, pending: false, now: now)
            == "Heart rate, 58 bpm, 7 minutes ago")
    }

    /// A tile without a value says why instead of reading its dash.
    @Test func emptyTilesNeverReadADash() {
        for failure in [nil, RingStatsError.insufficientScope, .timedOut] {
            let label = MetricGauge.accessibilityLabel(
                metric: .sleep, reading: .placeholder(for: failure), pending: false, now: now
            )
            #expect(!label.contains("—"), "\(label)")
            #expect(label.hasPrefix("Sleep, "), "\(label)")
        }
        let unknown = BatteryRow(battery: BatteryReading(level: nil, isCharging: true), loading: false, theme: .ringStats)
        #expect(unknown.accessibilityDescription == "Battery level unknown, Charging")
    }

    @Test func aStaleBatterySpeaksItsAge() {
        let row = BatteryRow(
            battery: BatteryReading(level: 40, isCharging: false),
            loading: false,
            stale: true,
            staleSince: Date().addingTimeInterval(-7_300),
            theme: .ringStats
        )
        #expect(row.accessibilityDescription == "Battery 40%, Not charging, not updated, last read 2 hours ago")
    }

    @Test func connectionResultsAreAnnouncedButCancellingIsNot() {
        #expect(ConnectionAnnouncement.afterReauthorizing(error: nil, refreshed: true) == "Permissions updated")
        #expect(ConnectionAnnouncement.afterReauthorizing(error: "No access", refreshed: true) == "No access")
        #expect(ConnectionAnnouncement.afterReauthorizing(error: nil, refreshed: false) == nil)
        #expect(ConnectionAnnouncement.afterDisconnecting(error: nil, provider: "Oura").hasPrefix("Disconnected from Oura"))
        #expect(ConnectionAnnouncement.afterDisconnecting(error: "Keychain locked", provider: "Oura") == "Keychain locked")
    }

    /// The largest step doubles text, which WCAG 1.4.4 asks for.
    @Test func textReachesTwiceItsStandardSize() {
        #expect(TextSizePreference.allCases.map(\.scale).max() == 2)
        #expect(TextSizePreference.allCases.map(\.scale) == TextSizePreference.allCases.map(\.scale).sorted())
        #expect(PopoverLayout.topPadding(scale: 1) == 32)
        #expect(PopoverLayout.topPadding(scale: 2) == 38)
    }

    /// The report scrolls with the arrow keys and lets Tab and Escape out.
    @Test func theDiagnosticsReportScrollsFromTheKeyboard() throws {
        let lines = (1...200).map { "line \($0)" }.joined(separator: "\n")
        let scroller = ReportScroller()
        let hosting = NSHostingView(rootView: ReportTextView(
            text: lines, fontSize: 10, scroller: scroller, keyboardFocused: .constant(false)
        ))
        hosting.frame = NSRect(x: 0, y: 0, width: 400, height: 200)
        let window = EscapeClosingWindow(contentRect: hosting.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        func find(_ view: NSView) -> ReadOnlyTextView? {
            (view as? ReadOnlyTextView) ?? view.subviews.lazy.compactMap(find).first
        }
        let textView = try #require(find(hosting))
        let clip = try #require(textView.enclosingScrollView?.contentView)
        #expect(textView.accessibilityLabel() == "Diagnostics report")
        #expect(textView.frame.height > clip.bounds.height)
        // From the SwiftUI container, with Keyboard navigation off.
        let start = clip.bounds.minY
        #expect(scroller.handle(.downArrow) == .handled)
        #expect(clip.bounds.minY > start)
        #expect(scroller.handle(.end) == .handled)
        #expect(clip.bounds.maxY >= textView.frame.maxY - 20)
        #expect(scroller.handle(.home) == .handled)
        #expect(clip.bounds.minY <= start + 1)
        #expect(scroller.handle(.escape) == .ignored)
        // In the text view itself, after a click or with the setting on.
        #expect(window.makeFirstResponder(textView))
        let top = clip.bounds.minY
        for _ in 0..<5 { textView.moveDown(nil) }
        #expect(clip.bounds.minY > top)
        textView.cancelOperation(nil)
        #expect(!window.isVisible)
    }
}
