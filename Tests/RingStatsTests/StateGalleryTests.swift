import AppKit
import CryptoKit
import Foundation
import SwiftUI
import Testing
@testable import RingStats
@testable import RingStatsCore
@testable import RingStatsOura

/// Renders the popover and connection window in every state that matters, at
/// every supported width and theme, and checks their geometry.
///
/// Each render is written to `.build/state-gallery` (or `RING_STATS_GALLERY_DIR`)
/// together with an `index.html` contact sheet, so a reviewer can see every
/// state at once. Assertions are semantic rather than pixel-based: pixel
/// comparisons break across macOS releases, while these properties should not.
@Suite(.serialized) @MainActor
struct StateGalleryTests {
    static let widths: [CGFloat] = [
        PopoverLayout.minimumWidth,
        PopoverLayout.defaultWidth,
        PopoverLayout.maximumWidth,
    ]

    @Test func popoverStatesRenderWithinBoundsAtEverySupportedWidth() async throws {
        let gallery = try GalleryWriter()
        for state in GalleryState.allCases {
            for theme in AppTheme.allCases {
                for width in Self.widths {
                    // The Ring Stats theme follows the system appearance, so
                    // it is rendered in both; the other themes fix theirs.
                    let appearances: [(String, NSAppearance.Name)] = theme == .ringStats
                        ? [("", .aqua), ("-dark", .darkAqua)] : [("", .aqua)]
                    for (suffix, appearance) in appearances {
                        let fixture = try await GalleryFixture(state: state, theme: theme)
                        let render = try fixture.renderPopover(width: width, appearance: appearance)
                        try gallery.add(render, name: "popover-\(state.rawValue)-\(theme.rawValue)\(suffix)-\(Int(width))")

                        #expect(render.size.width == width, "\(state) \(theme)\(suffix) \(width)")
                        #expect(render.size.height >= 120, "\(state) \(theme)\(suffix) \(width) is collapsed")
                        #expect(render.size.height <= 800, "\(state) \(theme)\(suffix) \(width) exceeds the panel limit")
                        #expect(render.hasVisibleContent, "\(state) \(theme)\(suffix) \(width) rendered blank")
                    }
                }
            }
        }
        try gallery.writeIndex()
    }

    @Test func everyTextSizeRendersWithinBounds() async throws {
        let gallery = try GalleryWriter(subdirectory: "text-size")
        for textSize in TextSizePreference.allCases {
            for state in [
                GalleryState.connected, .disconnected, .example, .partialFailure, .noData,
                .permissionRequired, .charging, .resilienceAndLowBattery,
            ] {
                for theme in AppTheme.allCases {
                    for width in [PopoverLayout.minimumWidth, PopoverLayout.maximumWidth] {
                        let render = try await GalleryFixture(state: state, theme: theme, textSize: textSize)
                            .renderPopover(width: width)
                        try gallery.add(render, name: "\(textSize.rawValue)-\(state.rawValue)-\(theme.rawValue)-\(Int(width))")
                        #expect(render.size.width == width)
                        #expect(render.size.height <= 800, "\(textSize) \(state) exceeds the panel limit")
                    }
                }
            }
        }
        try gallery.writeIndex()
    }

    @Test func largerTextMakesThePopoverTaller() async throws {
        var heights: [CGFloat] = []
        for textSize in TextSizePreference.allCases {
            let render = try await GalleryFixture(state: .connected, theme: .ringStats, textSize: textSize)
                .renderPopover(width: PopoverLayout.defaultWidth)
            heights.append(render.size.height)
        }
        #expect(heights == heights.sorted() && Set(heights).count == heights.count, "\(heights)")
    }

    /// Renders every window at every text size for review and for the user
    /// guide's screenshots. Fixed-height roots pin their own height, so
    /// overflow is checked by eye in the gallery rather than by measurement.
    @Test func windowsRenderAtEveryTextSize() async throws {
        let gallery = try GalleryWriter(subdirectory: "windows")
        GalleryFixture.loadLandscapePhoto()
        // Once set up, Connection shows its status page instead of the steps.
        func management(connected: Bool) async -> AppViewModel {
            let model = AppViewModel(
                auth: AuthStub(configured: true, connected: connected),
                api: SnapshotStub(results: []),
                descriptor: OuraProvider.descriptor,
                checkConnectionOnInit: false
            )
            await model.updateConnectionState()
            return model
        }
        let connected = await management(connected: true)
        let unauthorized = await management(connected: false)
        let model = AppViewModel(
            auth: AuthStub(configured: false, connected: false),
            api: SnapshotStub(results: []),
            descriptor: OuraProvider.descriptor,
            checkConnectionOnInit: false
        )
        await model.updateConnectionState()
        for textSize in TextSizePreference.allCases {
            let scale = textSize.scale
            let windows: [(String, AnyView, CGFloat?)] = [
                ("appearance", AnyView(AppearanceSettingsView()), nil),
                ("appearance-notifications", AnyView(AppearanceSettingsView(initialTab: .notifications)), nil),
                ("appearance-stats", AnyView(AppearanceSettingsView(initialTab: .stats)), nil),
                ("appearance-stats-selected", AnyView(AppearanceSettingsView(initialTab: .stats, initialSelection: .sleep)), nil),
                ("about", AnyView(AboutCreditsView()), nil),
                ("diagnostics", AnyView(DiagnosticsView().environmentObject(model)), DiagnosticsView.baseSize.height),
                ("connection-management", AnyView(ConnectionSettingsView().environmentObject(connected)), ConnectionSettingsView.windowHeight),
                ("connection-unauthorized", AnyView(ConnectionSettingsView().environmentObject(unauthorized)), ConnectionSettingsView.windowHeight),
            ] + ConnectionStep.allCases.map { step in
                ("connection-\(step.rawValue)",
                 AnyView(ConnectionSettingsView(initialStep: step, onShowExample: {}).environmentObject(model)),
                 ConnectionSettingsView.windowHeight)
            }
            for (name, view, fixedHeight) in windows {
                let scaled = view.environment(\.textScale, scale)
                let hosting = NSHostingView(rootView: scaled)
                let fitted = hosting.fittingSize
                let render = try GalleryRender(view: scaled, width: fitted.width)
                try gallery.add(render, name: "\(textSize.rawValue)-\(name)")
                #expect(render.hasVisibleContent, "\(name) rendered blank")
                if let fixedHeight {
                    // A fixed-size window scaled for Extra Large must hold its
                    // content; a taller fit means something overflowed.
                    #expect(fitted.height <= (fixedHeight * scale).rounded() + 1, "\(name) overflows: \(fitted.height)")
                }
                // Windows follow the system appearance.
                let dark = try GalleryRender(view: scaled, width: fitted.width, appearance: .darkAqua)
                try gallery.add(dark, name: "\(textSize.rawValue)-dark-\(name)")
                #expect(dark.hasVisibleContent, "\(name) rendered blank in Dark Mode")
                #expect(dark.size == render.size, "\(name) changes size in Dark Mode")
            }
        }
        try gallery.writeIndex()
    }

    /// Renders the frames behind the README's Holographic GIF: the pointer
    /// sweeps across the foil and leaves. Opt-in, since it writes 80 frames
    /// and takes a few seconds; `scripts/assets/holographic_gif.sh` runs it.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RING_STATS_RENDER_HOVER"] == "1"))
    func holographicHoverFramesRenderForTheReadmeGif() async throws {
        let fixture = try await GalleryFixture(state: .connected, theme: .holographic)
        let width: CGFloat = 680
        var path: [CGPoint?] = Array(repeating: nil, count: 10)
        let sweep = 56
        for i in 0...sweep {
            let t = Double(i) / Double(sweep)
            let x = 48 + (width - 96) * CGFloat((1 - cos(t * .pi)) / 2)
            let y = 70 + 150 * CGFloat((1 - cos(t * .pi * 2)) / 2)
            path.append(CGPoint(x: x, y: y))
        }
        path.append(contentsOf: Array(repeating: nil, count: 14))
        let frames = try fixture.renderHoverFrames(width: width, pointer: path)
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/state-gallery/hover", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, png) in frames.enumerated() {
            try png.write(to: directory.appendingPathComponent(String(format: "frame-%03d.png", index)))
        }
        #expect(frames.count == path.count)
    }

    @Test func themesKeepTheSameLayoutForEveryState() async throws {
        // Semantic parity: Landscape may change color and imagery, but not
        // which lines exist. Equal heights mean neither theme drops a row.
        for state in GalleryState.allCases {
            let ringStats = try await GalleryFixture(state: state, theme: .ringStats)
                .renderPopover(width: PopoverLayout.defaultWidth)
            let landscape = try await GalleryFixture(state: state, theme: .landscape)
                .renderPopover(width: PopoverLayout.defaultWidth)
            #expect(ringStats.size.height == landscape.size.height, "\(state)")
            // Dark Mode changes colors only.
            let dark = try await GalleryFixture(state: state, theme: .ringStats)
                .renderPopover(width: PopoverLayout.defaultWidth, appearance: .darkAqua)
            #expect(dark.size.height == ringStats.size.height, "\(state) dark")
        }
    }

    @Test func popoverHeightDoesNotDependOnWidth() async throws {
        // The panel resizes horizontally only; its height must not change
        // when the user drags it wider or narrower.
        // At every text size, so wrapped text at a narrow width is caught.
        // The failed state is excluded: its error sentence may wrap by design
        // to stay readable, and the panel refits its height after a resize.
        for textSize in TextSizePreference.allCases {
            for state in GalleryState.allCases where state != .failed {
                var heights: [CGFloat] = []
                for width in Self.widths {
                    let fixture = try await GalleryFixture(state: state, theme: .landscape, textSize: textSize)
                    heights.append(try fixture.renderPopover(width: width).size.height)
                }
                #expect(Set(heights).count == 1, "\(textSize) \(state): \(heights)")
            }
        }
    }

    @Test func metricTilesShareOneBaselineWhateverTheValueSize() throws {
        // Resilience uses a smaller value font. The tile anatomy aligns every
        // value to the same reference baseline, so tiles stay the same height.
        let regular = MetricReading(value: "72", detail: "Good", score: 72)
        let compact = MetricReading(value: "Solid", detail: "Long-term", score: nil)
        for theme in AppTheme.allCases {
            let heartRate = fittingSize(MetricGauge(metric: .heartRate, reading: regular, pending: false, theme: theme))
            let resilience = fittingSize(MetricGauge(metric: .resilience, reading: compact, pending: false, theme: theme))
            #expect(heartRate == resilience, "\(theme)")
            #expect(heartRate.width == MetricTileAnatomy.width)
        }
    }

    @Test func connectionStepsRenderWithoutClipping() async throws {
        let gallery = try GalleryWriter(subdirectory: "connection")
        for step in ConnectionStep.allCases {
            let model = AppViewModel(
                auth: AuthStub(configured: false, connected: false),
                api: SnapshotStub(results: []),
                descriptor: OuraProvider.descriptor,
                checkConnectionOnInit: false
            )
            await model.updateConnectionState()
            let view = ConnectionSettingsView(initialStep: step, onShowExample: {}).environmentObject(model)
            let render = try GalleryRender(view: view, width: ConnectionSettingsView.windowWidth)
            try gallery.add(render, name: "connection-\(step.rawValue)")
            #expect(render.size.height <= ConnectionSettingsView.windowHeight, "\(step) is taller than its window")
        }
        try gallery.writeIndex()
    }

    /// The battery alerts leave Appearance for a provider without a battery.
    @Test func notificationsWithoutABatteryOfferFewerSwitches() throws {
        let gallery = try GalleryWriter(subdirectory: "no-battery")
        func render(_ capabilities: ProviderCapabilities) throws -> GalleryRender {
            try GalleryRender(
                view: AppearanceSettingsView(initialTab: .notifications, capabilities: capabilities),
                width: AppearanceSettingsView.windowWidth
            )
        }
        let without = try render(GalleryFixture.withoutBattery.capabilities)
        try gallery.add(without, name: "appearance-notifications")
        try gallery.writeIndex()
        #expect(without.hasVisibleContent)
        let with = try render(OuraProvider.descriptor.capabilities)
        #expect(without.size.height < with.size.height)
    }

    /// The window pins its height, so a step that outgrew it would be cut off
    /// without failing the render checks. Measure each step unpinned.
    @Test func connectionStepsFitTheWindowAtEveryTextSize() async throws {
        let model = AppViewModel(
            auth: AuthStub(configured: false, connected: false),
            api: SnapshotStub(results: []),
            descriptor: OuraProvider.descriptor,
            checkConnectionOnInit: false
        )
        await model.updateConnectionState()
        for textSize in TextSizePreference.allCases {
            let limit = (ConnectionSettingsView.windowHeight * textSize.scale).rounded()
            for step in ConnectionStep.allCases {
                var view = ConnectionSettingsView(initialStep: step, onShowExample: {})
                view.pinsHeight = false
                let height = fittingSize(
                    view.environmentObject(model).environment(\.textScale, textSize.scale)
                ).height
                #expect(height <= limit, "\(step) at \(textSize) needs \(height) of \(limit)")
            }
        }
    }

    private func fittingSize<V: View>(_ view: V) -> CGSize {
        let hosting = NSHostingView(rootView: view)
        return hosting.fittingSize
    }
}

enum GalleryState: String, CaseIterable {
    case disconnected
    /// Not connected, with the example values shown.
    case example
    case connected
    case refreshing
    case partialFailure = "partial-failure"
    case failed
    case noData = "no-data"
    case permissionRequired = "permission-required"
    case resilienceAndLowBattery = "resilience-low-battery"
    case charging
    case charged
    /// Connected to a provider that does not report the ring battery.
    case noBattery = "no-battery"
    /// Connected, with the keyboard focus ring on the first stat.
    case keyboardFocus = "keyboard-focus"
    /// Connected, with the keyboard focus ring on the ☰ button.
    case menuFocus = "menu-focus"
}

/// A view model driven into one gallery state through its public API.
@MainActor
struct GalleryFixture {
    let model: AppViewModel
    let defaults: UserDefaults
    let theme: AppTheme
    let state: GalleryState
    /// Ends any operation the fixture holds open.
    private(set) var release: @Sendable () -> Void = {}

    init(state: GalleryState, theme: AppTheme, textSize: TextSizePreference = .standard) async throws {
        Self.loadLandscapePhoto()
        self.theme = theme
        self.state = state
        let suite = "ring-stats-gallery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(theme.rawValue, forKey: AppTheme.storageKey)
        defaults.set(textSize.rawValue, forKey: TextSizePreference.storageKey)
        var configuration = MetricConfiguration.default
        if state == .resilienceAndLowBattery {
            configuration.hidden = []
        }
        defaults.set(configuration.encoded, forKey: MetricConfiguration.storageKey)
        self.defaults = defaults

        let now = Date()
        let metrics = Set(configuration.visibleMetrics)
        let full = Self.snapshot(metrics: metrics, at: now, lowBattery: false)
        let earlier = Self.snapshot(metrics: metrics, at: now.addingTimeInterval(-3_600), lowBattery: false)
        switch state {
        case .disconnected, .example:
            model = AppViewModel(
                auth: AuthStub(configured: false, connected: false),
                api: SnapshotStub(results: []),
                descriptor: OuraProvider.descriptor,
                now: { now },
                checkConnectionOnInit: false
            )
            await model.updateConnectionState()
            if state == .example { model.showExample() }
        case .connected, .keyboardFocus, .menuFocus:
            model = try await Self.connected(results: [.success(full)], metrics: metrics, now: now)
        case .noBattery:
            var unpowered = full
            unpowered.battery = nil
            model = try await Self.connected(
                results: [.success(unpowered)],
                metrics: metrics,
                now: now,
                descriptor: Self.withoutBattery
            )
        case .refreshing:
            // The second refresh is held open, leaving the model visibly
            // refreshing over the data from the first.
            let api = SnapshotStub(results: [.success(full), .success(full)], heldCall: 2)
            model = try await Self.connected(api: api, results: [.success(full)], metrics: metrics, now: now)
            let model = model
            Task { await model.refreshNow(metrics: metrics) }
            await api.started.wait()
            release = { api.release.open() }
        case .partialFailure:
            var partial = full
            partial.readings[.sleep] = MetricReading.placeholder(for: .timedOut)
            partial.failedMetrics = [.sleep: .timedOut]
            partial.battery = nil
            partial.batteryFailure = .timedOut
            model = try await Self.connected(results: [.success(earlier), .success(partial)], metrics: metrics, now: now)
        case .failed:
            model = try await Self.connected(
                results: [.success(earlier), .failure(.timedOut)],
                metrics: metrics,
                now: now
            )
        case .noData:
            var empty = full
            for metric in metrics {
                empty.readings[metric] = MetricReading.placeholder(for: nil)
            }
            model = try await Self.connected(results: [.success(empty)], metrics: metrics, now: now)
        case .permissionRequired:
            var denied = full
            denied.readings[.stress] = MetricReading.placeholder(for: .insufficientScope)
            denied.failedMetrics = [.stress: .insufficientScope]
            model = try await Self.connected(results: [.success(denied)], metrics: metrics, now: now)
        case .resilienceAndLowBattery:
            let low = Self.snapshot(metrics: metrics, at: now, lowBattery: true)
            model = try await Self.connected(results: [.success(low)], metrics: metrics, now: now)
        case .charging, .charged:
            var docked = full
            docked.battery = BatteryReading(level: state == .charged ? 100 : 64, isCharging: true)
            model = try await Self.connected(results: [.success(docked)], metrics: metrics, now: now)
        }
    }

    static let withoutBattery = ProviderDescriptor(
        id: ProviderID(rawValue: "no-battery"),
        displayName: "Test Ring",
        capabilities: ProviderCapabilities(
            supportedMetrics: Set(Metric.allCases),
            reportsBattery: false,
            hasSandbox: false
        ),
        metricScopes: [:],
        baseScopes: []
    )

    static func loadLandscapePhoto() {
        guard MenuPopoverBackground.landscapeImageOverride == nil else { return }
        let photo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/RingStats/Resources/Assets.xcassets/LandscapeBackground.imageset/LandscapeBackground.png")
        MenuPopoverBackground.landscapeImageOverride = NSImage(contentsOf: photo)
        HolographicBackground.imageOverride = NSImage(
            contentsOf: photo.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("HolographicMarble.imageset/HolographicMarble.jpg")
        )
    }

    private static func connected(
        api: SnapshotStub? = nil,
        results: [Result<HealthSnapshot, RingStatsError>],
        metrics: Set<Metric>,
        now: Date,
        descriptor: ProviderDescriptor = OuraProvider.descriptor
    ) async throws -> AppViewModel {
        let api = api ?? SnapshotStub(results: results)
        let model = AppViewModel(
            auth: AuthStub(configured: true, connected: true),
            api: api,
            descriptor: descriptor,
            now: { now },
            checkConnectionOnInit: false
        )
        await model.updateConnectionState()
        let calls = max(1, results.count)
        for _ in 0..<calls {
            await model.refreshNow(metrics: metrics)
        }
        return model
    }

    static func snapshot(metrics: Set<Metric>, at date: Date, lowBattery: Bool) -> HealthSnapshot {
        let today = QueryDates.dayString(for: date)
        var readings: [Metric: MetricReading] = [:]
        let scores: [Metric: Int] = [.readiness: 84, .sleep: 78, .activity: 91]
        for metric in metrics {
            switch metric {
            case .readiness, .sleep, .activity:
                let score = scores[metric]!
                readings[metric] = MetricReading(
                    value: String(score),
                    detail: ScoreBand.label(for: score),
                    score: score,
                    sourceDay: today
                )
            case .heartRate:
                readings[metric] = MetricReading(
                    value: "58",
                    detail: "bpm",
                    score: nil,
                    observedAt: date.addingTimeInterval(-420)
                )
            case .stress:
                readings[metric] = MetricReading(value: "42m", detail: "Normal", score: nil, sourceDay: today)
            case .resilience:
                readings[metric] = MetricReading(value: "Solid", detail: "Long-term", score: nil, sourceDay: today)
            }
        }
        return HealthSnapshot(
            readings: readings,
            battery: BatteryReading(level: lowBattery ? 12 : 76, isCharging: false),
            fetchedAt: date,
            coveredMetrics: metrics
        )
    }

    /// Frames of the Holographic popover with the pointer at each point, from
    /// one live hosting view so the foil's distorter keeps its state between
    /// frames, as it does in the app.
    func renderHoverFrames(width: CGFloat, pointer path: [CGPoint?]) throws -> [Data] {
        func shell(_ hover: CGPoint?) -> AnyView {
            AnyView(
                MenuPopoverShell(geometry: PopoverGeometryModel(), previewHover: hover) {
                    MenuPopoverView(showConnection: {})
                        .environmentObject(model)
                }
                .defaultAppStorage(defaults)
                .frame(width: width)
            )
        }
        let hosting = NSHostingView(rootView: shell(nil))
        hosting.appearance = NSAppearance(named: .aqua)
        let size = CGSize(width: width, height: hosting.fittingSize.height)
        hosting.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.contentView = hosting
        defer { window.close() }
        func settle(_ seconds: TimeInterval) {
            let until = Date().addingTimeInterval(seconds)
            while Date() < until { _ = RunLoop.main.run(mode: .default, before: until) }
            hosting.layoutSubtreeIfNeeded()
        }
        // Start after "Updated just now" has faded, or it would vanish partway
        // through the loop and pop back at its start.
        settle(PopoverTimestampText.confirmationDuration + 1)
        var frames: [Data] = []
        for point in path {
            hosting.rootView = shell(point)
            settle(0.05)
            guard let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ) else { throw GalleryError.renderFailed }
            bitmap.size = size
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw GalleryError.renderFailed }
            frames.append(png)
        }
        return frames
    }

    func renderPopover(width: CGFloat, appearance: NSAppearance.Name = .aqua) throws -> GalleryRender {
        let view = MenuPopoverShell(geometry: PopoverGeometryModel()) {
            MenuPopoverView(
                showConnection: {},
                previewFocusRing: state == .keyboardFocus ? .readiness : nil,
                previewMenuFocusRing: state == .menuFocus
            )
            .environmentObject(model)
        }
        .defaultAppStorage(defaults)
        defer { release() }
        return try GalleryRender(view: view, width: width, appearance: appearance)
    }
}

/// A view laid out in an offscreen window and captured at 2x.
@MainActor
struct GalleryRender {
    let size: CGSize
    let png: Data
    let hasVisibleContent: Bool

    init<V: View>(view: V, width: CGFloat, appearance: NSAppearance.Name = .aqua) throws {
        let hosting = NSHostingView(rootView: view.frame(width: width))
        hosting.appearance = NSAppearance(named: appearance)
        let fitted = hosting.fittingSize
        let size = CGSize(width: width, height: min(fitted.height, 1_200))
        hosting.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        // Let SwiftUI settle onAppear-driven state before capturing: a few
        // run-loop passes, not a timed sleep.
        for _ in 0..<3 { _ = RunLoop.main.run(mode: .default, before: Date()) }
        hosting.layoutSubtreeIfNeeded()
        // A selected list row is drawn as it is while its list has focus,
        // which an offscreen window never does.
        Self.emphasizeSelectedRows(in: hosting)
        for _ in 0..<2 { _ = RunLoop.main.run(mode: .default, before: Date()) }

        let scale: CGFloat = 2
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { throw GalleryError.renderFailed }
        bitmap.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        window.close()

        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw GalleryError.renderFailed
        }
        self.size = size
        self.png = png
        self.hasVisibleContent = Self.countOpaquePixels(bitmap) > Int(size.width * size.height * 0.2)
    }

    private static func emphasizeSelectedRows(in view: NSView) {
        if let row = view as? NSTableRowView, row.isSelected { row.isEmphasized = true }
        view.subviews.forEach(emphasizeSelectedRows)
    }

    private static func countOpaquePixels(_ bitmap: NSBitmapImageRep) -> Int {
        var count = 0
        for y in Swift.stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
            for x in Swift.stride(from: 0, to: bitmap.pixelsWide, by: 4) {
                if (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 { count += 16 }
            }
        }
        return count / 4
    }
}

enum GalleryError: Error {
    case renderFailed
}

/// Render hashes, keyed by name.
private final class HashList: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: String] = [:]
    func set(_ name: String, _ hash: String) { lock.withLock { entries[name] = hash } }
    var values: [String: String] { lock.withLock { entries } }
}

/// Writes renders and an HTML contact sheet for human review.
struct GalleryWriter {
    let directory: URL
    private let names = NameList()
    private let hashes = HashList()

    init(subdirectory: String = "popover") throws {
        let root = ProcessInfo.processInfo.environment["RING_STATS_GALLERY_DIR"].map(URL.init(fileURLWithPath:))
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(".build/state-gallery")
        directory = root.appendingPathComponent(subdirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func add(_ render: GalleryRender, name: String) throws {
        try render.png.write(to: directory.appendingPathComponent("\(name).png"))
        names.append(name)
        hashes.set(name, SHA256.hash(data: render.png).map { String(format: "%02x", $0) }.joined())
    }

    /// Writes every render's SHA-256 to hashes.json, so two runs on the same
    /// machine can be diffed, and compares against a baseline file when
    /// RING_STATS_GALLERY_BASELINE names one. Font rendering differs between
    /// machines, so the comparison is opt-in.
    func writeHashes() throws {
        let recorded = hashes.values
        let data = try JSONSerialization.data(withJSONObject: recorded, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: directory.appendingPathComponent("hashes.json"))
        guard let baselinePath = ProcessInfo.processInfo.environment["RING_STATS_GALLERY_BASELINE"] else { return }
        let baseline = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: baselinePath))) as? [String: String] ?? [:]
        let changed = recorded.filter { baseline[$0.key] != nil && baseline[$0.key] != $0.value }.keys.sorted()
        #expect(changed.isEmpty, "renders differ from the baseline: \(changed)")
    }

    func writeIndex() throws {
        try writeHashes()
        let items = names.values.map { name in
            "<figure><img src=\"\(name).png\"><figcaption>\(name)</figcaption></figure>"
        }.joined(separator: "\n")
        let html = """
        <!doctype html><meta charset="utf-8"><title>Ring Stats state gallery</title>
        <style>body{font:13px -apple-system;background:#888;margin:24px}figure{display:inline-block;margin:12px;vertical-align:top}
        img{display:block;max-width:420px;height:auto}figcaption{color:#fff;margin-top:4px}</style>
        \(items)
        """
        try Data(html.utf8).write(to: directory.appendingPathComponent("index.html"))
    }
}

private final class NameList: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    var values: [String] { lock.withLock { stored } }
    func append(_ name: String) { lock.withLock { stored.append(name) } }
}
