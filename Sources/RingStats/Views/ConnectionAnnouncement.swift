import RingStatsCore
import SwiftUI

/// What VoiceOver says when something a person asked for on the connection
/// finishes. The result otherwise only replaces text elsewhere in a window.
enum ConnectionAnnouncement {
    /// - Parameter refreshed: Whether new data arrived. A cancelled
    ///   authorization ends with neither an error nor new data, and the person
    ///   who cancelled it needs no answer.
    static func afterReauthorizing(error: String?, refreshed: Bool) -> String? {
        error ?? (refreshed ? "Permissions updated" : nil)
    }

    static func afterDisconnecting(error: String?, provider: String) -> String {
        error ?? "Disconnected from \(provider). The saved authorization is deleted."
    }

    @MainActor static func post(_ text: String?) {
        guard let text else { return }
        AccessibilityNotification.Announcement(text).post()
    }
}

extension AppViewModel {
    /// Reauthorizes because someone asked to, and announces how it ended.
    func reauthorizeAndAnnounce(metrics: Set<Metric>) async {
        let before = lastRefreshOutcome
        await reauthorize(metrics: metrics)
        ConnectionAnnouncement.post(ConnectionAnnouncement.afterReauthorizing(
            error: errorMessage,
            refreshed: lastRefreshOutcome != before
        ))
    }
}
