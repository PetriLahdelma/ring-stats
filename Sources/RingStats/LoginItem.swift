import AppKit
import ServiceManagement
import SwiftUI

/// Whether macOS opens Ring Stats when the user logs in.
enum LoginItemStatus: Equatable {
    case off
    case on
    /// Registered, but the user has turned it off in System Settings, which
    /// only they can undo.
    case needsApproval
}

/// The macOS login item for this app. Tests supply a fake, so they never
/// change the Mac they run on.
@MainActor
protocol LoginItemServicing {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    func openSystemSettings()
}

struct SystemLoginItem: LoginItemServicing {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        // macOS also reports an app that was never registered as not found.
        case .notRegistered, .notFound: .off
        @unknown default: .off
        }
    }

    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// The state behind the "Open at login" switch. macOS owns the setting, and
/// the user can change it in System Settings, so nothing is stored here: the
/// switch always shows what macOS reports.
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var status: LoginItemStatus
    /// Whether macOS refused the last change.
    @Published private(set) var changeFailed = false

    private let service: any LoginItemServicing

    init(service: any LoginItemServicing = SystemLoginItem()) {
        self.service = service
        status = service.status
    }

    func refresh() {
        let current = service.status
        guard current != status else { return }
        status = current
        changeFailed = false
    }

    func setEnabled(_ enabled: Bool) {
        // A thrown error says less than the status macOS reports afterwards:
        // registering an app the user has turned off throws, but what they
        // need to hear is where to allow it.
        if enabled {
            try? service.register()
        } else {
            try? service.unregister()
        }
        status = service.status
        changeFailed = enabled ? status == .off : status == .on
        if enabled, status == .needsApproval {
            service.openSystemSettings()
        }
    }

    var caption: String {
        if status == .needsApproval {
            return "Turned off in macOS. Allow Ring Stats in System Settings, General, Login Items."
        }
        if changeFailed {
            return "macOS did not accept the change. Use System Settings, General, Login Items."
        }
        return "Notifications and background updates work only while Ring Stats is open."
    }

    var needsAttention: Bool { status == .needsApproval || changeFailed }
}

/// The "Open at login" switch, in Appearance and on the last setup step.
struct LoginItemRow: View {
    @StateObject private var item: LoginItem

    init(item: @autoclosure @escaping () -> LoginItem = LoginItem()) {
        _item = StateObject(wrappedValue: item())
    }

    private var isOn: Binding<Bool> {
        Binding(get: { item.status == .on }, set: { item.setEnabled($0) })
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Open at login")
                    .scaledFont(.headline)
                // Two lines are always reserved, so a longer message never
                // changes the window's height.
                Text(item.caption)
                    .scaledFont(.caption)
                    .foregroundStyle(item.needsAttention ? Palette.alertText : Palette.secondaryInk)
                    .lineLimit(2, reservesSpace: true)
            }
            Spacer(minLength: 0)
            Toggle("Open at login", isOn: isOn)
                .keyboardToggle(isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(Palette.signalBlue)
                .accessibilityHint(item.caption)
        }
        // The switch turns itself back off; say why.
        .onChange(of: item.caption) { _, caption in
            if item.needsAttention { AccessibilityNotification.Announcement(caption).post() }
        }
        // The user may have changed the setting in System Settings since.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            item.refresh()
        }
    }
}
