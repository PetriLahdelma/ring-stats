import AppKit
import Foundation
import SwiftUI
import Testing
@testable import RingStats
@testable import RingStatsCore
@testable import RingStatsOura

@Suite(.serialized) @MainActor
struct AccessibilityTreeTests {
    @Test func explore() async throws {
        for enhanced in [false, true] {
            if enhanced {
                _ = NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: true), with: "AXEnhancedUserInterface" as NSString)
            }
            let fixture = try await GalleryFixture(state: .partialFailure, theme: .ringStats)
            let popover = MenuPopoverShell(geometry: PopoverGeometryModel()) {
                MenuPopoverView(showConnection: {}).environmentObject(fixture.model)
            }.defaultAppStorage(fixture.defaults)
            dump("popover \(enhanced)", popover)
            dump("stats \(enhanced)", AppearanceSettingsView(initialTab: .stats))
            dump("look \(enhanced)", AppearanceSettingsView(initialTab: .look))
        }
    }

    private func dump<V: View>(_ name: String, _ view: V) {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        for _ in 0..<5 { _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
        print("AXTREE ==== \(name)")
        walk(hosting, 0)
        window.close()
    }

    private func walk(_ element: Any, _ depth: Int) {
        guard depth < 20, let node = element as? any NSAccessibilityProtocol else {
            print("AXTREE", String(repeating: "  ", count: depth), "not AX:", type(of: element))
            return
        }
        print("AXTREE", String(repeating: "  ", count: depth), type(of: element),
              node.accessibilityRole()?.rawValue ?? "-", node.accessibilitySubrole()?.rawValue ?? "-",
              "label=\(node.accessibilityLabel() ?? "nil") title=\(node.accessibilityTitle() ?? "nil") value=\(String(describing: node.accessibilityValue())) help=\(node.accessibilityHelp() ?? "nil") el=\(node.isAccessibilityElement()) actions=\(node.accessibilityCustomActions()?.map(\.name) ?? [])")
        for child in node.accessibilityChildren() ?? [] { walk(child, depth + 1) }
    }
}
