import SwiftUI
import RingStatsCore

/// The three groups of the Appearance window.
enum AppearanceTab: String, CaseIterable, Identifiable {
    case look
    case notifications
    case stats

    /// The last tab opened, so the window reopens on it and so the app can
    /// refit the window when the tab changes.
    static let storageKey = "appearance-tab"

    var id: String { rawValue }

    static func resolve(_ storedValue: String?) -> AppearanceTab {
        storedValue.flatMap(AppearanceTab.init(rawValue:)) ?? .look
    }

    var title: String {
        switch self {
        case .look: "Look"
        case .notifications: "Notifications"
        case .stats: "Stats"
        }
    }
}

struct AppearanceSettingsView: View {
    @AppStorage(AppTheme.storageKey) private var selectedThemeRaw = AppTheme.ringStats.rawValue
    @AppStorage(MetricConfiguration.storageKey) private var rawConfiguration = MetricConfiguration.default.encoded
    @AppStorage(TextSizePreference.storageKey) private var textSizeRaw = TextSizePreference.standard.rawValue
    @AppStorage(LowBatteryPreference.storageKey) private var lowBatteryAlerts = false
    @AppStorage(LowBatteryPreference.thresholdKey) private var lowBatteryThreshold = LowBatteryAlert.threshold
    @AppStorage(LowBatteryPreference.quietHoursKey) private var quietHoursOn = false
    @AppStorage(LowBatteryPreference.quietStartKey) private var quietStart = QuietHours.default.start
    @AppStorage(LowBatteryPreference.quietEndKey) private var quietEnd = QuietHours.default.end
    @AppStorage(LowBatteryPreference.bedtimeKey) private var bedtimeReminder = false
    @AppStorage(ScoresNotificationPreference.storageKey) private var scoresNotifications = false
    @AppStorage(MenuBarValuePreference.storageKey) private var menuBarValueRaw = MenuBarValuePreference.nothing.rawValue
    @State private var notificationsDenied = false

    private var textSize: Binding<TextSizePreference> {
        Binding(
            get: { TextSizePreference.resolve(textSizeRaw) },
            set: { textSizeRaw = $0.rawValue }
        )
    }
    private var menuBarChoices: [MenuBarValuePreference] {
        MenuBarValuePreference.choices(for: capabilities)
    }

    private var menuBarValue: Binding<MenuBarValuePreference> {
        Binding(
            get: {
                let saved = MenuBarValuePreference.resolve(menuBarValueRaw)
                return menuBarChoices.contains(saved) ? saved : .nothing
            },
            set: { menuBarValueRaw = $0.rawValue }
        )
    }
    @Environment(\.textScale) private var textScale

    static let windowWidth: CGFloat = 500
    static let notificationsDeniedMessage =
        "Notifications are off for Ring Stats. Allow them in System Settings, Notifications."

    /// The stats list shows every row without scrolling. A row is 38 pt
    /// until Extra Large text outgrows that; the insets are the list's own.
    static func listHeight(rows: Int, textScale: CGFloat) -> CGFloat {
        let row = max(38, (17 * textScale).rounded() + 16)
        return CGFloat(rows) * row + 20
    }
    @State private var configuration: MetricConfiguration
    /// The stats list's selected row, which Space shows or hides and
    /// Option-Up and Option-Down move.
    @State private var selectedMetric: Metric?
    @FocusState private var themeGroupFocused: Bool
    @State private var themeFocusRingVisible = false
    @State private var tab: AppearanceTab
    @FocusState private var tabBarFocused: Bool
    @State private var tabBarRingVisible = false

    /// What the connected provider supplies; settings it cannot honor are
    /// left out.
    private let capabilities: ProviderCapabilities

    /// - Parameter initialTab: The tab to open on. The state gallery renders
    ///   each one; the app reopens on the last tab used.
    /// - Parameter initialSelection: A selected stats row, for the gallery.
    init(
        initialTab: AppearanceTab? = nil,
        initialSelection: Metric? = nil,
        capabilities: ProviderCapabilities = ProviderRegistry.selected.descriptor.capabilities
    ) {
        self.capabilities = capabilities
        let stored = UserDefaults.standard.string(forKey: MetricConfiguration.storageKey)
        _selectedMetric = State(initialValue: initialSelection)
        _configuration = State(initialValue: MetricConfiguration.decode(stored))
        _tab = State(initialValue: initialTab ?? AppearanceTab.resolve(UserDefaults.standard.string(forKey: AppearanceTab.storageKey)))
    }

    private var selectedTheme: AppTheme {
        AppTheme.resolve(selectedThemeRaw)
    }

    private func apply(_ updated: MetricConfiguration) {
        let normalized = updated.normalized
        configuration = normalized
        rawConfiguration = normalized.encoded
    }

    private func visibilityBinding(for metric: Metric) -> Binding<Bool> {
        Binding {
            !configuration.hidden.contains(metric)
        } set: { visible in
            var updated = configuration
            if visible {
                updated.hidden.remove(metric)
            } else if updated.visibleMetrics.count > 1 {
                updated.hidden.insert(metric)
            }
            apply(updated)
        }
    }

    private func move(_ metric: Metric, offset: Int) {
        apply(configuration.moving(metric, by: offset))
        selectedMetric = metric
        if let place = configuration.reorderCapabilities(for: metric) {
            AccessibilityNotification.Announcement(
                "\(metric.title) moved to position \(place.position) of \(place.total)"
            ).post()
        }
    }

    private func moveFromKeyboard(_ metric: Metric, offset: Int) {
        let place = configuration.reorderCapabilities(for: metric)
        guard (offset < 0 ? place?.canMoveUp : place?.canMoveDown) == true else {
            AccessibilityNotification.Announcement("\(metric.title) is already \(offset < 0 ? "first" : "last")").post()
            return
        }
        move(metric, offset: offset)
    }

    private func reset() {
        apply(.default)
        AccessibilityNotification.Announcement("Stats reset").post()
    }

    /// Space shows or hides the selected stat; Option-Up and Option-Down move
    /// it. Plain arrows stay with the list, which moves the selection.
    private func handleListKey(_ press: KeyPress) -> KeyPress.Result {
        guard let metric = selectedMetric else { return .ignored }
        switch press.key {
        case .space:
            let binding = visibilityBinding(for: metric)
            let lastVisible = configuration.visibleMetrics.count == 1 && binding.wrappedValue
            guard !lastVisible else {
                AccessibilityNotification.Announcement("At least one stat must remain visible").post()
                return .handled
            }
            binding.wrappedValue.toggle()
            AccessibilityNotification.Announcement("\(metric.title) \(binding.wrappedValue ? "shown" : "hidden")").post()
            return .handled
        case .upArrow where press.modifiers.contains(.option):
            moveFromKeyboard(metric, offset: -1)
            return .handled
        case .downArrow where press.modifiers.contains(.option):
            moveFromKeyboard(metric, offset: 1)
            return .handled
        default:
            return .ignored
        }
    }

    /// The theme choices as one keyboard stop, like a macOS radio group: Tab
    /// reaches it whatever the Keyboard navigation setting, and the arrow
    /// keys change the theme.
    private var themeGroup: some View {
        VStack(spacing: 0) {
            themeOption(.ringStats)
            SettingsCardDivider(leadingInset: 26 + (20 * textScale).rounded())
            themeOption(.landscape)
            SettingsCardDivider(leadingInset: 26 + (20 * textScale).rounded())
            themeOption(.holographic)
        }
        .settingsCard()
        .overlay {
            if themeFocusRingVisible && themeGroupFocused {
                FocusRing(theme: .ringStats, cornerRadius: 12, outset: 3)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($themeGroupFocused)
        .onChange(of: themeGroupFocused) { _, focused in
            themeFocusRingVisible = focused && !MenuPopoverView.focusCameFromPointer(NSApp.currentEvent?.type)
        }
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
            themeFocusRingVisible = true
            let offset = press.key == .upArrow || press.key == .leftArrow ? -1 : 1
            guard let next = selectedTheme.neighbor(offset) else { return .handled }
            selectedThemeRaw = next.rawValue
            AccessibilityNotification.Announcement("\(next.title) theme").post()
            return .handled
        }
    }

    private func themeOption(_ theme: AppTheme) -> some View {
        let selected = selectedTheme == theme
        // Not a Button: the whole group is one keyboard stop (see
        // themeGroup), so the rows must not add stops of their own when
        // macOS Keyboard navigation is on.
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .scaledFont(size: 16, weight: .medium)
                .foregroundStyle(selected ? Palette.signalBlue : Palette.secondaryInk)
                .frame(width: (20 * textScale).rounded(), height: (20 * textScale).rounded())

            VStack(alignment: .leading, spacing: 3) {
                Text(theme.title)
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundStyle(Palette.ink)
                Text(theme.summary)
                    .scaledFont(.caption)
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            ThemePreview(theme: theme)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture { selectedThemeRaw = theme.rawValue }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selectedThemeRaw = theme.rawValue }
        .accessibilityLabel(theme.title)
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityHint(theme.summary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Appearance")
                .windowTitle()
            Text("Choose the theme, text size, notifications, stats, and opening at login.")
                .foregroundStyle(Palette.secondaryInk)

            // Three tabs instead of one stack: stacked, the window outgrew a
            // 13-inch display once the notification switches arrived, and
            // its last control scrolled below the fold. The bar is drawn
            // here rather than by NSTabView so the state gallery captures
            // it and so it is one keyboard stop that the arrows move.
            tabBar
                .padding(.top, 2)
            Group {
                switch tab {
                case .look: lookTab
                case .notifications: notificationsTab
                case .stats: statsTab
                }
            }
            // Each tab is as tall as its content; the app refits the window
            // when the tab changes, so no tab carries another's empty space.
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .onChange(of: tab) { _, tab in
            UserDefaults.standard.set(tab.rawValue, forKey: AppearanceTab.storageKey)
        }
        .padding(24)
        .scaledFont(.body)
        .scaledControls()
        .frame(width: (Self.windowWidth * textScale).rounded(), alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Palette.canvasWarm)
        .foregroundStyle(Palette.ink)
        .onChange(of: rawConfiguration) { _, newValue in
            let updated = MetricConfiguration.decode(newValue)
            if updated != configuration {
                configuration = updated
            }
        }
    }
}

extension AppearanceSettingsView {
    /// The notification switches. Each asks macOS for permission the first
    /// time it is turned on and turns itself back off when that is refused.
    fileprivate var notificationsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if notificationsDenied {
                Text(Self.notificationsDeniedMessage)
                    .scaledFont(.caption)
                    .foregroundStyle(Palette.alertText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                if capabilities.reportsBattery {
                    notificationRow(
                        "Low battery alert",
                        caption: "Notifies you once when the ring drops below the level you choose, and again only after it has charged.",
                        isOn: $lowBatteryAlerts,
                        hint: "Notifies you when the ring battery drops below \(lowBatteryThreshold)%"
                    ) {
                        if lowBatteryAlerts {
                            ScaledPicker(
                                "Low battery level",
                                selection: $lowBatteryThreshold,
                                options: LowBatteryAlert.thresholds
                            ) { "Below \($0)%" }
                            .keyboardStepper(cornerRadius: 6) { offset in
                                let all = LowBatteryAlert.thresholds
                                let index = (all.firstIndex(of: lowBatteryThreshold) ?? 2) + offset
                                if all.indices.contains(index) { lowBatteryThreshold = all[index] }
                            }
                        }
                    }
                    SettingsCardDivider()
                }
                notificationRow(
                    "Quiet hours",
                    caption: capabilities.reportsBattery
                        ? "No notifications between these hours; a low battery is announced afterwards if it is still low."
                        : "No notifications between these hours.",
                    isOn: $quietHoursOn,
                    hint: "Holds notifications between the chosen hours",
                    requiresPermission: false
                ) {
                    if quietHoursOn {
                        HStack(spacing: 6) {
                            hourPicker("From", selection: $quietStart)
                            Text("to").scaledFont(.caption).foregroundStyle(Palette.secondaryInk)
                            hourPicker("To", selection: $quietEnd)
                        }
                    }
                }
                if capabilities.reportsBattery {
                    SettingsCardDivider()
                    notificationRow(
                        "Charge before bed",
                        caption: "In the evening, if the ring is draining fast enough to be low by morning, suggests charging it. Uses the quiet hours as night, or 22:00 to 07:00.",
                        isOn: $bedtimeReminder,
                        hint: "Suggests charging in the evening when the ring will not last the night"
                    ) { EmptyView() }
                }
                SettingsCardDivider()
                notificationRow(
                    "Today's scores are in",
                    caption: "Once a day, when the morning sync lands. The notification names no value.",
                    isOn: $scoresNotifications,
                    hint: "Notifies you once a day when today's scores arrive"
                ) { EmptyView() }
            }
            .settingsCard()
        }
    }

    private func hourPicker(_ label: String, selection: Binding<Int>) -> some View {
        ScaledPicker("Quiet hours \(label.lowercased())", selection: selection, options: Array(0..<24)) {
            String(format: "%02d:00", $0)
        }
        .keyboardStepper(cornerRadius: 6) { offset in
            selection.wrappedValue = (selection.wrappedValue + offset + 24) % 24
        }
    }

    private func notificationRow<Accessory: View>(
        _ title: String,
        caption: String,
        isOn: Binding<Bool>,
        hint: String,
        requiresPermission: Bool = true,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .scaledFont(.headline)
                Text(caption)
                    .scaledFont(.caption)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            accessory()
            Toggle(title, isOn: isOn)
                .keyboardToggle(isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(Palette.signalBlue)
                .accessibilityHint(hint)
        }
        .settingsCardRow()
        .onChange(of: isOn.wrappedValue) { _, enabled in
            guard enabled, requiresPermission else { return }
            Task {
                let granted = await UserNotificationsNotifier().requestAuthorization()
                notificationsDenied = !granted
                if !granted {
                    // The switch turns itself back off; say why.
                    isOn.wrappedValue = false
                    AccessibilityNotification.Announcement(Self.notificationsDeniedMessage).post()
                }
            }
        }
    }
}

extension AppearanceSettingsView {
    fileprivate var lookTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Theme")
                .sectionTitle()
            themeGroup
            VStack(spacing: 0) {
                HStack {
                    Text("Text size")
                        .scaledFont(.headline)
                    Spacer()
                    TextSizeSlider(selection: textSize)
                        .keyboardStepper { offset in
                            let sizes = TextSizePreference.allCases
                            let index = (sizes.firstIndex(of: textSize.wrappedValue) ?? 0) + offset
                            if sizes.indices.contains(index) { textSize.wrappedValue = sizes[index] }
                        }
                }
                .settingsCardRow()
                SettingsCardDivider()
                LoginItemRow()
                    .settingsCardRow()
            }
            .settingsCard()
        }
        .padding(.top, 4)
    }

    fileprivate var notificationsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            notificationsSection
        }
        .padding(.top, 4)
    }

    fileprivate var statsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Stats")
                        .sectionTitle()
                    Text("Show or hide stats, and drag rows to reorder them.")
                        .scaledFont(.caption)
                        .foregroundStyle(Palette.secondaryInk)
                }
                Spacer()
                Button(action: reset) { Text("Reset").scaledFont(.body) }
                    .keyboardActivatable(action: reset)
                    .accessibilityHint("Shows the default stats in their default order")
            }

            List(selection: $selectedMetric) {
                ForEach(configuration.order) { metric in
                    let capabilities = configuration.reorderCapabilities(for: metric)
                    HStack(spacing: 10) {
                        Toggle(isOn: visibilityBinding(for: metric)) {
                            Label {
                                Text(metric.title)
                            } icon: {
                                // One width, so the names line up.
                                Image(systemName: metric.symbolName)
                                    .frame(width: (18 * textScale).rounded())
                            }
                            .scaledFont(.body)
                            .modifier(ListRowInk(Palette.ink))
                        }
                        .toggleStyle(.checkbox)
                        .disabled(
                            configuration.visibleMetrics.count == 1
                                && !configuration.hidden.contains(metric)
                        )

                        Spacer()
                        Image(systemName: "line.3.horizontal")
                            .scaledFont(size: 12, weight: .medium)
                            .modifier(ListRowInk(Palette.secondaryInk))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                            .accessibilityLabel("Reorder \(metric.title)")
                            .accessibilityValue(
                                "Position \(capabilities?.position ?? 1) of \(capabilities?.total ?? configuration.order.count)"
                            )
                            .accessibilityHint("Drag, or select the row and press Option-Up or Option-Down, to move this stat")
                            .accessibilityActions {
                                if capabilities?.canMoveUp == true {
                                    Button("Move Up") { move(metric, offset: -1) }
                                }
                                if capabilities?.canMoveDown == true {
                                    Button("Move Down") { move(metric, offset: 1) }
                                }
                            }
                    }
                    .padding(.vertical, 3)
                    .tag(metric)
                }
                .onMove { offsets, destination in
                    apply(configuration.moving(fromOffsets: offsets, toOffset: destination))
                }
            }
            .frame(height: Self.listHeight(rows: configuration.order.count, textScale: textScale))
            .scrollContentBackground(.hidden)
            .settingsCard()
            .accessibilityLabel("Stats")
            .onKeyPress(keys: [.space, .upArrow, .downArrow], action: handleListKey)

            Text("At least one stat stays visible. From the keyboard, select a row, then press Space to show or hide it, or Option with the Up or Down Arrow to move it.")
                .scaledFont(.caption)
                .foregroundStyle(Palette.secondaryInk)

            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("In the menu bar")
                        .scaledFont(.headline)
                    Text("Show a value beside the icon, so a glance needs no click. Anyone who sees your screen sees it too.")
                        .scaledFont(.caption)
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                ScaledPicker("In the menu bar", selection: menuBarValue, options: menuBarChoices, title: \.title)
                .keyboardStepper(cornerRadius: 6) { offset in
                    let all = menuBarChoices
                    let index = (all.firstIndex(of: menuBarValue.wrappedValue) ?? 0) + offset
                    if all.indices.contains(index) { menuBarValue.wrappedValue = all[index] }
                }
                .accessibilityHint("Shows the chosen stat beside the menu bar icon")
            }
            .settingsCardRow()
            .settingsCard()
        }
        .padding(.top, 4)
    }
}

extension AppearanceSettingsView {
    /// The three tabs as one keyboard stop: Tab reaches the bar, the arrow
    /// keys move between tabs, a click picks one. Drawn with the window's
    /// own card and ink so every theme and both appearances read it.
    fileprivate var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(AppearanceTab.allCases) { candidate in
                // Not a Button, like the theme rows: the bar is one keyboard
                // stop, and buttons would add three more when macOS Keyboard
                // navigation is on.
                Text(candidate.title)
                    .scaledFont(.headline)
                    .foregroundStyle(tab == candidate ? Palette.onSignalBlue : Palette.ink)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    // Filled, because the card color on this bar measured
                    // 1.2:1 and the open tab must be told at 3:1.
                    .background(
                        tab == candidate ? Palette.signalBlue : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { tab = candidate }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(candidate.title)
                    .accessibilityAddTraits(tab == candidate ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { tab = candidate }
            }
        }
        .padding(3)
        .background(Palette.separator.opacity(0.35), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            if tabBarRingVisible && tabBarFocused {
                FocusRing(theme: .ringStats, cornerRadius: 9, outset: 3)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($tabBarFocused)
        .onChange(of: tabBarFocused) { _, focused in
            tabBarRingVisible = focused && !MenuPopoverView.focusCameFromPointer(NSApp.currentEvent?.type)
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            let all = AppearanceTab.allCases
            let index = (all.firstIndex(of: tab) ?? 0) + (press.key == .leftArrow ? -1 : 1)
            guard all.indices.contains(index) else { return .handled }
            tabBarRingVisible = true
            tab = all[index]
            AccessibilityNotification.Announcement("\(all[index].title) section").post()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityLabel("Appearance sections")
        .accessibilityValue(tab.title)
        .accessibilityHint("Use the Left and Right Arrow keys to change the section")
    }
}

/// A list row's text color, which turns to the system's selected-text color
/// on the blue selection. Ink there measured 3.2:1 and secondary ink 2.2:1.
private struct ListRowInk: ViewModifier {
    @Environment(\.backgroundProminence) private var prominence
    private let color: Color

    init(_ color: Color) {
        self.color = color
    }

    func body(content: Content) -> some View {
        content.foregroundStyle(
            prominence == .increased ? Color(nsColor: .alternateSelectedControlTextColor) : color
        )
    }
}
