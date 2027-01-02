import AppKit
import SwiftUI
import RingStatsCore

struct MenuPopoverView: View {
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.textScale) private var textScale
    let showConnection: () -> Void
    /// Runs a refresh now; the status line calls it.
    var requestRefresh: () -> Void = {}
    /// Shows or hides the example values offered before connecting.
    var setExample: (Bool) -> Void = { _ in }
    /// Draws the keyboard focus ring on this tile without real focus, for the
    /// state gallery.
    var previewFocusRing: Metric?
    /// Draws the ☰ button's keyboard focus ring, for the state gallery.
    var previewMenuFocusRing = false
    /// Opens the options menu below the given ☰ frame, in the popover's
    /// SwiftUI global coordinates.
    var showMenu: (CGRect) -> Void = { _ in }
    @AppStorage(AppTheme.storageKey) private var selectedThemeRaw = AppTheme.ringStats.rawValue
    @AppStorage(MetricConfiguration.storageKey) private var metricConfigurationRaw = MetricConfiguration.default.encoded
    @State private var reorderSession: MetricReorderSession?
    @State private var dragTranslationX: CGFloat = 0
    @State private var metricStripSize: CGSize = .zero
    @State private var stripViewportWidth: CGFloat = 0
    @State private var stripContentMinX: CGFloat = 0
    @State private var settlingSourceOffsetX: CGFloat?
    @State private var settlementID: UUID?
    @FocusState private var focusedMetric: Metric?
    /// Whether the focused tile shows its ring. Only keyboard focus does; a
    /// click or drag also focuses a tile, and a ring then is just noise.
    @State private var focusRingVisible = false
    @FocusState private var menuButtonFocused: Bool
    @State private var menuFocusRingVisible = false
    @State private var menuButtonFrame = CGRect.zero
    @GestureState private var menuButtonPressed = false
    /// Bumped to scroll a tile into view when focus itself does not change,
    /// such as after a keyboard move of the focused tile.
    @State private var scrollRequest = (metric: Metric?.none, id: 0)

    /// What the tiles and battery row draw: the user's data, or the example.
    private var snapshot: HealthSnapshot {
        model.isShowingExample ? ExampleSnapshot.make() : model.snapshot
    }

    private var theme: AppTheme {
        AppTheme.resolve(selectedThemeRaw)
    }

    private var stripLayout: MetricStripLayout {
        MetricStripLayout(
            scale: textScale,
            count: displayedMetrics.count,
            fitting: stripViewportWidth - 2 * (MetricFocusRing.outset + 1)
        )
    }

    private var metricConfiguration: MetricConfiguration {
        MetricConfiguration.decode(metricConfigurationRaw)
    }

    private var displayedMetrics: [Metric] {
        reorderSession?.original.visibleMetrics ?? metricConfiguration.visibleMetrics
    }

    private var reorderAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.16)
    }

    private var missingPermissionMetrics: [Metric] {
        metricConfiguration.visibleMetrics.filter {
            model.snapshot.readings[$0]?.availability == .permissionRequired
        }
    }

    private var batteryNeedsAccess: Bool { model.snapshot.batteryNeedsPermission }

    private var hasMissingPermissions: Bool {
        !missingPermissionMetrics.isEmpty || batteryNeedsAccess
    }

    /// Every visible stat is waiting on the provider to publish today's
    /// value: the fetch worked, the ring has not synced yet.
    private var nothingPublishedYet: Bool {
        let visible = metricConfiguration.visibleMetrics
        return !visible.isEmpty && visible.allSatisfy {
            model.snapshot.readings[$0]?.availability == .noData
        }
    }

    /// Every visible stat was denied. Oura answers a lapsed membership the
    /// same way as a missing permission, and reauthorizing cannot fix that.
    private var everythingDenied: Bool {
        let visible = metricConfiguration.visibleMetrics
        return !visible.isEmpty && missingPermissionMetrics.count == visible.count
    }

    private var permissionActionTitle: String {
        switch (missingPermissionMetrics.count, batteryNeedsAccess) {
        case (0, true): "Enable Battery Access"
        case (1, false): "Enable \(missingPermissionMetrics[0].title) Access"
        default: "Enable Missing Permissions"
        }
    }

    /// Whether the event that moved focus came from a pointer rather than
    /// the keyboard.
    static func focusCameFromPointer(_ eventType: NSEvent.EventType?) -> Bool {
        switch eventType {
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged,
             .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            true
        default:
            false
        }
    }

    static func metricIsPending(reading: MetricReading?, loading: Bool) -> Bool {
        reading == nil && loading
    }

    /// Handles arrow keys on a focused tile: arrows move focus, Option-arrows
    /// move the stat itself.
    private func handleArrow(_ press: KeyPress, on metric: Metric) -> KeyPress.Result {
        focusRingVisible = true
        let direction: StripDirection = press.key == .leftArrow ? .left : .right
        if press.modifiers.contains(.option) {
            moveMetric(metric, direction)
        } else if let next = MetricStripNavigation.neighbor(
            of: metric,
            in: metricConfiguration.visibleMetrics,
            direction: direction
        ) {
            focusedMetric = next
        }
        return .handled
    }

    private func moveMetric(_ metric: Metric, _ direction: StripDirection) {
        // A pointer drag owns the order until it settles.
        guard reorderSession == nil, settlementID == nil else { return }
        guard let updated = MetricStripNavigation.moving(metric, direction, in: metricConfiguration) else {
            AccessibilityNotification.Announcement(
                "\(metric.title) is already \(direction == .left ? "first" : "last")"
            ).post()
            return
        }
        withAnimation(reorderAnimation) {
            metricConfigurationRaw = updated.encoded
        }
        focusedMetric = metric
        scrollRequest = (metric, scrollRequest.id + 1)
        if let index = updated.visibleMetrics.firstIndex(of: metric) {
            AccessibilityNotification.Announcement(
                "\(metric.title) moved to position \(index + 1) of \(updated.visibleMetrics.count)"
            ).post()
        }
    }

    private func commitReordering(_ completed: MetricReorderSession) {
        let updated = completed.provisional
        guard updated != completed.original else { return }
        metricConfigurationRaw = updated.encoded
        if let index = updated.visibleMetrics.firstIndex(of: completed.source) {
            AccessibilityNotification.Announcement(
                "\(completed.source.title) moved to position \(index + 1) of \(updated.visibleMetrics.count)"
            ).post()
        }
    }

    private func updateReordering(
        metric: Metric,
        translationX: CGFloat,
        location: CGPoint
    ) {
        guard settlementID == nil else { return }
        if reorderSession == nil {
            // A pointer drag is not keyboard navigation; drop any focus ring.
            focusedMetric = nil
            focusRingVisible = false
            reorderSession = MetricReorderSession(
                source: metric,
                configuration: metricConfiguration,
                layout: stripLayout
            )
        }
        guard var updated = reorderSession, updated.source == metric else { return }
        dragTranslationX = translationX
        guard MetricStripLayout.contains(location, in: metricStripSize) else {
            if updated.resetPreview() {
                withAnimation(reorderAnimation) {
                    reorderSession = updated
                }
            }
            return
        }
        if updated.update(translationX: translationX) {
            withAnimation(reorderAnimation) {
                reorderSession = updated
            }
        }
    }

    private func finishReordering(
        metric: Metric,
        translationX: CGFloat,
        location: CGPoint
    ) {
        guard var completed = reorderSession,
              completed.source == metric,
              settlementID == nil else { return }
        dragTranslationX = translationX
        let isValidRelease = MetricStripLayout.contains(location, in: metricStripSize)
        if isValidRelease, completed.update(translationX: translationX) {
            withAnimation(reorderAnimation) {
                reorderSession = completed
            }
        } else if !isValidRelease, completed.resetPreview() {
            withAnimation(reorderAnimation) {
                reorderSession = completed
            }
        }

        let resolution = completed.resolution(isValidRelease: isValidRelease)
        if resolution.committedConfiguration != nil {
            commitReordering(completed)
        }
        if reduceMotion {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                reorderSession = nil
                dragTranslationX = 0
                settlingSourceOffsetX = nil
            }
            return
        }

        let identifier = UUID()
        settlementID = identifier
        withAnimation(
            .easeOut(duration: MetricReorderMotion.settleDuration),
            completionCriteria: .logicallyComplete
        ) {
            settlingSourceOffsetX = resolution.targetOffsetX
        } completion: {
            guard settlementID == identifier else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                reorderSession = nil
                dragTranslationX = 0
                settlingSourceOffsetX = nil
                settlementID = nil
            }
        }
    }

    private var overflowEdges: MetricStripOverflow {
        MetricStripLayout.overflow(
            contentWidth: metricStripSize.width,
            viewportWidth: stripViewportWidth,
            contentMinX: stripContentMinX
        )
    }

    /// Fades an edge only where stats continue past it, so overflow is visible
    /// without a scroll bar.
    private var overflowMask: some View {
        HStack(spacing: 0) {
            LinearGradient(
                colors: [.black.opacity(overflowEdges.leading ? 0 : 1), .black],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: MetricStripLayout.edgeFadeWidth)
            Rectangle().fill(.black)
            LinearGradient(
                colors: [.black, .black.opacity(overflowEdges.trailing ? 0 : 1)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: MetricStripLayout.edgeFadeWidth)
        }
    }

    private func metricOffsetX(for metric: Metric) -> CGFloat {
        guard let reorderSession else { return 0 }
        let translation = metric == reorderSession.source
            ? settlingSourceOffsetX ?? dragTranslationX
            : dragTranslationX
        return reorderSession.offsetX(for: metric, sourceTranslationX: translation)
    }

    /// The ☰ button. It opens the same native menu as right-clicking the
    /// menu-bar icon, so both menus stay identical. Unlike a SwiftUI `Menu`,
    /// it is reachable with Tab whatever the system Keyboard navigation
    /// setting, and opens with Space, Return, or Down Arrow.
    private var optionsMenu: some View {
        let side = (28 * textScale).rounded()
        return Image(systemName: "line.3.horizontal")
            .scaledFont(size: 16, weight: .medium)
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .foregroundStyle(theme.action)
            .overlay {
                if previewMenuFocusRing || (menuFocusRingVisible && menuButtonFocused) {
                    FocusRing(theme: theme, cornerRadius: (8 * textScale).rounded(), outset: 2)
                }
            }
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .global)
            } action: { frame in
                menuButtonFrame = frame
            }
            // Menus open on mouse down on the Mac.
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($menuButtonPressed) { _, pressed, _ in
                        guard !pressed else { return }
                        pressed = true
                        openOptionsMenu()
                    }
            )
            .focusable()
            .focusEffectDisabled()
            .focused($menuButtonFocused)
            .onChange(of: menuButtonFocused) { _, focused in
                menuFocusRingVisible = focused && !Self.focusCameFromPointer(NSApp.currentEvent?.type)
            }
            .onKeyPress(keys: [.space, .return, .downArrow]) { _ in
                menuFocusRingVisible = true
                openOptionsMenu()
                return .handled
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Ring Stats menu")
            .accessibilityHint("Contains appearance, connection, About and Credits, diagnostics, refresh, reauthorization, and quit actions")
            .accessibilityAction { openOptionsMenu() }
            // The glyph is narrower than its click target; let the target
            // reach into the margin so the glyph ends where the divider does.
            .padding(.trailing, -(6 * textScale).rounded())
    }

    /// A quiet action beside a filled one: text in the theme's action color.
    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .scaledFont(.body, weight: .medium)
                .lineLimit(1)
                .frame(minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.action)
        .linkCursor(true)
        .keyboardActivatable(theme: theme, action: action)
    }

    /// Swapping the popover's contents moves VoiceOver off the button that
    /// did it, so say what is shown now.
    private func showExample(_ visible: Bool) {
        setExample(visible)
        AccessibilityNotification.Announcement(
            visible ? "Showing example values, not your data" : "Example closed"
        ).post()
    }

    private func reauthorize() {
        Task { await model.reauthorizeAndAnnounce(metrics: RequestedMetrics.current) }
    }

    private func openOptionsMenu() {
        let frame = menuButtonFrame
        // Leave the gesture or key callback before the menu's tracking loop.
        DispatchQueue.main.async { showMenu(frame) }
    }

    var body: some View {
        VStack(spacing: 20) {
            if model.connected || model.snapshot.hasData || model.isShowingExample {
                if model.isShowingExample {
                    Text("Example values, not your data")
                        .scaledFont(size: 12, weight: .semibold)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: PopoverLayout.captionWidth, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: stripLayout.spacing) {
                        ForEach(displayedMetrics) { metric in
                            let reading = snapshot.readings[metric]
                            let isDragging = reorderSession?.source == metric
                            let showsFocusRing = previewFocusRing == metric
                                || (focusRingVisible && focusedMetric == metric && reorderSession == nil)
                            let offersRetry = reading?.availability == .unavailable && !model.loading
                            MetricGauge(
                                metric: metric,
                                reading: reading,
                                pending: Self.metricIsPending(reading: reading, loading: model.loading),
                                theme: theme
                            )
                            .accessibilityValue(model.isShowingExample ? "Example" : "")
                            .modifier(RetryTrait(offersRetry: offersRetry, retry: requestRefresh))
                            .contentShape(Rectangle())
                            // "Retry" in the tile is the action: a tap refreshes.
                            .simultaneousGesture(TapGesture().onEnded { if offersRetry { requestRefresh() } })
                            .linkCursor(offersRetry)
                            .overlay {
                                if showsFocusRing {
                                    MetricFocusRing(theme: theme)
                                }
                            }
                            .scaleEffect(isDragging ? 1.06 : 1)
                            .animation(reorderAnimation, value: isDragging)
                            .offset(x: metricOffsetX(for: metric))
                            .zIndex(isDragging ? 1 : 0)
                            .gesture(
                                DragGesture(
                                    minimumDistance: 4,
                                    coordinateSpace: .named(MetricStripLayout.coordinateSpaceName)
                                )
                                    .onChanged { value in
                                        updateReordering(
                                            metric: metric,
                                            translationX: value.translation.width,
                                            location: value.location
                                        )
                                    }
                                    .onEnded { value in
                                        finishReordering(
                                            metric: metric,
                                            translationX: value.translation.width,
                                            location: value.location
                                        )
                                    }
                            )
                            .grabCursor(isDragging: isDragging)
                            .id(metric)
                            .focusable()
                            // The system ring is a rectangle that ignores the
                            // tile's lift and offset; MetricFocusRing replaces it.
                            .focusEffectDisabled()
                            .focused($focusedMetric, equals: metric)
                            .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                                handleArrow(press, on: metric)
                            }
                            .onKeyPress(keys: [.space, .return]) { _ in
                                guard offersRetry else { return .ignored }
                                focusRingVisible = true
                                requestRefresh()
                                return .handled
                            }
                            // One hint: a second would replace the first.
                            .accessibilityHint(
                                offersRetry
                                    ? "Refreshes the stats now"
                                    : "Drag, or press Option with the Left or Right Arrow key, to reorder. The same order appears in Appearance."
                            )
                            .accessibilityActions {
                                // Only the moves that are possible here.
                                if metric != displayedMetrics.first {
                                    Button("Move Left") { moveMetric(metric, .left) }
                                }
                                if metric != displayedMetrics.last {
                                    Button("Move Right") { moveMetric(metric, .right) }
                                }
                            }
                        }
                    }
                    .coordinateSpace(name: MetricStripLayout.coordinateSpaceName)
                    .onGeometryChange(for: CGSize.self) { geometry in
                        geometry.size
                    } action: { size in
                        metricStripSize = size
                    }
                    .onGeometryChange(for: CGFloat.self) { geometry in
                        geometry.frame(in: .named(MetricStripLayout.viewportSpaceName)).minX
                    } action: { minX in
                        stripContentMinX = minX
                    }
                    // Room for the focus ring, which the scroll view would
                    // otherwise clip; the negative padding below gives it back
                    // so the popover keeps its size.
                    .padding(MetricFocusRing.outset + 1)
                    // Centers a strip too short to fill the popover.
                    .frame(minWidth: stripViewportWidth)
                }
                // `.hidden` still makes room for a scroll bar when a mouse is
                // connected. That pushed the popover's arrow out of its panel.
                .scrollIndicators(.never)
                // VoiceOver stops on the strip before the stats inside it.
                .accessibilityLabel("Stats")
                .coordinateSpace(name: MetricStripLayout.viewportSpaceName)
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.size.width
                } action: { width in
                    stripViewportWidth = width
                }
                .mask { overflowMask }
                .padding(-(MetricFocusRing.outset + 1))
                .onChange(of: focusedMetric) { _, metric in
                    focusRingVisible = metric != nil
                        && !Self.focusCameFromPointer(NSApp.currentEvent?.type)
                    guard let metric else { return }
                    withAnimation(reorderAnimation) {
                        scroller.scrollTo(metric)
                    }
                }
                .onChange(of: scrollRequest.id) { _, _ in
                    guard let metric = scrollRequest.metric else { return }
                    withAnimation(reorderAnimation) {
                        scroller.scrollTo(metric)
                    }
                }
                }
                .accessibilityHint(overflowEdges.trailing ? "More stats are available by scrolling" : "")
                if nothingPublishedYet {
                    // Wrapped at the narrowest content width at every width,
                    // so the popover height stays width-independent.
                    Text("Today’s scores arrive after your ring syncs with the \(model.descriptor.displayName) app on your phone, usually in the morning.")
                        .scaledFont(size: 11)
                        .foregroundStyle(theme.secondaryContent)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: PopoverLayout.captionWidth, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if model.isShowingExample {
                    HStack(spacing: 14) {
                        Button("Connect", action: showConnection)
                            .buttonStyle(.themedAction(theme))
                            .keyboardActivatable(theme: theme, action: showConnection)
                        textButton("Close Example") { showExample(false) }
                        Spacer(minLength: 0)
                    }
                }
                if everythingDenied {
                    Text("\(model.descriptor.displayName) denied access to every stat. Grant access again, or, if you already have, check that your \(model.descriptor.displayName) Membership is active.")
                        .scaledFont(size: 11)
                        .foregroundStyle(theme.secondaryContent)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: PopoverLayout.captionWidth, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if hasMissingPermissions {
                    Button(action: reauthorize) {
                        Label(
                            model.isAuthorizing ? "Opening \(model.descriptor.displayName)…" : permissionActionTitle,
                            systemImage: "exclamationmark.circle"
                        )
                        .scaledFont(size: 12, weight: .semibold)
                    }
                    .buttonStyle(.themedAction(theme))
                    .keyboardActivatable(theme: theme, action: reauthorize)
                    .disabled(model.loading)
                    .accessibilityHint("Opens \(model.descriptor.displayName) authorization to grant the missing data permission")
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider().overlay(theme.divider)
                HStack {
                    if model.descriptor.capabilities.reportsBattery {
                        BatteryRow(
                            battery: snapshot.battery,
                            loading: model.loading,
                            stale: model.snapshot.batteryIsStale,
                            staleSince: model.snapshot.batteryFetchedAt,
                            needsPermission: batteryNeedsAccess,
                            theme: theme
                        )
                        .accessibilityValue(model.isShowingExample ? "Example" : "")
                    }
                    Spacer()
                    optionsMenu
                }
            } else {
                VStack(spacing: 10) {
                    RingStatsLogoView(size: 30, color: theme.action)
                    Text("Connect \(model.descriptor.displayName) to see today’s scores")
                        .scaledFont(size: 14, weight: .medium)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: PopoverLayout.captionWidth)
                    Text("Free, about two minutes. Uses your own \(model.descriptor.displayName) developer app, so your data goes from \(model.descriptor.displayName) to this Mac only.")
                        .scaledFont(size: 11)
                        .foregroundStyle(theme.secondaryContent)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: PopoverLayout.captionWidth)
                    Button("Connect", action: showConnection)
                        .buttonStyle(.themedAction(theme))
                        .keyboardActivatable(theme: theme, action: showConnection)
                    if model.state != .authorizing {
                        textButton("See an Example") { showExample(true) }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 132)
                HStack {
                    if model.state == .authorizing {
                        Button("Cancel") {
                            Task { await model.cancelAuthorization() }
                        }
                        .keyboardActivatable(theme: theme) { Task { await model.cancelAuthorization() } }
                    }
                    Spacer()
                    optionsMenu
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, PopoverLayout.topPadding(scale: textScale))
        .padding(.bottom, 22)
        .frame(minWidth: 420, maxWidth: .infinity)
        .foregroundStyle(theme.primaryContent)
        .preferredColorScheme(theme.preferredColorScheme)
        .overlay(alignment: .topTrailing) {
            if model.connected || model.snapshot.hasData {
                RefreshStatusView(theme: theme, nothingPublished: nothingPublishedYet, requestRefresh: requestRefresh)
                    .padding(.top, 10)
                    .padding(.horizontal, 24)
            }
        }
        .onDisappear {
            settlementID = nil
            reorderSession = nil
            dragTranslationX = 0
            settlingSourceOffsetX = nil
        }
    }

}

/// Makes a failed stat a button for assistive technology. Other stats are
/// text: one that says "button" and does nothing when pressed misleads.
private struct RetryTrait: ViewModifier {
    let offersRetry: Bool
    let retry: () -> Void

    func body(content: Content) -> some View {
        if offersRetry {
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, retry)
        } else {
            content.accessibilityAddTraits(.isStaticText)
        }
    }
}
