import SwiftUI

/// A running "Search everywhere" registered by the screen that shows it.
struct SearchLeaveGuard {
    /// The tab the search is on screen in.
    let tabID: WorkspaceTab.ID
    /// Stop: cancel the search.
    let stop: () -> Void
    /// Continue: the search runs on in the background and won't ask again.
    let keepRunning: () -> Void
}

/// What leaving would do once the user answers.
struct PendingLeave {
    let action: () -> Void
}

/// Leaving a running "Search everywhere".
extension AppState {
    /// True when the caller has to stop here: the question is up and `retry` runs after the answer.
    func askBeforeLeavingSearch(tab: WorkspaceTab.ID? = nil, _ retry: @escaping () -> Void) -> Bool {
        guard !isLeaveApproved, pendingLeave == nil, let guarded = searchLeaveGuard, guarded.tabID == (tab ?? activeTabID) else { return false }
        pendingLeave = PendingLeave(action: retry)
        return true
    }

    /// The answer: stop the search or let it run on, then leave.
    func answerLeave(stopSearch: Bool) {
        guard let pending = pendingLeave else { return }
        pendingLeave = nil
        if let guarded = searchLeaveGuard {
            if stopSearch { guarded.stop() } else { guarded.keepRunning() }
        }
        searchLeaveGuard = nil
        isLeaveApproved = true
        pending.action()
        isLeaveApproved = false
    }
}

private struct WorkspaceTabIDKey: EnvironmentKey {
    static let defaultValue: WorkspaceTab.ID? = nil
}

extension EnvironmentValues {
    /// The tab a screen is drawn in (every open tab stays alive in the background).
    var workspaceTabID: WorkspaceTab.ID? {
        get { self[WorkspaceTabIDKey.self] }
        set { self[WorkspaceTabIDKey.self] = newValue }
    }
}
