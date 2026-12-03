import Foundation

/// What the switcher should do in response to one trackpad swipe event.
enum TrackpadSwipeAction: Equatable {
    case ignore
    case openSwitcher
    case step(backward: Bool)
    /// Focus the highlighted window and close the switcher.
    case selectCurrentWindow
    /// Close the switcher without focusing anything.
    case dismissWithoutSelecting
    /// Dismiss the switcher and hand off to macOS Mission Control.
    case openMissionControl
    /// The gesture source went away mid-contact: close the session it opened.
    case cancelOwnedSession
}

/// Everything the routing rules look at, captured at the moment an event arrives.
struct TrackpadSwipeRoutingState: Equatable {
    var isSwitcherEnabled = true
    var isSwipeOpenEnabled = true
    var isSwipeDismissEnabled = true
    var isSwipeEscalateEnabled = true
    /// The frontmost app is on the list of apps the switcher shortcut is ignored in.
    var ignoresFrontmostApp = false
    /// The switcher session that is opening or on screen, if any.
    var currentSession: UUID?
    /// The session opened by a trackpad contact that has not lifted yet.
    var ownedSession: UUID?
    /// The switcher is set to stay open until a window is picked explicitly.
    var staysOpenOnRelease = false
    var isSearchFocused = false
    /// Whether the trackpad contact being released actively stepped through cards.
    var didCycleInContact = false
}

struct TrackpadSwipeRoute: Equatable {
    var action: TrackpadSwipeAction
    /// The contact that opened the session is done with it, whatever the action is.
    var clearsOwnership = false
}

/// Decides what a swipe event means for the switcher. `token` is the session the detector
/// believes it is driving; anything that does not match the current session is stale.
enum TrackpadSwipeRouter {
    static func route(
        _ event: TrackpadSwipeEvent,
        token: UUID?,
        state: TrackpadSwipeRoutingState
    ) -> TrackpadSwipeRoute {
        let drivesCurrentSession = token != nil && token == state.currentSession

        switch event {
        case .open:
            guard state.isSwitcherEnabled, state.isSwipeOpenEnabled,
                  !state.ignoresFrontmostApp, state.currentSession == nil
            else { return TrackpadSwipeRoute(action: .ignore) }
            return TrackpadSwipeRoute(action: .openSwitcher)

        case .cycleForward, .cycleBackward:
            guard state.isSwitcherEnabled, state.isSwipeOpenEnabled, drivesCurrentSession else {
                return TrackpadSwipeRoute(action: .ignore)
            }
            return TrackpadSwipeRoute(action: .step(backward: event == .cycleBackward))

        case .release:
            let ownsThisToken = token != nil && token == state.ownedSession
            if state.didCycleInContact {
                // Sliding across cards and lifting always selects the highlighted window — even in
                // Stay Open mode, with Search focused, or from a fresh contact on an open switcher.
                guard drivesCurrentSession, state.isSwitcherEnabled else {
                    return TrackpadSwipeRoute(action: .ignore, clearsOwnership: ownsThisToken)
                }
                return TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true)
            }
            // Without horizontal stepping, only the contact that opened the session selects on lift.
            guard ownsThisToken else { return TrackpadSwipeRoute(action: .ignore) }
            guard drivesCurrentSession, !state.staysOpenOnRelease, !state.isSearchFocused
            else { return TrackpadSwipeRoute(action: .ignore, clearsOwnership: true) }
            return TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true)

        case .dismiss:
            // Works however the switcher was opened and whether or not it is set to stay open.
            guard state.isSwipeDismissEnabled, drivesCurrentSession else { return TrackpadSwipeRoute(action: .ignore) }
            return TrackpadSwipeRoute(action: .dismissWithoutSelecting, clearsOwnership: true)

        case .escalateToMissionControl:
            // Only escalates when already open via a fresh contact (never the opening contact itself).
            guard state.isSwitcherEnabled,
                  state.isSwipeEscalateEnabled,
                  drivesCurrentSession,
                  state.ownedSession != token
            else { return TrackpadSwipeRoute(action: .ignore) }
            return TrackpadSwipeRoute(action: .openMissionControl, clearsOwnership: true)

        case .cancel:
            guard let ownedSession = state.ownedSession else { return TrackpadSwipeRoute(action: .ignore) }
            guard ownedSession == state.currentSession else {
                return TrackpadSwipeRoute(action: .ignore, clearsOwnership: true)
            }
            return TrackpadSwipeRoute(action: .cancelOwnedSession, clearsOwnership: true)
        }
    }
}
