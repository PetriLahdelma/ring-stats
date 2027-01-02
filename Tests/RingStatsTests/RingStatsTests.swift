import AppKit
import Foundation
import SwiftUI
import Testing
@testable import RingStats
@testable import RingStatsCore
@testable import RingStatsOura

@Test func scoreBandsMatchPublishedThresholds() {
    #expect(ScoreBand.label(for: 92) == "Optimal")
    #expect(ScoreBand.label(for: 85) == "Optimal")
    #expect(ScoreBand.label(for: 84) == "Good")
    #expect(ScoreBand.label(for: 70) == "Good")
    #expect(ScoreBand.label(for: 69) == "Fair")
    #expect(ScoreBand.label(for: 60) == "Fair")
    #expect(ScoreBand.label(for: 59) == "Pay attention")
    #expect(ScoreBand.label(for: nil) == "No data")
}

@Test func boundedRangeCoversTwoDaysBackThroughTomorrowBoundary() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = try #require(ISO8601DateFormatter().date(from: "2026-09-26T18:00:00Z"))
    let range = QueryDates.boundedRange(now: now, calendar: calendar)
    #expect(range.start == "2026-09-24")
    #expect(range.end == "2026-09-27")
}

/// The query dates follow the calendar's time zone, not the machine's, so
/// a day boundary is the user's and the test is the same on every Mac.
/// Oura's days are Gregorian whatever calendar the Mac uses. The Buddhist
/// calendar, the default in Thailand, asked for the year 2569.
@Test(arguments: [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura])
func providerDaysAreGregorianInEveryCalendar(identifier: Calendar.Identifier) throws {
    var calendar = Calendar(identifier: identifier)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = try #require(ISO8601DateFormatter().date(from: "2026-09-26T12:00:00Z"))

    let range = QueryDates.boundedRange(now: now, calendar: calendar)
    #expect(range.start == "2026-09-24")
    #expect(range.end == "2026-09-27")
    #expect(QueryDates.dayString(for: now, calendar: calendar) == "2026-09-26")
    #expect(MetricGauge.earlierDayLabel(sourceDay: "2026-09-26", now: now, calendar: calendar) == nil)
    #expect(MetricGauge.earlierDayLabel(sourceDay: "2026-09-25", now: now, calendar: calendar) == "yesterday")
}

@Test func dayStringHonorsCalendarTimeZone() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 7_200)!
    let lateUTC = try #require(ISO8601DateFormatter().date(from: "2026-09-26T23:30:00Z"))
    #expect(QueryDates.dayString(for: lateUTC, calendar: calendar) == "2026-09-27")
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    #expect(QueryDates.dayString(for: lateUTC, calendar: utc) == "2026-09-26")
}

@Test func batteryDecodesCurrentFields() throws {
    let json = #"{"data":[{"level":73,"charging":true,"in_charger":true,"timestamp":"2026-09-26T12:00:00+00:00"}]}"#.data(using: .utf8)!
    let envelope = try JSONDecoder().decode(BatteryEnvelope.self, from: json)
    #expect(envelope.data.first?.level == 73)
    #expect(envelope.data.first?.charging == true)
    #expect(envelope.data.first?.inCharger == true)
}

@Test func refreshStatusShowsSpinnerWhileRefreshing() throws {
    let now = Date(timeIntervalSince1970: 10_000)
    let status = try #require(
        PopoverTimestampText.refreshStatus(
            isRefreshing: true,
            outcome: .succeeded(at: now.addingTimeInterval(-600)),
            lastUpdatedAt: now.addingTimeInterval(-600),
            now: now,
            refreshInterval: 300
        )
    )
    #expect(status.label == "Refreshing…")
    #expect(status.showsSpinner)
    #expect(status.isVisible)
    #expect(!status.isRetryable)
}

/// A fetch that worked but returned no scores must not read as "Updated"
/// above a strip of empty tiles; it says what happened and stays retryable.
@Test func aSuccessfulFetchWithNothingPublishedSaysSo() throws {
    let now = Date(timeIntervalSince1970: 10_000)
    let status = try #require(
        PopoverTimestampText.refreshStatus(
            isRefreshing: false,
            outcome: .succeeded(at: now.addingTimeInterval(-120)),
            lastUpdatedAt: now.addingTimeInterval(-120),
            now: now,
            refreshInterval: 300,
            nothingPublished: true
        )
    )
    #expect(status.label == "Checked 2m ago · nothing published yet")
    #expect(status.tone == .neutral)
    #expect(status.isRetryable)
}

/// "Updated just now" confirms a refresh for a few seconds, then fades so the
/// popover is not captioned all the time. The age comes back once the data is
/// older than the refresh interval, where it is a freshness warning.
@Test func successConfirmationFadesThenReturnsWhenStale() throws {
    let refreshedAt = Date(timeIntervalSince1970: 10_000)
    func status(after seconds: TimeInterval) throws -> RefreshStatusPresentation {
        try #require(
            PopoverTimestampText.refreshStatus(
                isRefreshing: false,
                outcome: .succeeded(at: refreshedAt),
                lastUpdatedAt: refreshedAt,
                now: refreshedAt.addingTimeInterval(seconds),
                refreshInterval: 300
            )
        )
    }
    #expect(try status(after: 0).isVisible)
    #expect(try status(after: 0).label == "Updated just now")
    #expect(try status(after: 2.9).isVisible)
    #expect(!(try status(after: 3).isVisible))
    #expect(!(try status(after: 120).isVisible))
    #expect(try status(after: 120).label == "Updated 2m ago", "the label stays populated so the text can fade")
    #expect(!(try status(after: 299).isVisible))
    #expect(try status(after: 300).isVisible)
    #expect(try status(after: 300).isRetryable)
}

/// An empty day's "nothing published yet" is a warning, not a confirmation,
/// so it never fades.
@Test func nothingPublishedStaysVisible() throws {
    let refreshedAt = Date(timeIntervalSince1970: 10_000)
    let status = try #require(
        PopoverTimestampText.refreshStatus(
            isRefreshing: false,
            outcome: .succeeded(at: refreshedAt),
            lastUpdatedAt: refreshedAt,
            now: refreshedAt.addingTimeInterval(60),
            refreshInterval: 300,
            nothingPublished: true
        )
    )
    #expect(status.isVisible)
}

@Test func agedDataKeepsItsAgeVisible() throws {
    let refreshedAt = Date(timeIntervalSince1970: 10_000)
    let status = try #require(
        PopoverTimestampText.refreshStatus(
            isRefreshing: false,
            outcome: .succeeded(at: refreshedAt),
            lastUpdatedAt: refreshedAt,
            now: refreshedAt.addingTimeInterval(720),
            refreshInterval: 300
        )
    )
    #expect(status.isVisible)
    #expect(status.label == "Updated 12m ago")
    #expect(status.tone == .neutral)
}

@Test func failuresStayVisibleInAlertTone() throws {
    let now = Date(timeIntervalSince1970: 10_000)
    let failed = try #require(
        PopoverTimestampText.refreshStatus(
            isRefreshing: false,
            outcome: .failed(at: now),
            lastUpdatedAt: now.addingTimeInterval(-3_900),
            now: now.addingTimeInterval(60),
            refreshInterval: 300
        )
    )
    #expect(failed.label == "Update failed · 1h ago · Retry")
    #expect(failed.accessibility == "Update failed. Showing values from 1 hour ago. Retry.")
    #expect(failed.tone == .alert)
    #expect(failed.isVisible)
    #expect(failed.isRetryable)

    let partial = try #require(
        PopoverTimestampText.refreshStatus(
            isRefreshing: false,
            outcome: .partial(at: now),
            lastUpdatedAt: now,
            now: now.addingTimeInterval(60),
            refreshInterval: 300
        )
    )
    #expect(partial.label == "Some stats stale · 1m ago · Retry")
    // Voice Control finds a control by the start of what it shows.
    #expect(partial.accessibility.hasPrefix("Some stats stale. Updated 1 minute ago"))
    #expect(partial.tone == .alert)
    #expect(partial.isVisible)
}

@Test func noStatusBeforeTheFirstRefresh() {
    #expect(
        PopoverTimestampText.refreshStatus(
            isRefreshing: false,
            outcome: .none,
            lastUpdatedAt: nil,
            now: Date(),
            refreshInterval: 300
        ) == nil
    )
}

@Test func staleTileSaysSoInTextAndToVoiceOver() {
    let now = Date(timeIntervalSince1970: 20_000)
    let stale = MetricReading(value: "80", detail: "Good", score: 80).markedStale(fetchedAt: now.addingTimeInterval(-7_200))
    // Sighted users see the age too, not only VoiceOver.
    #expect(MetricGauge.detailText(reading: stale, pending: false, now: now) == "Stale · 2h")
    #expect(MetricGauge.staleAge(since: now.addingTimeInterval(-90), now: now) == "1m")
    #expect(MetricGauge.staleAge(since: now.addingTimeInterval(-3 * 86_400), now: now) == "3d")
    let unknownAge = MetricReading(value: "80", detail: "Good", score: 80).markedStale()
    #expect(MetricGauge.detailText(reading: unknownAge, pending: false, now: now) == "Not updated")
    let spoken = MetricGauge.accessibilityLabel(metric: .activity, reading: stale, pending: false, now: now)
    #expect(spoken.hasPrefix("Activity, 80, Good. Not updated; showing the last known value"), "\(spoken)")
    #expect(spoken.contains("2 hours ago"), "\(spoken)")
    #expect(
        MetricGauge.accessibilityLabel(metric: .activity, reading: unknownAge, pending: false, now: now)
            == "Activity, 80, Good. Not updated; showing the last known value."
    )
}

@Test func metricStripReportsOverflowOnlyAtEdgesWithHiddenStats() {
    // Six tiles need 6 * 92 + 5 * 16 = 632 pt.
    let content: CGFloat = 632
    #expect(
        MetricStripLayout.overflow(contentWidth: content, viewportWidth: 700, contentMinX: 0)
            == MetricStripOverflow(leading: false, trailing: false)
    )
    #expect(
        MetricStripLayout.overflow(contentWidth: content, viewportWidth: 372, contentMinX: 0)
            == MetricStripOverflow(leading: false, trailing: true)
    )
    #expect(
        MetricStripLayout.overflow(contentWidth: content, viewportWidth: 372, contentMinX: -130)
            == MetricStripOverflow(leading: true, trailing: true)
    )
    #expect(
        MetricStripLayout.overflow(contentWidth: content, viewportWidth: 372, contentMinX: -260)
            == MetricStripOverflow(leading: true, trailing: false)
    )
}

@Test func tokenExpiryUsesResponseLifetime() {
    let now = Date(timeIntervalSince1970: 1_000)
    let response = TokenResponse(accessToken: "access", refreshToken: "refresh", expiresIn: 3600)
    let token = response.token(now: now)
    #expect(token.expiresAt == Date(timeIntervalSince1970: 4_600))
}

@Test func metricEndpointsAreStable() {
    #expect(Metric.readiness.dailyScoreEndpoint == "daily_readiness")
    #expect(Metric.sleep.dailyScoreEndpoint == "daily_sleep")
    #expect(Metric.activity.dailyScoreEndpoint == "daily_activity")
    #expect(Metric.heartRate.dailyScoreEndpoint == nil)
    #expect(Metric.stress.dailyScoreEndpoint == nil)
    #expect(Metric.resilience.dailyScoreEndpoint == nil)
    #expect(Metric.defaultVisible == [.readiness, .sleep, .activity, .heartRate, .stress])
}

@Test @MainActor func finishedMetricWithoutReadingDoesNotRemainPending() {
    #expect(MenuPopoverView.metricIsPending(reading: nil, loading: true))
    #expect(!MenuPopoverView.metricIsPending(reading: nil, loading: false))
    let reading = MetricReading(value: "72", detail: "Good", score: 72)
    #expect(!MenuPopoverView.metricIsPending(reading: reading, loading: true))
}

@Test @MainActor func popoverShellMeasuresToFiniteContentHeight() {
    let geometry = PopoverGeometryModel()
    let controller = NSHostingController(
        rootView: MenuPopoverShell(geometry: geometry) {
            Color.clear.frame(width: 420, height: 250)
        }
    )
    let size = controller.sizeThatFits(in: NSSize(width: 420, height: 800))
    #expect(size.width == 420)
    #expect(size.height == 250 + MenuPopoverBubbleShape.arrowHeight)
}

@Test func popoverWidthClampsToSupportedRange() {
    #expect(PopoverLayout.defaultWidth == 680)
    #expect(PopoverLayout.clampedWidth(300, availableWidth: 1_000) == 420)
    #expect(PopoverLayout.clampedWidth(640, availableWidth: 1_000) == 640)
    #expect(PopoverLayout.clampedWidth(1_000, availableWidth: 1_000) == 840)
    #expect(PopoverLayout.clampedWidth(800, availableWidth: 700) == 700)
}

/// A resize ends on a width that shows whole tiles: four at the narrowest,
/// seven at the widest, never a sliced fourth tile at 420.
@Test func resizeSnapsToWholeTiles() {
    #expect(PopoverLayout.snappedWidth(420) == 464)
    #expect(PopoverLayout.snappedWidth(500) == 464)
    #expect(PopoverLayout.snappedWidth(540) == 572)
    #expect(PopoverLayout.snappedWidth(680) == 680)
    #expect(PopoverLayout.snappedWidth(784) == 788)
    #expect(PopoverLayout.snappedWidth(840) == 788)
    // Extra Large tiles are wider, so fewer fit; the width still shows whole ones.
    let large = PopoverLayout.snappedWidth(680, scale: TextSizePreference.extraLarge.scale)
    let layout = MetricStripLayout(scale: TextSizePreference.extraLarge.scale)
    #expect((large - 48 + layout.spacing).truncatingRemainder(dividingBy: layout.stride) == 0)
}

/// A failed stat with nothing to show names the action; the tile is the retry.
@Test func unavailableTileOffersRetry() {
    let now = Date(timeIntervalSince1970: 90_000)
    let unavailable = MetricReading.placeholder(for: .timedOut)
    #expect(MetricGauge.detailText(reading: unavailable, pending: false, now: now) == "Retry")
    #expect(MetricGauge.detailText(reading: unavailable, pending: true, now: now) == "Updating…")
    #expect(MetricGauge.accessibilityLabel(metric: .sleep, reading: unavailable, pending: false, now: now) == "Sleep, unavailable. Retry.")
}

@Test @MainActor func statusPopoverSupportsNativeHorizontalResize() {
    let panel = StatusPopoverPanel()
    #expect(panel.styleMask.contains(.resizable))
    #expect(panel.styleMask.contains(.borderless))
    #expect(panel.styleMask.contains(.nonactivatingPanel))
    #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
}

@Test @MainActor func statusPopoverEscapeInvokesCancellationHandler() {
    let panel = StatusPopoverPanel()
    var cancellationCount = 0
    panel.onCancel = { cancellationCount += 1 }

    #expect(panel.canBecomeKey)
    panel.cancelOperation(nil)

    #expect(cancellationCount == 1)
}

@Test func extendedMetricPayloadsDecodePublishedFields() throws {
    let heartJSON = #"{"data":[{"timestamp":"2026-09-26T12:00:00Z","bpm":80,"source":"awake"}]}"#.data(using: .utf8)!
    let stressJSON = #"{"data":[{"day":"2026-09-26","day_summary":"normal","recovery_high":1200,"stress_high":900}]}"#.data(using: .utf8)!
    let resilienceJSON = #"{"data":[{"day":"2026-09-26","level":"solid"}]}"#.data(using: .utf8)!

    let heart = try JSONDecoder().decode(HeartRateEnvelope.self, from: heartJSON)
    let stress = try JSONDecoder().decode(DailyStressEnvelope.self, from: stressJSON)
    let resilience = try JSONDecoder().decode(DailyResilienceEnvelope.self, from: resilienceJSON)

    #expect(heart.data.first?.bpm == 80)
    #expect(stress.data.first?.stressHigh == 900)
    #expect(stress.data.first?.daySummary == "normal")
    #expect(resilience.data.first?.level == "solid")
}

@Test func metricConfigurationPersistsOrderAndVisibility() {
    var configuration = MetricConfiguration.default
    configuration.order.swapAt(0, 1)
    configuration.hidden.insert(.stress)
    let decoded = MetricConfiguration.decode(configuration.encoded)

    #expect(decoded.order.first == .sleep)
    #expect(decoded.hidden.contains(.stress))
    #expect(decoded.hidden.contains(.resilience))
}

@Test func metricConfigurationSupportsPopoverDragOrdering() {
    var configuration = MetricConfiguration.default
    configuration.hidden.insert(.stress)

    let movedBefore = configuration.moving(.activity, relativeTo: .readiness, after: false)
    #expect(movedBefore.order.prefix(3) == [.activity, .readiness, .sleep])
    #expect(movedBefore.hidden.contains(.stress))

    let movedAfter = movedBefore.moving(.activity, relativeTo: .sleep, after: true)
    #expect(movedAfter.order.prefix(3) == [.readiness, .sleep, .activity])
    #expect(movedAfter.hidden.contains(.stress))
}

@Test func metricConfigurationSupportsNativeListReordering() {
    var configuration = MetricConfiguration.default
    configuration.hidden.insert(.stress)

    let firstToLast = configuration.moving(
        fromOffsets: IndexSet(integer: 0),
        toOffset: configuration.order.count
    )
    #expect(firstToLast.order.last == .readiness)
    #expect(firstToLast.hidden == configuration.hidden)

    let lastToFirst = configuration.moving(
        fromOffsets: IndexSet(integer: configuration.order.count - 1),
        toOffset: 0
    )
    #expect(lastToFirst.order.first == .resilience)
    #expect(lastToFirst.hidden == configuration.hidden)

    let multiple = configuration.moving(
        fromOffsets: IndexSet([1, 2]),
        toOffset: 5
    )
    #expect(multiple.order == [.readiness, .heartRate, .stress, .sleep, .activity, .resilience])
    #expect(multiple.hidden == configuration.hidden)
}

@Test func metricConfigurationNativeReorderingRejectsInvalidAndNoOpMoves() {
    let configuration = MetricConfiguration.default
    #expect(configuration.moving(fromOffsets: [], toOffset: 0) == configuration)
    #expect(configuration.moving(fromOffsets: IndexSet(integer: 99), toOffset: 0) == configuration)
    #expect(configuration.moving(fromOffsets: IndexSet(integer: 0), toOffset: 99) == configuration)
    #expect(configuration.moving(.readiness, by: -1) == configuration)
    #expect(configuration.moving(.resilience, by: 1) == configuration)
    #expect(configuration.moving(.sleep, by: 0) == configuration)
}

@Test func metricReorderCapabilitiesExposeOnlyPossibleBoundaryActions() throws {
    let configuration = MetricConfiguration.default
    let first = try #require(configuration.reorderCapabilities(for: .readiness))
    #expect(first.position == 1)
    #expect(first.total == configuration.order.count)
    #expect(!first.canMoveUp)
    #expect(first.canMoveDown)

    let middle = try #require(configuration.reorderCapabilities(for: .activity))
    #expect(middle.canMoveUp)
    #expect(middle.canMoveDown)

    let last = try #require(configuration.reorderCapabilities(for: .resilience))
    #expect(last.position == configuration.order.count)
    #expect(last.canMoveUp)
    #expect(!last.canMoveDown)

    let moved = configuration.moving(.readiness, by: 1)
    let movedReadiness = try #require(moved.reorderCapabilities(for: .readiness))
    #expect(movedReadiness.position == 2)
    #expect(movedReadiness.canMoveUp)
}

@Test func metricReorderSessionPreviewsMovementWithoutMutatingStoredConfiguration() {
    let configuration = MetricConfiguration.default
    var session = MetricReorderSession(source: .activity, configuration: configuration)
    let translationPastHeartRate = MetricStripLayout.centerX(at: 3)
        + MetricStripLayout.reorderHysteresis
        - MetricStripLayout.centerX(at: 2)
        + 0.5

    let didMove = session.update(translationX: translationPastHeartRate)
    #expect(didMove)
    #expect(
        session.provisional.visibleMetrics
            == [.readiness, .sleep, .heartRate, .activity, .stress]
    )
    #expect(configuration.visibleMetrics == Metric.defaultVisible)
    #expect(session.original == configuration.normalized)
}

@Test func metricReorderSessionMovesOnlyAfterCrossingANeighborCenter() {
    let configuration = MetricConfiguration.default
    let sourceCenter = MetricStripLayout.centerX(at: 1)
    let leftThreshold = MetricStripLayout.centerX(at: 0)
        - MetricStripLayout.reorderHysteresis
    let beforeThreshold = leftThreshold - sourceCenter + 0.5
    let afterThreshold = leftThreshold - sourceCenter - 0.5

    var beforeMidpoint = MetricReorderSession(source: .sleep, configuration: configuration)
    let movedBeforeMidpoint = beforeMidpoint.update(translationX: beforeThreshold)
    #expect(!movedBeforeMidpoint)
    #expect(beforeMidpoint.provisional == configuration.normalized)

    var atMidpoint = MetricReorderSession(source: .sleep, configuration: configuration)
    let movedAtMidpoint = atMidpoint.update(translationX: afterThreshold)
    #expect(movedAtMidpoint)
    #expect(atMidpoint.provisional.visibleMetrics.prefix(2) == [.sleep, .readiness])
}

@Test func metricReorderSessionCanMoveAcrossMultipleNeighborsWithoutJitter() {
    let configuration = MetricConfiguration.default
    var session = MetricReorderSession(source: .readiness, configuration: configuration)
    let translationPastStress = MetricStripLayout.centerX(at: 4)
        + MetricStripLayout.reorderHysteresis
        - MetricStripLayout.centerX(at: 0)
        + 0.5

    let movedAcrossStrip = session.update(translationX: translationPastStress)
    #expect(movedAcrossStrip)
    #expect(session.provisional.visibleMetrics.last == .readiness)
    let repeatedUpdateMoved = session.update(translationX: translationPastStress)
    #expect(!repeatedUpdateMoved)
}

@Test func metricReorderSessionRestoresItsOriginalPreview() {
    let configuration = MetricConfiguration.default
    var session = MetricReorderSession(source: .activity, configuration: configuration)
    let translationPastHeartRate = MetricStripLayout.centerX(at: 3)
        + MetricStripLayout.reorderHysteresis
        - MetricStripLayout.centerX(at: 2)
        + 0.5

    let didMove = session.update(translationX: translationPastHeartRate)
    #expect(didMove)
    let didReset = session.resetPreview()
    #expect(didReset)
    #expect(session.provisional == configuration.normalized)
    let repeatedReset = session.resetPreview()
    #expect(!repeatedReset)
}

@Test func metricReorderOffsetsKeepSourceDirectAndShiftOnlySiblings() {
    var session = MetricReorderSession(source: .readiness, configuration: .default)
    let translation = MetricStripLayout.centerX(at: 3)
        + MetricStripLayout.reorderHysteresis
        - MetricStripLayout.centerX(at: 0)
        + 0.5
    let moved = session.update(translationX: translation)
    #expect(moved)

    #expect(session.offsetX(for: .readiness, sourceTranslationX: translation) == translation)
    #expect(session.offsetX(for: .readiness, sourceTranslationX: 37) == 37)
    #expect(session.offsetX(for: .sleep, sourceTranslationX: translation) == -MetricStripLayout.stride)
    #expect(session.offsetX(for: .activity, sourceTranslationX: translation) == -MetricStripLayout.stride)
    #expect(session.offsetX(for: .heartRate, sourceTranslationX: translation) == -MetricStripLayout.stride)
    #expect(session.offsetX(for: .stress, sourceTranslationX: translation) == 0)
    #expect(session.releaseTargetOffsetX == 3 * MetricStripLayout.stride)
}

@Test func metricReorderOffsetsRestoreAfterReverseCrossing() {
    var session = MetricReorderSession(source: .activity, configuration: .default)
    let moveRight = MetricStripLayout.centerX(at: 4)
        + MetricStripLayout.reorderHysteresis
        - MetricStripLayout.centerX(at: 2)
        + 0.5
    let movedRight = session.update(translationX: moveRight)
    #expect(movedRight)
    #expect(session.offsetX(for: .stress, sourceTranslationX: moveRight) == -MetricStripLayout.stride)

    let moveBack = -MetricStripLayout.reorderHysteresis - 10.5
    let movedBack = session.update(translationX: moveBack)
    #expect(movedBack)
    #expect(session.provisional == session.original)
    #expect(session.offsetX(for: .stress, sourceTranslationX: moveBack) == 0)
    #expect(session.releaseTargetOffsetX == 0)
}

@Test func reducedMotionReorderSettlementIsImmediate() {
    #expect(MetricReorderMotion.duration(reduceMotion: true) == 0)
    #expect(MetricReorderMotion.duration(reduceMotion: false) == 0.16)
}

@Test func validReorderReleaseExposesCommitBeforeVisualSettlement() {
    var session = MetricReorderSession(source: .activity, configuration: .default)
    let translation = MetricStripLayout.centerX(at: 4)
        + MetricStripLayout.reorderHysteresis
        - MetricStripLayout.centerX(at: 2)
        + 0.5
    let moved = session.update(translationX: translation)
    #expect(moved)

    let valid = session.resolution(isValidRelease: true)
    #expect(valid.committedConfiguration == session.provisional)
    #expect(valid.targetOffsetX == 2 * MetricStripLayout.stride)

    let invalid = session.resolution(isValidRelease: false)
    #expect(invalid.committedConfiguration == nil)
    #expect(invalid.targetOffsetX == 0)
}

@Test func metricStripContainmentRejectsHorizontalAndVerticalExits() {
    let size = CGSize(width: 632, height: 126)

    #expect(MetricStripLayout.contains(CGPoint(x: 316, y: 63), in: size))
    #expect(!MetricStripLayout.contains(CGPoint(x: -1, y: 63), in: size))
    #expect(!MetricStripLayout.contains(CGPoint(x: 633, y: 63), in: size))
    #expect(!MetricStripLayout.contains(CGPoint(x: 316, y: -1), in: size))
    #expect(!MetricStripLayout.contains(CGPoint(x: 316, y: 127), in: size))
}

@Test func appThemesHaveStablePersistenceValues() {
    #expect(AppTheme.ringStats.rawValue == "ring-stats")
    #expect(AppTheme.landscape.rawValue == "landscape")
    #expect(AppTheme.resolve("oura-original") == .landscape)
    #expect(AppTheme.holographic.rawValue == "holographic")
    #expect(AppTheme.allCases.map(\.title) == ["Ring Stats", "Landscape", "Holographic"])
}

@Test(arguments: TextSizePreference.allCases)
@MainActor func everyTileDetailFitsTheTileWithoutTruncation(textSize: TextSizePreference) {
    // The detail line is limited to one line, so anything wider than the tile
    // is silently cut off. Measure every string the app can put there, at
    // every text size.
    let anatomy = MetricTileAnatomy(scale: textSize.scale)
    let font = NSFont.systemFont(ofSize: anatomy.detailFontSize)
    let now = Date(timeIntervalSince1970: 1_790_467_200)
    var details: [String] = [60, 70, 85, 40].map { ScoreBand.label(for: $0) }
    details += ["Updating…", "No data", "Not updated", "Long-term", "Today"]
    details += ["Stale · 59m", "Stale · 23h"]
    details += ["Restored", "Normal", "Stressful"]
    details += [nil, .insufficientScope, .timedOut].compactMap { MetricReading.placeholder(for: $0).detail }
    details += [59, 3_540, 82_800].map { age in
        MetricGauge.detailText(
            reading: MetricReading(value: "58", detail: "bpm", score: nil, observedAt: now.addingTimeInterval(-Double(age))),
            pending: false,
            now: now
        )
    }
    details += [1, 6].map { daysAgo in
        let day = QueryDates.dayString(for: now.addingTimeInterval(-86_400 * Double(daysAgo)))
        return MetricGauge.detailText(
            reading: MetricReading(value: "72", detail: "Pay attention", score: 40, sourceDay: day),
            pending: false,
            now: now
        )
    }
    for detail in details {
        let width = (detail as NSString).size(withAttributes: [.font: font]).width
        #expect(width <= anatomy.width, "\"\(detail)\" is \(width) pt wide at \(textSize)")
    }
}

@Test func earlierSourceDaysAreLabelledRelativeToToday() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Helsinki"))
    let now = try #require(ISO8601DateFormatter().date(from: "2026-09-26T09:00:00Z"))
    #expect(MetricGauge.earlierDayLabel(sourceDay: "2026-09-26", now: now, calendar: calendar) == nil)
    #expect(MetricGauge.earlierDayLabel(sourceDay: "2026-09-25", now: now, calendar: calendar) == "yesterday")
    let reading = MetricReading(value: "72", detail: "Good", score: 72, sourceDay: "2026-09-25")
    #expect(MetricGauge.detailText(reading: reading, pending: false, now: now, calendar: calendar) == "From yesterday")
}

@Test @MainActor func themeTextColorsMeetWCAGContrastForSmallText() throws {
    // Palette colors follow the appearance, so resolve them under the one
    // being measured rather than whatever this Mac is set to.
    func components(
        _ color: Color,
        over background: (Double, Double, Double),
        appearance: NSAppearance.Name = .aqua
    ) throws -> (Double, Double, Double) {
        var resolved: NSColor?
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            resolved = NSColor(color).usingColorSpace(.sRGB)
        }
        let ns = try #require(resolved)
        let alpha = Double(ns.alphaComponent)
        return (
            Double(ns.redComponent) * alpha + background.0 * (1 - alpha),
            Double(ns.greenComponent) * alpha + background.1 * (1 - alpha),
            Double(ns.blueComponent) * alpha + background.2 * (1 - alpha)
        )
    }
    func luminance(_ rgb: (Double, Double, Double)) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(rgb.0) + 0.7152 * channel(rgb.1) + 0.0722 * channel(rgb.2)
    }
    func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (high, low) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (high + 0.05) / (low + 0.05)
    }

    let canvas = try components(Palette.Light.canvasWarm, over: (1, 1, 1))
    let darkCanvas = try components(Palette.Dark.canvas, over: (0, 0, 0))
    // The brightest pixel of the landscape photograph under its veil at any
    // popover size. landscapeVeilKeepsDetailTextLegibleAtEverySize measures it.
    let landscapeWorstCase = (86.0 / 255, 97.0 / 255, 96.0 / 255)
    // The darkest pixel of the bundled holographic marble, measured from the
    // asset. See ACCESSIBILITY.md.
    let holographicWorstCase = (243.0 / 255, 185.0 / 255, 223.0 / 255)
    let cases: [(String, Color, (Double, Double, Double))] = [
        ("ring-stats primary", AppTheme.ringStats.primaryContent, canvas),
        ("ring-stats secondary", AppTheme.ringStats.secondaryContent(increasedContrast: false), canvas),
        ("ring-stats alert", AppTheme.ringStats.alert, canvas),
        ("landscape primary", AppTheme.landscape.primaryContent, landscapeWorstCase),
        ("landscape secondary", AppTheme.landscape.secondaryContent(increasedContrast: false), landscapeWorstCase),
        ("landscape alert", AppTheme.landscape.alert, landscapeWorstCase),
        ("holographic primary", AppTheme.holographic.primaryContent, holographicWorstCase),
        ("holographic secondary", AppTheme.holographic.secondaryContent(increasedContrast: false), holographicWorstCase),
        ("holographic alert", AppTheme.holographic.alert, holographicWorstCase),
        ("ring-stats secondary, Increase Contrast", AppTheme.ringStats.secondaryContent(increasedContrast: true), canvas),
        ("landscape secondary, Increase Contrast", AppTheme.landscape.secondaryContent(increasedContrast: true), landscapeWorstCase),
        // The charging state beside the battery level.
        ("landscape charging", Palette.Landscape.secondary, landscapeWorstCase),
        ("holographic charging", Palette.Holographic.secondary, holographicWorstCase),
        ("ring-stats charging", Palette.chargingInk, canvas),
        // The open tab in Appearance.
        ("selected tab", Palette.Light.onSignalBlue, try components(Palette.Light.signalBlue, over: canvas)),
        ("holographic secondary, Increase Contrast", AppTheme.holographic.secondaryContent(increasedContrast: true), holographicWorstCase),
        // Window captions and control glyphs, which replaced the system
        // secondary label color (3.88:1 on the canvas).
        ("window secondary ink", Palette.Light.ink.opacity(0.62), canvas),
        ("window secondary ink, Increase Contrast", Palette.Light.ink, canvas),
        // Dark Mode for the Ring Stats theme and the windows, both as the
        // fixed dark tokens and as the theme resolves them.
        ("dark primary", Palette.Dark.ink, darkCanvas),
        ("dark secondary", Palette.Dark.ink.opacity(0.62), darkCanvas),
        ("dark alert text", Palette.Dark.alertText, darkCanvas),
        ("dark signal blue as text", Palette.Dark.signalBlue, darkCanvas),
        ("dark text on signal blue button", Palette.Dark.onSignalBlue, try components(Palette.Dark.signalBlue, over: (0, 0, 0))),
        ("dark text on card", Palette.Dark.ink, try components(Palette.Dark.card, over: darkCanvas)),
        ("dark secondary on card", Palette.Dark.ink.opacity(0.62), try components(Palette.Dark.card, over: darkCanvas)),
    ]
    for (name, color, background) in cases {
        let ratio = contrast(try components(color, over: background), background)
        #expect(ratio >= 4.5, "\(name) is \(ratio):1")
    }
    for (name, color) in [
        ("ring-stats primary", AppTheme.ringStats.primaryContent),
        ("ring-stats secondary", AppTheme.ringStats.secondaryContent(increasedContrast: false)),
        ("ring-stats alert", AppTheme.ringStats.alert),
    ] {
        let ratio = contrast(try components(color, over: darkCanvas, appearance: .darkAqua), darkCanvas)
        #expect(ratio >= 4.5, "\(name) in Dark Mode is \(ratio):1")
    }
    // Arcs and icons need 3:1.
    for (name, color, background) in [
        ("dark arcs", Palette.Dark.signalBlue, darkCanvas),
        ("dark alert icon", Palette.Dark.alert, darkCanvas),
        ("light arcs", Palette.Light.signalBlue, canvas),
        ("light alert icon", Palette.Light.alert, canvas),
        // A stale tile fades its arc, icon, and value (large text, so 3:1).
        ("stale light arc", Palette.Light.signalBlue.opacity(MetricGauge.staleOpacity), canvas),
        ("stale dark arc", Palette.Dark.signalBlue.opacity(MetricGauge.staleOpacity), darkCanvas),
        ("stale landscape value", Color.white.opacity(MetricGauge.staleOpacity), landscapeWorstCase),
        ("stale holographic value", Palette.Holographic.ink.opacity(MetricGauge.staleOpacity), holographicWorstCase),
        // Dividers and window borders under Increase Contrast.
        ("light separator, Increase Contrast", Palette.Light.ink.opacity(0.62), canvas),
        ("dark separator, Increase Contrast", Palette.Dark.ink.opacity(0.62), darkCanvas),
    ] {
        let ratio = contrast(try components(color, over: background), background)
        #expect(ratio >= 3, "\(name) is \(ratio):1")
    }
}

/// Increase Contrast turns every faded text token solid.
@Test func increaseContrastMakesSecondaryTextSolid() {
    for theme in AppTheme.allCases {
        #expect(theme.secondaryContent(increasedContrast: true) == theme.primaryContent, "\(theme)")
        #expect(theme.secondaryContent(increasedContrast: false) != theme.primaryContent, "\(theme)")
    }
    #expect(Palette.secondaryInk(increasedContrast: true) == Palette.ink)
    let faded = Color.black.opacity(0.5)
    let variants = Palette.Variants(light: faded, dark: faded, increasedLight: .black, increasedDark: .white)
    #expect(variants.color(dark: false, increasedContrast: false) == faded)
    #expect(variants.color(dark: false, increasedContrast: true) == .black)
    #expect(variants.color(dark: true, increasedContrast: true) == .white)
}

/// Only keyboard focus shows the stat tile's ring; clicks and drags do not.
@Test @MainActor func focusFromThePointerShowsNoRing() {
    #expect(MenuPopoverView.focusCameFromPointer(.leftMouseDown))
    #expect(MenuPopoverView.focusCameFromPointer(.leftMouseDragged))
    #expect(MenuPopoverView.focusCameFromPointer(.leftMouseUp))
    #expect(!MenuPopoverView.focusCameFromPointer(.keyDown))
    #expect(!MenuPopoverView.focusCameFromPointer(nil))
}

/// A refresh someone asked for always ends with something VoiceOver says.
@Test func explicitRefreshAnnouncesEveryOutcome() {
    let now = Date(timeIntervalSince1970: 1_000)
    #expect(RefreshAnnouncement.text(for: .succeeded(at: now)) == "Stats updated")
    #expect(RefreshAnnouncement.text(for: .partial(at: now))
        == "Some stats could not be updated and show their last known values")
    #expect(RefreshAnnouncement.text(for: .failed(at: now)) == "Update failed")
    #expect(RefreshAnnouncement.text(for: .none) == nil)
}

@Test func arrowKeysMoveFocusAcrossVisibleStatsOnly() {
    let visible: [Metric] = [.readiness, .sleep, .heartRate]
    #expect(MetricStripNavigation.neighbor(of: .sleep, in: visible, direction: .right) == .heartRate)
    #expect(MetricStripNavigation.neighbor(of: .sleep, in: visible, direction: .left) == .readiness)
    #expect(MetricStripNavigation.neighbor(of: .readiness, in: visible, direction: .left) == nil)
    #expect(MetricStripNavigation.neighbor(of: .heartRate, in: visible, direction: .right) == nil)
}

@Test func optionArrowMovesAStatPastItsVisibleNeighbor() throws {
    // Activity is hidden, so moving Sleep right must pass Heart Rate, not Activity.
    let configuration = MetricConfiguration(
        order: [.readiness, .sleep, .activity, .heartRate, .stress, .resilience],
        hidden: [.activity, .resilience]
    )
    let moved = try #require(MetricStripNavigation.moving(.sleep, .right, in: configuration))
    #expect(moved.visibleMetrics == [.readiness, .heartRate, .sleep, .stress])
    #expect(MetricStripNavigation.moving(.readiness, .left, in: configuration) == nil)
    #expect(MetricStripNavigation.moving(.stress, .right, in: configuration) == nil)
}

/// Stress and Resilience follow the Oura app's icons: waves for Stress, wind
/// for Resilience.
@Test func metricSymbolsMatchOurasConvention() {
    #expect(Metric.stress.symbolName == "water.waves")
    #expect(Metric.resilience.symbolName == "wind")
    for metric in Metric.allCases {
        #expect(NSImage(systemSymbolName: metric.symbolName, accessibilityDescription: nil) != nil, "\(metric)")
    }
}

enum RingStatsTestPaths {
    /// Undocumented system metadata; the test that reads it skips if a macOS
    /// release moves it.
    static let symbolAvailability = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist"
}

/// Every metric symbol was introduced no later than macOS 14, the minimum
/// supported version. Checking `NSImage` alone would only prove the symbol
/// exists on the test Mac, so this reads the system's own SF Symbols
/// availability metadata.
@Test(.enabled(if: FileManager.default.fileExists(atPath: RingStatsTestPaths.symbolAvailability)))
func metricSymbolsExistOnTheMinimumMacOS() throws {
    let url = URL(fileURLWithPath: RingStatsTestPaths.symbolAvailability)
    let plist = try #require(NSDictionary(contentsOf: url))
    let symbols = try #require(plist["symbols"] as? [String: String])
    let releases = try #require(plist["year_to_release"] as? [String: [String: String]])
    for metric in Metric.allCases {
        let year = try #require(symbols[metric.symbolName], "\(metric.symbolName) has no availability entry")
        let macOS = try #require(releases[year]?["macOS"], "no macOS release for \(year)")
        let major = Int(macOS.split(separator: ".").first ?? "") ?? .max
        #expect(major <= 14 || macOS.hasPrefix("10."), "\(metric.symbolName) needs macOS \(macOS)")
    }
}
