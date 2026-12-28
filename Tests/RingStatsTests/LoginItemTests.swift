import Foundation
import Testing
@testable import RingStats

/// The "Open at login" switch follows what macOS reports.
@MainActor
struct LoginItemTests {
    @MainActor
    private final class FakeService: LoginItemServicing {
        struct Refused: Error {}

        var status: LoginItemStatus
        /// The status after a change; nil means macOS refuses it.
        var statusAfterChange: LoginItemStatus?
        private(set) var openedSettings = 0

        init(status: LoginItemStatus, statusAfterChange: LoginItemStatus?) {
            self.status = status
            self.statusAfterChange = statusAfterChange
        }

        private func change() throws {
            guard let statusAfterChange else { throw Refused() }
            status = statusAfterChange
        }

        func register() throws { try change() }
        func unregister() throws { try change() }
        func openSystemSettings() { openedSettings += 1 }
    }

    @Test func turningItOnRegistersTheApp() {
        let service = FakeService(status: .off, statusAfterChange: .on)
        let item = LoginItem(service: service)
        #expect(item.status == .off)
        item.setEnabled(true)
        #expect(item.status == .on)
        #expect(!item.needsAttention)
        #expect(service.openedSettings == 0)
    }

    @Test func turningItOffUnregistersTheApp() {
        let item = LoginItem(service: FakeService(status: .on, statusAfterChange: .off))
        item.setEnabled(false)
        #expect(item.status == .off)
        #expect(!item.needsAttention)
    }

    @Test func anItemTurnedOffInMacOSSendsTheUserToSystemSettings() {
        let service = FakeService(status: .needsApproval, statusAfterChange: nil)
        let item = LoginItem(service: service)
        item.setEnabled(true)
        #expect(item.status == .needsApproval)
        #expect(item.needsAttention)
        #expect(item.caption.contains("System Settings"))
        #expect(service.openedSettings == 1)
    }

    @Test func aRefusedChangeIsReportedAndTheSwitchStaysPut() {
        let item = LoginItem(service: FakeService(status: .off, statusAfterChange: nil))
        item.setEnabled(true)
        #expect(item.status == .off)
        #expect(item.changeFailed)
        #expect(item.needsAttention)
    }

    @Test func aChangeMadeInSystemSettingsShowsAfterRefresh() {
        let service = FakeService(status: .on, statusAfterChange: nil)
        let item = LoginItem(service: service)
        service.status = .off
        item.refresh()
        #expect(item.status == .off)
    }
}
