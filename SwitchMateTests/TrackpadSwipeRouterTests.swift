import Foundation
@testable import SwitchMate
import Testing

struct TrackpadSwipeRouterTests {
    private let session = UUID()
    private let olderSession = UUID()

    private func route(
        _ event: TrackpadSwipeEvent,
        token: UUID? = nil,
        _ configure: (inout TrackpadSwipeRoutingState) -> Void = { _ in }
    ) -> TrackpadSwipeRoute {
        var state = TrackpadSwipeRoutingState()
        configure(&state)
        return TrackpadSwipeRouter.route(event, token: token, state: state)
    }

    private let ignored = TrackpadSwipeRoute(action: .ignore)
    private let ignoredAndDisowned = TrackpadSwipeRoute(action: .ignore, clearsOwnership: true)

    // MARK: Open

    @Test func openStartsASessionWhenTheSwitcherIsClosed() {
        #expect(route(.open) == TrackpadSwipeRoute(action: .openSwitcher))
    }

    @Test func openIsIgnoredWhileASessionIsOpeningOrOpen() {
        #expect(route(.open) { $0.currentSession = session } == ignored)
    }

    @Test func openIsIgnoredWhenTurnedOffOrBlocked() {
        #expect(route(.open) { $0.isSwitcherEnabled = false } == ignored)
        #expect(route(.open) { $0.isSwipeOpenEnabled = false } == ignored)
        #expect(route(.open) { $0.ignoresFrontmostApp = true } == ignored)
    }

    @Test func openDoesNotDependOnTheDismissSetting() {
        #expect(route(.open) { $0.isSwipeDismissEnabled = false } == TrackpadSwipeRoute(action: .openSwitcher))
    }

    // MARK: Cycle

    @Test func cyclingStepsTheCurrentSession() {
        #expect(route(.cycleForward, token: session) { $0.currentSession = session }
            == TrackpadSwipeRoute(action: .step(backward: false)))
        #expect(route(.cycleBackward, token: session) { $0.currentSession = session }
            == TrackpadSwipeRoute(action: .step(backward: true)))
    }

    @Test func cyclingWorksOnASessionTheTrackpadDidNotOpen() {
        let result = route(.cycleForward, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
        }
        #expect(result == TrackpadSwipeRoute(action: .step(backward: false)))
    }

    @Test func staleOrMissingTokensNeverStep() {
        #expect(route(.cycleForward, token: olderSession) { $0.currentSession = session } == ignored)
        #expect(route(.cycleBackward, token: nil) { $0.currentSession = session } == ignored)
        #expect(route(.cycleForward, token: session) { $0.currentSession = nil } == ignored)
        #expect(route(.cycleForward, token: nil) { $0.currentSession = nil } == ignored)
    }

    @Test func cyclingIsIgnoredWhenSwipeNavigationIsTurnedOff() {
        #expect(route(.cycleForward, token: session) {
            $0.currentSession = session
            $0.isSwipeOpenEnabled = false
        } == ignored)
        #expect(route(.cycleForward, token: session) {
            $0.currentSession = session
            $0.isSwitcherEnabled = false
        } == ignored)
    }

    // MARK: Release

    @Test func liftingTheOpeningContactSelectsTheCurrentWindow() {
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
        }
        #expect(result == TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true))
    }

    @Test func releaseOfASessionOpenedAnotherWayIsIgnored() {
        // Keyboard or AppleScript opened it; a trackpad contact merely attached.
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
        }
        #expect(result == ignored)
    }

    @Test func releaseKeepsAStickySwitcherOpenButGivesUpOwnership() {
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = true
        }
        #expect(result == ignoredAndDisowned)
    }

    @Test func releaseDoesNotSelectWhileSearchHasFocus() {
        let focused = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.isSearchFocused = true
        }
        #expect(focused == ignoredAndDisowned)
    }

    @Test func releaseAfterEscapeClosedTheSwitcherSelectsNothing() {
        // Escape won the race: the session the contact opened is already gone.
        let closed = route(.release, token: session) {
            $0.currentSession = nil
            $0.ownedSession = session
        }
        #expect(closed == ignoredAndDisowned)

        // ...or a newer session took its place.
        let replaced = route(.release, token: olderSession) {
            $0.currentSession = session
            $0.ownedSession = olderSession
        }
        #expect(replaced == ignoredAndDisowned)
    }

    @Test func aStaleReleaseLeavesTheNewOwnerAlone() {
        let result = route(.release, token: olderSession) {
            $0.currentSession = session
            $0.ownedSession = session
        }
        #expect(result == ignored)
        #expect(route(.release, token: nil) { $0.ownedSession = session } == ignored)
        #expect(route(.release, token: nil) == ignored)
    }

    @Test func aSecondReleaseOfTheSameContactIsIgnored() {
        // Ownership was cleared by the first release.
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
            $0.staysOpenOnRelease = true
        }
        #expect(result == ignored)
    }

    // MARK: Smart Slide-to-Select in Stay Open Mode

    @Test func stayOpenFlickUpAndLiftWithoutSlideStaysOpen() {
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = false
        }
        #expect(result == ignoredAndDisowned)
    }

    @Test func stayOpenSwipeUpAndSlideThenLiftSelectsCurrentWindow() {
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = true
        }
        #expect(result == TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true))

        // Even with Search focused (e.g. sliding across filtered results), lifting selects.
        let withSearchFocused = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = true
            $0.isSearchFocused = true
            $0.didCycleInContact = true
        }
        #expect(withSearchFocused == TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true))
    }

    @Test func alreadyOpenSwitcherFreshSlideThenLiftSelectsCurrentWindow() {
        // Opened via keyboard, mouse, or previous stay-open flick (`ownedSession == nil`).
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = true
        }
        #expect(result == TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true))

        // Also selects when Search has focus on an already-open switcher.
        let withSearchFocused = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
            $0.staysOpenOnRelease = true
            $0.isSearchFocused = true
            $0.didCycleInContact = true
        }
        #expect(withSearchFocused == TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true))
    }

    @Test func alreadyOpenSwitcherFreshTouchAndLiftWithoutSlidingStaysOpen() {
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = false
        }
        #expect(result == ignored)
    }

    @Test func stayOpenSwipeUpAndSlideThenSwipeDownDismissesAndSubsequentLiftIsIgnored() {
        let dismissResult = route(.dismiss, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = true
        }
        #expect(dismissResult == dismissed)

        // Once dismissed, the session is closed; any late release selects nothing.
        let lateRelease = route(.release, token: session) {
            $0.currentSession = nil
            $0.ownedSession = nil
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = true
        }
        #expect(lateRelease == ignored)
    }

    @Test func staleDidCycleReleaseNeverAffectsANewerSessionOrOwner() {
        let stale = route(.release, token: olderSession) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = true
        }
        #expect(stale == ignored)

        let ownedStale = route(.release, token: olderSession) {
            $0.currentSession = session
            $0.ownedSession = olderSession
            $0.staysOpenOnRelease = true
            $0.didCycleInContact = true
        }
        #expect(ownedStale == ignoredAndDisowned)
    }

    @Test func alreadyOpenSwitcherFreshSwipeUpEscalatesToMissionControl() {
        let result = route(.escalateToMissionControl, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
            $0.staysOpenOnRelease = true
            $0.isSwipeEscalateEnabled = true
        }
        #expect(result == TrackpadSwipeRoute(action: .openMissionControl, clearsOwnership: true))
    }

    @Test func classicModeFlickUpAndLiftWithoutSlideStillSelects() {
        let result = route(.release, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
            $0.staysOpenOnRelease = false
            $0.didCycleInContact = false
        }
        #expect(result == TrackpadSwipeRoute(action: .selectCurrentWindow, clearsOwnership: true))
    }

    // MARK: Dismiss

    private let dismissed = TrackpadSwipeRoute(action: .dismissWithoutSelecting, clearsOwnership: true)

    @Test func dismissClosesTheCurrentSessionWithoutSelecting() {
        let result = route(.dismiss, token: session) {
            $0.currentSession = session
            $0.ownedSession = session
        }
        #expect(result == dismissed)
        #expect(result.action != .selectCurrentWindow)
    }

    @Test func dismissWorksHoweverTheSwitcherWasOpened() {
        #expect(route(.dismiss, token: session) {
            $0.currentSession = session
            $0.ownedSession = nil
        } == dismissed)
    }

    @Test func dismissWorksOnAStickySwitcherAndWhileSearchHasFocus() {
        #expect(route(.dismiss, token: session) {
            $0.currentSession = session
            $0.staysOpenOnRelease = true
        } == dismissed)
        #expect(route(.dismiss, token: session) {
            $0.currentSession = session
            $0.isSearchFocused = true
        } == dismissed)
    }

    @Test func dismissWorksWithSwipeToOpenTurnedOff() {
        #expect(route(.dismiss, token: session) {
            $0.currentSession = session
            $0.isSwipeOpenEnabled = false
        } == dismissed)
    }

    @Test func dismissIsIgnoredWhenTurnedOff() {
        #expect(route(.dismiss, token: session) {
            $0.currentSession = session
            $0.isSwipeDismissEnabled = false
        } == ignored)
    }

    @Test func aStaleDismissNeverClosesANewerSession() {
        #expect(route(.dismiss, token: olderSession) {
            $0.currentSession = session
            $0.ownedSession = session
        } == ignored)
        #expect(route(.dismiss, token: nil) { $0.currentSession = session } == ignored)
        #expect(route(.dismiss, token: session) { $0.currentSession = nil } == ignored)
    }

    // MARK: Cancel

    @Test func cancelClosesTheSessionTheLostContactOpened() {
        let result = route(.cancel) {
            $0.currentSession = session
            $0.ownedSession = session
        }
        #expect(result == TrackpadSwipeRoute(action: .cancelOwnedSession, clearsOwnership: true))
    }

    @Test func cancelLeavesSessionsItDoesNotOwnAlone() {
        #expect(route(.cancel) { $0.currentSession = session } == ignored)
        #expect(route(.cancel) == ignored)

        let replaced = route(.cancel) {
            $0.currentSession = session
            $0.ownedSession = olderSession
        }
        #expect(replaced == ignoredAndDisowned)

        let alreadyClosed = route(.cancel) { $0.ownedSession = session }
        #expect(alreadyClosed == ignoredAndDisowned)
    }
}
