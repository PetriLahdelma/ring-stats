import AppKit
import SwiftUI
import UniformTypeIdentifiers
import RingStatsCore

/// Shows the redacted diagnostics report so the user can read exactly what
/// they would share before copying or saving it. Nothing is sent anywhere.
struct DiagnosticsView: View {
    @EnvironmentObject private var model: AppViewModel
    @State private var report = ""
    @State private var copied = false
    @State private var reportFocused = false
    @State private var scroller = ReportScroller()
    @Environment(\.textScale) private var textScale

    static let baseSize = CGSize(width: 560, height: 520)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diagnostics")
                .windowTitle()
            Text("Review this report before sharing it. It lists app state and recent events, and never includes health values, credentials, tokens, or account identifiers.")
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            ReportTextView(
                text: report,
                fontSize: (ScaledTextStyle.caption.baseSize * textScale).rounded(),
                scroller: scroller,
                keyboardFocused: $reportFocused
            )
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                if reportFocused {
                    FocusRing(theme: .ringStats, cornerRadius: 10, outset: 3)
                }
            }
            .modifier(KeyboardReachable(
                theme: .ringStats,
                cornerRadius: 10,
                outset: 3,
                keys: ReportScroller.keys
            ) { scroller.handle($0.key) })
            HStack {
                Button(action: regenerate) { Text("Refresh Report").scaledFont(.body) }
                    .keyboardActivatable(action: regenerate)
                Spacer()
                Button(action: copy) { Text(copied ? "Copied" : "Copy").scaledFont(.body) }
                    .keyboardActivatable(action: copy)
                Button("Save…", action: save)
                    .keyboardActivatable(action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.primaryAction)
            }
        }
        .padding(24)
        .scaledFont(.body)
        .frame(
            width: (Self.baseSize.width * textScale).rounded(),
            height: (Self.baseSize.height * textScale).rounded(),
            alignment: .topLeading
        )
        .background(Palette.canvasWarm)
        .foregroundStyle(Palette.ink)
        .onAppear { regenerate() }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        copied = true
        AccessibilityNotification.Announcement("Diagnostics report copied").post()
    }

    private func regenerate() {
        report = DiagnosticsReport.make(model: model)
        copied = false
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Ring Stats Diagnostics.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(report.utf8).write(to: url, options: .atomic)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
