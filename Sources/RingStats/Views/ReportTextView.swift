import AppKit
import SwiftUI

/// Read-only text that scrolls. A SwiftUI `ScrollView` of `Text` cannot take
/// keyboard focus, so without a pointer most of a long report was out of
/// reach. A native text view scrolls from the keyboard, and VoiceOver can
/// read it line by line.
///
/// With macOS Keyboard navigation on, the text view is the Tab stop. With it
/// off, `KeyboardReachable` makes its container one, like the app's other controls;
/// on macOS 15, Tab passed over the button before a native view.
struct ReportTextView: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let scroller: ReportScroller
    /// Whether keyboard focus is on the text, so its container draws the ring.
    @Binding var keyboardFocused: Bool

    func makeNSView(context: Context) -> NSScrollView {
        let textView = ReadOnlyTextView(frame: .zero)
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 5, height: 10)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.setAccessibilityLabel("Diagnostics report")

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.documentView = textView
        scroller.textView = textView
        update(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? ReadOnlyTextView else { return }
        update(textView)
    }

    private func update(_ textView: ReadOnlyTextView) {
        let focused = $keyboardFocused
        textView.onKeyboardFocus = { focused.wrappedValue = $0 }
        if textView.string != text { textView.string = text }
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        if textView.font != font { textView.font = font }
        textView.textColor = NSColor(Palette.ink)
    }
}

/// Scrolls the report for the keys its SwiftUI container receives.
@MainActor
final class ReportScroller {
    weak var textView: NSTextView?

    static let keys: Set<KeyEquivalent> = [.upArrow, .downArrow, .pageUp, .pageDown, .home, .end]

    func handle(_ key: KeyEquivalent) -> KeyPress.Result {
        guard let textView else { return .ignored }
        switch key {
        case .upArrow: textView.scrollLineUp(nil)
        case .downArrow: textView.scrollLineDown(nil)
        case .pageUp: textView.scrollPageUp(nil)
        case .pageDown: textView.scrollPageDown(nil)
        case .home: textView.scrollToBeginningOfDocument(nil)
        case .end: textView.scrollToEndOfDocument(nil)
        default: return .ignored
        }
        return .handled
    }
}

/// A text view that passes on the keys a read-only text has no use for.
final class ReadOnlyTextView: NSTextView {
    var onKeyboardFocus: (Bool) -> Void = { _ in }

    override var canBecomeKeyView: Bool {
        NSApplication.shared.isFullKeyboardAccessEnabled && super.canBecomeKeyView
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            report(!MenuPopoverView.focusCameFromPointer(NSApp.currentEvent?.type))
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { report(false) }
        return resigned
    }

    /// Focus can move while SwiftUI is updating, when its state must not
    /// change.
    private func report(_ focused: Bool) {
        DispatchQueue.main.async { [weak self] in self?.onKeyboardFocus(focused) }
    }

    // There is no insertion point to move, so the arrows scroll.
    override func moveUp(_ sender: Any?) { scrollLineUp(sender) }
    override func moveDown(_ sender: Any?) { scrollLineDown(sender) }

    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }

    /// Escape closes the window, as it does from every other control.
    override func cancelOperation(_ sender: Any?) { window?.cancelOperation(sender) }
}
