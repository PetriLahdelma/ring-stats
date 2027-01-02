import AppKit
import Foundation
import SwiftUI
import Testing
@testable import RingStats
@testable import RingStatsCore
@testable import RingStatsOura

/// Reads the accessibility tree VoiceOver and Voice Control are given for the
/// popover and every window, and checks it. Each tree is also written to
/// `.build/state-gallery/accessibility`, in reading order, for review.
///
/// This proves what is exposed, not how VoiceOver behaves with it, so the
/// manual checks in ACCESSIBILITY.md still matter.
///
/// It is part of `AppShellTests` so that the two never run at once: windows
/// open here would take focus from the ones whose Tab stops are counted there.
extension AppShellTests {
@Suite(.serialized) @MainActor
struct AccessibilityTreeTests {
    private static let controls: Set<String> = [
        "AXButton", "AXCheckBox", "AXSlider", "AXPopUpButton", "AXMenuButton", "AXTextField", "AXLink",
        "AXRadioButton", "AXSwitch", "AXTextArea",
    ]

    @Test(arguments: GalleryState.allCases)
    func thePopoverReadsWell(state: GalleryState) async throws {
        let nodes = try await popover(state)
        #expect(!nodes.isEmpty, "no accessibility tree for \(state)")
        check(nodes, name: "popover-\(state.rawValue)")
        #expect(nodes.contains { $0.name == "Ring Stats menu" && $0.role == "AXButton" }, "\(state)")
    }

    /// Each stat is one stop with its value, in the order shown, before the
    /// battery and the menu.
    @Test func thePopoverReadsInOrder() async throws {
        let names = try await popover(.connected).map(\.name)
        let expected = [
            "Readiness, 84, Good", "Sleep, 78, Good", "Activity, 91, Optimal", "Heart rate, 58 bpm, 7 minutes ago",
            "Stress, 42 minutes, Normal", "Battery 76%, Not charging", "Ring Stats menu",
        ]
        #expect(names.filter(expected.contains) == expected, "\(names)")
        let strip = try await popover(.connected).first { $0.role == "AXScrollArea" }
        #expect(strip?.name == "Stats")
    }

    /// A stat is a button only when pressing it does something.
    @Test func onlyAFailedStatIsAButton() async throws {
        let status = try await popover(.partialFailure).first { $0.name.hasPrefix("Some stats stale") }
        #expect(status?.role == "AXButton")
        let sleep = try await popover(.connected).first { $0.name.hasPrefix("Sleep,") }
        #expect(sleep?.role == "AXStaticText")
        #expect(sleep?.actions.sorted() == ["Move Left", "Move Right"])
        let first = try await popover(.connected).first { $0.name.hasPrefix("Readiness,") }
        #expect(first?.actions == ["Move Right"])

        let snapshot = HealthSnapshot(
            readings: [.readiness: .placeholder(for: .timedOut), .sleep: MetricReading(value: "78", detail: "Good", score: 78)],
            battery: nil, fetchedAt: Date(), coveredMetrics: [.readiness, .sleep]
        )
        let model = AppViewModel(
            auth: AuthStub(configured: true, connected: true),
            api: SnapshotStub(results: [.success(snapshot)]),
            descriptor: OuraProvider.descriptor,
            checkConnectionOnInit: false
        )
        await model.updateConnectionState()
        await model.refreshNow(metrics: [.readiness, .sleep])
        let nodes = try tree(of: MenuPopoverView(showConnection: {}).environmentObject(model).frame(width: 680))
        let failed = nodes.first { $0.name == "Readiness, unavailable. Retry." }
        #expect(failed?.role == "AXButton")
        #expect(failed?.help == "Refreshes the stats now")
    }

    @Test func exampleValuesSaySo() async throws {
        let nodes = try await popover(.example)
        #expect(nodes.contains { $0.name == "Example values, not your data" })
        let stats = nodes.filter { node in Metric.allCases.contains { node.name.hasPrefix($0.title + ",") } }
        #expect(stats.count == Metric.defaultVisible.count)
        #expect(stats.allSatisfy { $0.value == "Example" }, "\(stats)")
    }

    @Test(arguments: [TextSizePreference.standard, .largest])
    func everyWindowReadsWell(textSize: TextSizePreference) async throws {
        let setup = await model(connected: false)
        let connected = await model(connected: true)
        var windows: [(String, AnyView)] = AppearanceTab.allCases.map { tab in
            ("appearance-\(tab.rawValue)", AnyView(AppearanceSettingsView(initialTab: tab)))
        }
        windows += ConnectionStep.allCases.map { step in
            ("connection-\(step.rawValue)",
             AnyView(ConnectionSettingsView(initialStep: step, onShowExample: {}).environmentObject(setup)))
        }
        windows += [
            ("connection-management", AnyView(ConnectionSettingsView().environmentObject(connected))),
            ("about", AnyView(AboutCreditsView())),
            ("diagnostics", AnyView(DiagnosticsView().environmentObject(setup))),
        ]
        for (name, view) in windows {
            let nodes = try tree(of: view.environment(\.textScale, textSize.scale))
            check(nodes, name: "\(textSize.rawValue)-\(name)")
            #expect(nodes.contains { $0.role == "AXHeading" }, "\(name) has no heading")
            if name == "appearance-stats" {
                // Every row's checkbox and reorder handle.
                for metric in Metric.allCases {
                    #expect(nodes.contains { $0.role == "AXCheckBox" && $0.name == metric.title }, "\(metric)")
                    #expect(nodes.contains { $0.name == "Reorder \(metric.title)" && !$0.actions.isEmpty }, "\(metric)")
                }
            }
        }
    }

    // MARK: Rules

    private func check(_ nodes: [Node], name: String) {
        try? write(nodes, name: name)
        // One stop each: the same words twice in a row is a control and its
        // wrapper both being read.
        for (node, next) in zip(nodes, nodes.dropFirst()) where !node.name.isEmpty && Self.controls.contains(next.role) {
            #expect(node.name != next.name || node.role == "AXStaticText", "\(name): \(node.name) is read twice")
        }
        for node in nodes {
            if Self.controls.contains(node.role) {
                #expect(!node.name.isEmpty, "\(name): a nameless \(node.role) at \(node.frame)")
            }
            // Abbreviations and symbols that read badly aloud.
            #expect(!node.name.contains("—") && !node.name.contains(" · "), "\(name): \(node.name)")
            #expect(node.role != "AXUnknown", "\(name): no role for \(node.name)")
            #expect(node.name.range(of: #"\b\d+[mhd]\b"#, options: .regularExpression) == nil, "\(name): \(node.name)")
        }
    }

    // MARK: Reading the tree

    struct Node: CustomStringConvertible {
        let depth: Int
        let role: String
        let name: String
        let value: String
        let help: String
        let actions: [String]
        let frame: NSRect

        var description: String {
            var line = "\(role) \"\(name)\""
            if !value.isEmpty { line += " value=\"\(value)\"" }
            if !help.isEmpty { line += " hint=\"\(help)\"" }
            if !actions.isEmpty { line += " actions=\(actions)" }
            return line + " \(Int(frame.width))x\(Int(frame.height))"
        }
    }

    private func popover(_ state: GalleryState) async throws -> [Node] {
        let fixture = try await GalleryFixture(state: state, theme: .ringStats)
        defer { fixture.release() }
        return try tree(of: MenuPopoverShell(geometry: PopoverGeometryModel()) {
            MenuPopoverView(showConnection: {}).environmentObject(fixture.model)
        }
        .defaultAppStorage(fixture.defaults)
        .frame(width: PopoverLayout.defaultWidth))
    }

    private func model(connected: Bool) async -> AppViewModel {
        let model = AppViewModel(
            auth: AuthStub(configured: connected, connected: connected),
            api: SnapshotStub(results: []),
            descriptor: OuraProvider.descriptor,
            checkConnectionOnInit: false
        )
        await model.updateConnectionState()
        return model
    }

    private func tree<V: View>(of view: V) throws -> [Node] {
        setAssistiveTechnology(true)
        defer { setAssistiveTechnology(false) }
        let hosting = NSHostingView(rootView: view)
        hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.close() }
        for _ in 0..<5 { _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02)) }
        var nodes: [Node] = []
        collect(hosting, depth: 0, into: &nodes)
        return nodes
    }

    /// SwiftUI builds its tree only for assistive technology, which announces
    /// itself by setting this attribute on the app. Called by name because
    /// the method is deprecated for apps that implement accessibility.
    private func setAssistiveTechnology(_ active: Bool) {
        _ = NSApplication.shared.perform(
            NSSelectorFromString("accessibilitySetValue:forAttribute:"),
            with: NSNumber(value: active),
            with: "AXEnhancedUserInterface" as NSString
        )
    }

    /// SwiftUI's nodes implement the accessibility methods without declaring
    /// the protocol, so they are read by name.
    private func read(_ key: String, from element: NSObject) -> Any? {
        if element.responds(to: NSSelectorFromString(key)), let value = element.value(forKey: key) { return value }
        // List rows still answer only the older attribute API.
        guard let attribute = Self.legacyAttributes[key],
              element.responds(to: NSSelectorFromString("accessibilityAttributeNames")),
              let names = element.value(forKey: "accessibilityAttributeNames") as? [String], names.contains(attribute)
        else { return nil }
        return element.perform(NSSelectorFromString("accessibilityAttributeValue:"), with: attribute as NSString)?
            .takeUnretainedValue()
    }

    private static let legacyAttributes = [
        "accessibilityRole": "AXRole", "accessibilityLabel": "AXDescription", "accessibilityTitle": "AXTitle",
        "accessibilityValue": "AXValue", "accessibilityHelp": "AXHelp", "accessibilityChildren": "AXChildren",
    ]

    private func collect(_ element: NSObject, depth: Int, into nodes: inout [Node]) {
        guard depth < 24 else { return }
        // macOS 27 answers a menu button's title as an attributed string.
        func text(_ key: String) -> String {
            let words = read(key, from: element)
            return (words as? String) ?? (words as? NSAttributedString)?.string ?? ""
        }
        let label = text("accessibilityLabel")
        let rawValue = read("accessibilityValue", from: element).map { "\($0)" } ?? ""
        let spokenValue = text("accessibilityValueDescription")
        let role = text("accessibilityRole")
        // AppKit's own scroll bars have nameless parts.
        if role == "AXScrollBar" { return }
        var name = label.isEmpty ? text("accessibilityTitle") : label
        var value = spokenValue.isEmpty ? rawValue : spokenValue
        // Plain text carries its words as the value.
        if name.isEmpty, role == "AXStaticText" || role == "AXHeading" { (name, value) = (value, "") }
        let actions = (read("accessibilityCustomActions", from: element) as? [NSAccessibilityCustomAction])?.map(\.name) ?? []
        if depth > 0 {
            nodes.append(Node(
                depth: depth,
                role: role,
                name: name,
                value: role == "AXTextArea" ? "" : value,
                help: text("accessibilityHelp"),
                actions: actions,
                frame: (read("accessibilityFrame", from: element) as? NSValue)?.rectValue ?? .zero
            ))
        }
        for child in (read("accessibilityChildren", from: element) as? [Any]) ?? [] {
            if let child = child as? NSObject { collect(child, depth: depth + 1, into: &nodes) }
        }
    }

    private func write(_ nodes: [Node], name: String) throws {
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/state-gallery/accessibility", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let text = nodes.map { String(repeating: "  ", count: $0.depth - 1) + $0.description }.joined(separator: "\n")
        try Data((text + "\n").utf8).write(to: directory.appendingPathComponent("\(name).txt"))
    }
}
}
