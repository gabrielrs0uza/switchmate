import CoreGraphics
import Foundation
@testable import SwitchMate
import Testing

/// Touches spaced along X, all at the same height. Y grows upward, so a larger `y` is a swipe up.
private func fingers(
    _ count: Int,
    x: CGFloat = 0.2,
    y: CGFloat = 0.5,
    spacing: CGFloat = 0.1,
    firstID: Int = 0
) -> [SwipeTouch] {
    (0 ..< count).map { SwipeTouch(id: firstID + $0, position: CGPoint(x: x + CGFloat($0) * spacing, y: y)) }
}

/// Three touches with individual positions.
private func touches(_ points: [(x: CGFloat, y: CGFloat)]) -> [SwipeTouch] {
    points.enumerated().map { SwipeTouch(id: $0.offset, position: CGPoint(x: $0.element.x, y: $0.element.y)) }
}

/// Feeds frames to a detector the way the touch tap does, with a clock and a switcher session.
private struct Rig {
    var detector = TrackpadSwipeDetector()
    var configuration = TrackpadSwipeConfiguration()
    var phase: TrackpadSwipeSessionPhase = .closed
    private(set) var time: TimeInterval = 0

    init(
        fingers: Int = 3,
        horizontal: Bool = false,
        sensitivity: CGFloat = 1,
        opensSwitcher: Bool = true,
        dismissesSwitcher: Bool = true,
        escalatesToMissionControl: Bool = false
    ) {
        configuration = TrackpadSwipeConfiguration(
            fingers: fingers,
            horizontal: horizontal,
            sensitivity: sensitivity,
            opensSwitcher: opensSwitcher,
            dismissesSwitcher: dismissesSwitcher,
            escalatesToMissionControl: escalatesToMissionControl
        )
    }

    @discardableResult
    mutating func send(_ touches: [SwipeTouch], after delay: TimeInterval = 0.01) -> [TrackpadSwipeEvent] {
        time += delay
        return detector.handle(touches, at: time, phase: phase, configuration: configuration)
    }

    /// Opens with a swipe (right when horizontal, up otherwise), lets the switcher start a session
    /// and feeds the frame on which the detector learns about it. Fingers end at x 0.25 / y 0.5
    /// when horizontal and at x 0.2 / y 0.55 otherwise.
    @discardableResult
    mutating func openBySwipe() -> UUID {
        let count = configuration.fingers
        let start = fingers(count, x: 0.2, y: 0.5)
        let end = configuration.horizontal ? fingers(count, x: 0.25, y: 0.5) : fingers(count, x: 0.2, y: 0.55)
        send(start)
        #expect(send(end) == [.open])
        let token = UUID()
        phase = .opening(token)
        #expect(send(end) == [])
        phase = .open(token)
        return token
    }

    /// Simulates a switcher that was opened some other way (keyboard) and is on screen.
    @discardableResult
    mutating func openElsewhere() -> UUID {
        let token = UUID()
        phase = .open(token)
        return token
    }
}

// MARK: - Opening

struct TrackpadSwipeOpenTests {
    @Test func horizontalSwipeOpensInEitherDirection() {
        var right = Rig(horizontal: true)
        right.send(fingers(3, x: 0.2))
        #expect(right.send(fingers(3, x: 0.25)) == [.open])
        #expect(right.detector.isSwitching)

        var left = Rig(horizontal: true)
        left.send(fingers(3, x: 0.4))
        #expect(left.send(fingers(3, x: 0.35)) == [.open])
    }

    @Test func openCarriesNoSessionToken() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])
        #expect(rig.detector.eventToken == nil)
    }

    @Test func firstFrameOnlyRecordsStartPositions() {
        var rig = Rig(horizontal: true)
        #expect(rig.send(fingers(3, x: 0.9)) == [])
        #expect(!rig.detector.isSwitching)
    }

    @Test func shortSwipeDoesNotOpen() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.21)) == [])
    }

    @Test func verticalSwipeUpOpensOnlyWhenConfiguredVertical() {
        var horizontal = Rig(horizontal: true)
        horizontal.send(fingers(3, y: 0.2))
        #expect(horizontal.send(fingers(3, y: 0.26)) == [])

        var vertical = Rig(horizontal: false)
        vertical.send(fingers(3, y: 0.2))
        #expect(vertical.send(fingers(3, y: 0.26)) == [.open])
    }

    @Test func horizontalSwipeDoesNotOpenWhenConfiguredVertical() {
        var rig = Rig(horizontal: false)
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.26)) == [])
        #expect(!rig.detector.isSwitching)
    }

    @Test func verticalSwipeDownNeverOpens() {
        var rig = Rig(horizontal: false)
        rig.send(fingers(3, y: 0.5))
        #expect(rig.send(fingers(3, y: 0.44)) == [])
        #expect(!rig.detector.isSwitching)

        // Changing direction within the same contact must not open either.
        #expect(rig.send(fingers(3, y: 0.6)) == [])
        #expect(rig.send(fingers(3, y: 0.7)) == [])

        rig.send([])
        rig.send(fingers(3, y: 0.5))
        #expect(rig.send(fingers(3, y: 0.56)) == [.open])
    }

    @Test func fastLongSwipeDownWhileClosedNeverOpensOrDismisses() {
        var rig = Rig(horizontal: false)
        rig.send(fingers(3, y: 0.8))
        var events: [TrackpadSwipeEvent] = []
        for step in 1 ... 6 {
            events += rig.send(fingers(3, y: 0.8 - 0.1 * CGFloat(step)))
        }
        events += rig.send([])
        #expect(events == [])
    }

    @Test func wrongFingerCountDoesNotOpen() {
        var four = Rig(fingers: 4, horizontal: true)
        four.send(fingers(3, x: 0.2))
        #expect(four.send(fingers(3, x: 0.3)) == [])

        var three = Rig(fingers: 3, horizontal: true)
        three.send(fingers(2, x: 0.2))
        #expect(three.send(fingers(2, x: 0.3)) == [])
    }

    @Test func fourFingersOpenWhenConfigured() {
        var horizontal = Rig(fingers: 4, horizontal: true)
        horizontal.send(fingers(4, x: 0.2))
        #expect(horizontal.send(fingers(4, x: 0.25)) == [.open])

        var vertical = Rig(fingers: 4, horizontal: false)
        vertical.send(fingers(4, y: 0.5))
        #expect(vertical.send(fingers(4, y: 0.55)) == [.open])
    }

    @Test func pinchDoesNotOpen() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2, spacing: 0.2))
        let pinched = touches([(0.26, 0.5), (0.4, 0.5), (0.54, 0.5)])
        #expect(rig.send(pinched) == [])
        #expect(!rig.detector.isSwitching)
    }

    @Test func extraFingerSpendsTheGestureUntilFingersAreLifted() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(4, x: 0.2))
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.3)) == [])

        rig.send([])
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])
    }

    @Test func offAxisTravelSpendsTheGestureUntilFingersAreLifted() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2, y: 0.2))
        #expect(rig.send(fingers(3, x: 0.2, y: 0.4)) == [])
        #expect(rig.send(fingers(3, x: 0.4, y: 0.4)) == [])

        rig.send([])
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])
    }

    @Test func fingersArrivingOneByOneStillOpen() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(1, x: 0.2))
        rig.send(fingers(2, x: 0.2))
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])
    }

    @Test func diagonalSwipeDoesNotOpen() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2, y: 0.2))
        #expect(rig.send(fingers(3, x: 0.26, y: 0.26)) == [])
        #expect(!rig.detector.isSwitching)
    }

    @Test func moderatelyDiagonalSwipeOpensOnceItStraightensOut() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2, y: 0.2))
        rig.send(fingers(3, x: 0.26, y: 0.26))
        #expect(rig.send(fingers(3, x: 0.4, y: 0.26)) == [.open])
    }

    @Test func replacedTouchIdentitiesDoNotOpenFromTheJump() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2))
        // The trackpad renumbers the touches; the apparent jump is not travel.
        #expect(rig.send(fingers(3, x: 0.5, firstID: 10)) == [])
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(3, x: 0.55, firstID: 10)) == [.open])
    }

    @Test func nothingOpensWhenOpeningIsTurnedOff() {
        var horizontal = Rig(horizontal: true, opensSwitcher: false)
        horizontal.send(fingers(3, x: 0.2))
        #expect(horizontal.send(fingers(3, x: 0.3)) == [])

        var vertical = Rig(horizontal: false, opensSwitcher: false)
        vertical.send(fingers(3, y: 0.4))
        #expect(vertical.send(fingers(3, y: 0.5)) == [])
        #expect(!vertical.detector.isSwitching)
    }
}

// MARK: - Sessions

struct TrackpadSwipeSessionTests {
    @Test func phaseExposesItsSessionToken() {
        let token = UUID()
        #expect(TrackpadSwipeSessionPhase.closed.token == nil)
        #expect(TrackpadSwipeSessionPhase.opening(token).token == token)
        #expect(TrackpadSwipeSessionPhase.open(token).token == token)
    }

    @Test func liftingTheOpeningContactReleasesItsSessionOnce() {
        var rig = Rig(horizontal: true)
        let token = rig.openBySwipe()

        #expect(rig.send([]) == [.release])
        #expect(rig.detector.eventToken == token)
        #expect(!rig.detector.isSwitching)

        #expect(rig.send([]) == [])
        #expect(rig.detector.eventToken == nil)
    }

    @Test func releaseWorksWhileTheSwitcherIsStillOpening() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])
        let token = UUID()
        rig.phase = .opening(token)

        // The very first frame after `.open` is already the lift.
        #expect(rig.send([]) == [.release])
        #expect(rig.detector.eventToken == token)
    }

    @Test func liftingOneFingerReleasesOnceAndDoesNotReopen() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()

        #expect(rig.send(fingers(2, x: 0.25)) == [.release])
        rig.phase = .closed
        #expect(rig.send(fingers(2, x: 0.4)) == [])
        #expect(rig.send(fingers(3, x: 0.4)) == [])
        #expect(rig.send(fingers(3, x: 0.5)) == [])
    }

    @Test func refusedOpenEndsTheContactSilently() {
        var rig = Rig(horizontal: true)
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])

        // No session was started (switcher disabled for the frontmost app, another opener won...).
        #expect(rig.send(fingers(3, x: 0.3)) == [])
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(3, x: 0.5)) == [])
        #expect(rig.send([]) == [])
        #expect(rig.detector.eventToken == nil)

        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [.open])
    }

    @Test func sessionClosedElsewhereEndsTheContactWithoutRelease() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()

        // Escape, a click or a selection closed the switcher while the fingers are still down.
        rig.phase = .closed
        #expect(rig.send(fingers(3, x: 0.5)) == [])
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(3, x: 0.7)) == [])
        #expect(rig.send([]) == [])
    }

    @Test func aNewerSessionIsNeverDrivenByAnOlderContact() {
        var rig = Rig(horizontal: false)
        rig.openBySwipe()

        // The old session ended and the keyboard opened a new one under the same fingers.
        rig.openElsewhere()
        var events: [TrackpadSwipeEvent] = []
        events += rig.send(fingers(3, y: 0.75))
        events += rig.send(fingers(3, y: 0.3))
        events += rig.send([])
        #expect(events == [])
        #expect(rig.detector.eventToken == nil)
    }

    @Test func aContactOnAnOpenSwitcherReleasesOnlyIfItStepped() {
        var stepped = Rig(horizontal: false)
        let steppedToken = stepped.openElsewhere()

        #expect(stepped.send(fingers(3, x: 0.3)) == [])
        #expect(stepped.detector.isSwitching)
        #expect(stepped.send(fingers(3, x: 0.36)) == [.cycleForward])
        #expect(stepped.detector.eventToken == steppedToken)
        #expect(stepped.detector.eventDidCycle)

        #expect(stepped.send([]) == [.release])
        #expect(stepped.detector.eventToken == steppedToken)
        #expect(stepped.detector.eventDidCycle)
        #expect(!stepped.detector.isSwitching)

        var untouched = Rig(horizontal: false)
        untouched.openElsewhere()

        #expect(untouched.send(fingers(3, x: 0.3)) == [])
        #expect(untouched.detector.isSwitching)
        #expect(untouched.send([]) == [])
        #expect(untouched.detector.eventToken == nil)
        #expect(!untouched.detector.eventDidCycle)
        #expect(!untouched.detector.isSwitching)
    }

    @Test func openingContactTracksWhetherItCycledBeforeRelease() {
        var quickFlick = Rig(horizontal: false)
        let quickToken = quickFlick.openBySwipe()

        #expect(quickFlick.send([]) == [.release])
        #expect(quickFlick.detector.eventToken == quickToken)
        #expect(!quickFlick.detector.eventDidCycle)

        var openAndSlide = Rig(horizontal: false)
        let slideToken = openAndSlide.openBySwipe()

        #expect(openAndSlide.send(fingers(3, x: 0.27, y: 0.55)) == [.cycleForward])
        #expect(openAndSlide.detector.eventDidCycle)
        #expect(openAndSlide.send(fingers(3, x: 0.195, y: 0.55)) == [.cycleBackward])
        #expect(openAndSlide.send([]) == [.release])
        #expect(openAndSlide.detector.eventToken == slideToken)
        #expect(openAndSlide.detector.eventDidCycle)
    }

    @Test func freshContactSlideThenSwipeDownDismissesAndDoesNotReleaseOnLift() {
        var rig = Rig(horizontal: false)
        let token = rig.openElsewhere()

        #expect(rig.send(fingers(3, x: 0.3, y: 0.6)) == [])
        #expect(rig.send(fingers(3, x: 0.36, y: 0.6), after: 0.03) == [.cycleForward])
        #expect(rig.detector.eventDidCycle)

        #expect(rig.send(fingers(3, x: 0.36, y: 0.48), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
        #expect(!rig.detector.eventDidCycle)

        // Lifting after dismiss must stay silent (never emit `.release`).
        #expect(rig.send([]) == [])
        #expect(rig.detector.eventToken == nil)
        #expect(!rig.detector.eventDidCycle)
    }

    @Test func freshContactMidSlideUpwardDriftDoesNotEscalateWhileCleanSwipeUpEscalates() {
        var sliding = Rig(horizontal: false, escalatesToMissionControl: true)
        let token = sliding.openElsewhere()

        #expect(sliding.send(fingers(3, x: 0.3, y: 0.3)) == [])
        #expect(sliding.send(fingers(3, x: 0.36, y: 0.3), after: 0.03) == [.cycleForward])
        #expect(sliding.send(fingers(3, x: 0.36, y: 0.45), after: 0.04) == [])
        #expect(sliding.send([]) == [.release])
        #expect(sliding.detector.eventToken == token)
        #expect(sliding.detector.eventDidCycle)

        var cleanEscalate = Rig(horizontal: false, escalatesToMissionControl: true)
        let escalateToken = cleanEscalate.openElsewhere()

        #expect(cleanEscalate.send(fingers(3, x: 0.3, y: 0.3)) == [])
        #expect(cleanEscalate.send(fingers(3, x: 0.3, y: 0.42), after: 0.05) == [.escalateToMissionControl])
        #expect(cleanEscalate.detector.eventToken == escalateToken)
        #expect(!cleanEscalate.detector.eventDidCycle)
        #expect(cleanEscalate.send([]) == [])
    }

    @Test func aContactCanAttachWhileTheSwitcherIsStillOpening() {
        var rig = Rig(horizontal: true)
        let token = UUID()
        rig.phase = .opening(token)

        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.26)) == [.cycleForward])
        #expect(rig.detector.eventToken == token)
    }

    @Test func resetReportsWhetherAnOpenedSessionWasAbandoned() {
        var idle = Rig()
        #expect(idle.detector.reset() == false)

        var opener = Rig()
        opener.openBySwipe()
        #expect(opener.detector.reset() == true)
        #expect(!opener.detector.isSwitching)
        #expect(opener.detector.reset() == false)

        var attached = Rig()
        attached.openElsewhere()
        attached.send(fingers(3))
        #expect(attached.detector.isSwitching)
        #expect(attached.detector.reset() == false)
        #expect(!attached.detector.isSwitching)
    }

    @Test func resetForgetsTheContactSoTheSameFingersCanStartOver() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()
        rig.detector.reset()
        rig.phase = .closed

        rig.send(fingers(3, x: 0.25))
        #expect(rig.send(fingers(3, x: 0.3)) == [.open])
    }
}

// MARK: - Cycling

struct TrackpadSwipeCycleTests {
    @Test func movingWhileOpenCyclesSelection() {
        var rig = Rig(horizontal: true)
        let token = rig.openBySwipe()

        #expect(rig.send(fingers(3, x: 0.3)) == [])
        #expect(rig.send(fingers(3, x: 0.36)) == [.cycleForward, .cycleForward])
        #expect(rig.send(fingers(3, x: 0.42)) == [.cycleForward])
        #expect(rig.detector.eventToken == token)
        #expect(rig.send(fingers(3, x: 0.47)) == [.cycleForward])
        #expect(rig.send(fingers(3, x: 0.41)) == [.cycleBackward])
        #expect(rig.detector.eventToken == token)
    }

    @Test func equalStepsPreserveRemainderAcrossFrames() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()

        #expect(rig.send(fingers(3, x: 0.30)) == [])
        #expect(rig.send(fingers(3, x: 0.31)) == [.cycleForward])
        #expect(rig.send(fingers(3, x: 0.359)) == [])
        #expect(rig.send(fingers(3, x: 0.36)) == [.cycleForward])
    }

    @Test func predominantlyVerticalFrameDoesNotCycle() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()
        #expect(rig.send(fingers(3, x: 0.35, y: 0.68)) == [])
    }

    @Test func fingersMovingApartDoNotCycle() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()
        // Fingers start at x 0.25, 0.35 and 0.45.
        let spread = touches([(0.05, 0.5), (0.35, 0.5), (0.95, 0.5)])
        #expect(rig.send(spread) == [])
    }

    @Test func replacedTouchIdentitiesRebaseInsteadOfCycling() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()

        #expect(rig.send(fingers(3, x: 0.6, firstID: 10)) == [])
        #expect(rig.send(fingers(3, x: 0.65, firstID: 10)) == [])
        #expect(rig.send(fingers(3, x: 0.66, firstID: 10)) == [.cycleForward])
    }

    @Test func verticalOpenerCyclesRightAndLeftWhileHeld() {
        var rig = Rig(horizontal: false)
        let token = rig.openBySwipe()

        #expect(rig.send(fingers(3, x: 0.21, y: 0.7)) == [])
        #expect(rig.send(fingers(3, x: 0.27, y: 0.71)) == [.cycleForward])
        #expect(rig.detector.eventToken == token)
        #expect(rig.send(fingers(3, x: 0.205, y: 0.71)) == [.cycleBackward])
    }

    @Test func horizontalStepBackIsImmediate() {
        var rig = Rig(horizontal: true)
        rig.openBySwipe()
        #expect(rig.send(fingers(3, x: 0.31)) == [.cycleForward])
        #expect(rig.send(fingers(3, x: 0.25)) == [.cycleBackward])
    }

    @Test func unevenDownwardMovementOnAttachedContactNeverCycles() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5))

        // Two fingers travel far, one lags: so the downward stroke cannot dismiss.
        let uneven = touches([(0.2, 0.3), (0.3, 0.3), (0.4, 0.42)])
        #expect(rig.send(uneven, after: 0.05) == [])
        #expect(rig.send([]) == [])
        #expect(rig.detector.eventToken == nil)
    }

    @Test func unevenDownwardMovementOnOpeningContactOnlyReleases() {
        var rig = Rig(horizontal: false)
        let token = rig.openBySwipe()

        // Fingers are at y 0.55 after opening.
        let uneven = touches([(0.2, 0.35), (0.3, 0.35), (0.4, 0.47)])
        #expect(rig.send(uneven, after: 0.05) == [])
        #expect(rig.send([]) == [.release])
        #expect(rig.detector.eventToken == token)
    }

    @Test func threeFingersDoNotCycleWhenFourAreConfigured() {
        var rig = Rig(fingers: 4, horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, x: 0.3))
        #expect(rig.send(fingers(3, x: 0.6)) == [])
        #expect(rig.send(fingers(3, x: 0.8)) == [])
    }

    @Test func fingersLandingOneByOneOnAnOpenSwitcherStillCycle() {
        var rig = Rig(fingers: 4, horizontal: false)
        let token = rig.openElsewhere()

        rig.send(fingers(3, x: 0.3))
        #expect(rig.send(fingers(4, x: 0.3)) == [])
        #expect(rig.send(fingers(4, x: 0.3)) == [])
        #expect(rig.send(fingers(4, x: 0.36)) == [.cycleForward])
        #expect(rig.detector.eventToken == token)
    }

    @Test func cyclingIsOffWhenOpeningIsTurnedOff() {
        var rig = Rig(horizontal: false, opensSwitcher: false)
        rig.openElsewhere()
        rig.send(fingers(3, x: 0.3))
        #expect(rig.send(fingers(3, x: 0.6)) == [])
        #expect(rig.send([]) == [])
    }
}

// MARK: - Swipe down to dismiss

struct TrackpadSwipeDismissTests {
    @Test func fastThreeFingerSwipeDownDismissesAnOpenSwitcher() {
        var rig = Rig(horizontal: false)
        let token = rig.openElsewhere()

        #expect(rig.send(fingers(3, y: 0.5), after: 0) == [])
        #expect(rig.send(fingers(3, y: 0.45), after: 0.05) == [])
        #expect(rig.send(fingers(3, x: 0.26, y: 0.38), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
        #expect(!rig.detector.isSwitching)
    }

    @Test func theRestOfADismissingContactIsIgnored() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6))
        #expect(rig.send(fingers(3, y: 0.48), after: 0.05) == [.dismiss])
        rig.phase = .closed

        // The fingers keep moving after the switcher is gone: nothing reopens or steps.
        var events: [TrackpadSwipeEvent] = []
        events += rig.send(fingers(3, y: 0.3))
        events += rig.send(fingers(3, y: 0.7))
        events += rig.send(fingers(3, y: 0.9))
        events += rig.send([])
        #expect(events == [])

        // A fresh contact works normally again.
        rig.send(fingers(3, y: 0.5))
        #expect(rig.send(fingers(3, y: 0.56)) == [.open])
    }

    @Test func dismissWorksWhileTheSwitcherIsStillOpening() {
        var rig = Rig(horizontal: false)
        let token = UUID()
        rig.phase = .opening(token)

        rig.send(fingers(3, y: 0.6))
        #expect(rig.send(fingers(3, y: 0.48), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
    }

    @Test func theContactThatOpenedCanReverseAndDismiss() {
        var rig = Rig(horizontal: false)
        rig.send(fingers(3, y: 0.5), after: 0)
        #expect(rig.send(fingers(3, y: 0.54), after: 0.01) == [.open])
        let token = UUID()
        rig.phase = .opening(token)

        #expect(rig.send(fingers(3, y: 0.54), after: 0.01) == [])
        #expect(rig.send(fingers(3, y: 0.50), after: 0.03) == [])
        #expect(rig.send(fingers(3, y: 0.43), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)

        // Dismissing consumed the contact, so lifting does not also release (select).
        #expect(rig.send([]) == [])
    }

    @Test func theOpeningContactCanDismissAfterHorizontalNavigation() {
        var rig = Rig(horizontal: true)
        let token = rig.openBySwipe()
        #expect(rig.send(fingers(3, x: 0.31)) == [.cycleForward])
        #expect(rig.send(fingers(3, x: 0.25)) == [.cycleBackward])

        #expect(rig.send(fingers(3, x: 0.25, y: 0.44), after: 0.04) == [])
        #expect(rig.send(fingers(3, x: 0.25, y: 0.38), after: 0.04) == [.dismiss])
        #expect(rig.detector.eventToken == token)
        #expect(rig.send([]) == [])
    }

    @Test func aNewContactDismissesAfterTheOpeningContactLifted() {
        var rig = Rig(horizontal: false)
        let token = rig.openBySwipe()
        #expect(rig.send([]) == [.release])

        #expect(rig.send(fingers(3)) == [])
        #expect(rig.send(fingers(3, x: 0.26)) == [.cycleForward])
        #expect(rig.send(fingers(3, x: 0.2)) == [.cycleBackward])
        #expect(rig.send([]) == [.release])
        #expect(rig.detector.eventToken == token)
        #expect(rig.detector.eventDidCycle)

        // The switcher is set to stay open, so the session is still current.
        #expect(rig.send(fingers(3, y: 0.6), after: 0.3) == [])
        #expect(rig.send(fingers(3, y: 0.49), after: 0.04) == [.dismiss])
        #expect(rig.detector.eventToken == token)

        // The dismissing contact did not open the session, so its lift is silent.
        rig.phase = .closed
        #expect(rig.send([]) == [])
        #expect(rig.detector.eventToken == nil)
    }

    @Test func replacedTouchIdentitiesDoNotDismissFromTheJump() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)
        #expect(rig.send(fingers(3, y: 0.45, firstID: 10), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.4, firstID: 10), after: 0.05) == [])
        #expect(rig.detector.isSwitching)
    }

    @Test func dismissWorksInHorizontalModeToo() {
        var rig = Rig(horizontal: true)
        let token = rig.openElsewhere()

        rig.send(fingers(3, y: 0.6))
        #expect(rig.send(fingers(3, y: 0.48), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
    }

    @Test func dismissStillWorksWhenOpeningIsTurnedOff() {
        var rig = Rig(horizontal: false, opensSwitcher: false)
        let token = rig.openElsewhere()

        rig.send(fingers(3, y: 0.6))
        #expect(rig.detector.isSwitching)
        #expect(rig.send(fingers(3, y: 0.48), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
    }

    // MARK: Distance and time thresholds

    @Test func exactlyTenPercentInExactlyTwoHundredMillisecondsDismisses() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)
        #expect(rig.send(fingers(3, y: 0.4), after: 0.2) == [.dismiss])
    }

    @Test func slightlyLessThanTenPercentDoesNotDismiss() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)
        #expect(rig.send(fingers(3, y: 0.405), after: 0.1) == [])
        #expect(rig.detector.isSwitching)
    }

    @Test func aTimedOutDownwardStrokeStaysSilent() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)
        #expect(rig.send(fingers(3, y: 0.45), after: 0.1) == [])
        // 201 ms after the stroke began: far enough, but too late.
        #expect(rig.send(fingers(3, y: 0.4), after: 0.101) == [])
        #expect(rig.send(fingers(3, y: 0.33), after: 0.02) == [])
        #expect(rig.detector.eventToken == nil)
        #expect(rig.send(fingers(3, y: 0.2), after: 0.02) == [])
    }

    @Test func aSlowSwipeDownDoesNotCycleOrDismiss() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)

        var events: [TrackpadSwipeEvent] = []
        for step in 1 ... 8 {
            events += rig.send(fingers(3, y: 0.5 - 0.02 * CGFloat(step)), after: 0.05)
        }
        #expect(events == [])
    }

    @Test func restingFingersDoNotUseUpTheTimeWindow() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)
        #expect(rig.send(fingers(3, y: 0.5), after: 0.5) == [])
        #expect(rig.send(fingers(3, y: 0.503), after: 0.5) == [])
        #expect(rig.send(fingers(3, y: 0.45), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.39), after: 0.05) == [.dismiss])
    }

    @Test func aStrokeFirstSeenAfterAPauseIsMeasuredFromThatFrame() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)

        // No frames arrived for half a second; when this movement began is unknown.
        #expect(rig.send(fingers(3, y: 0.38), after: 0.5) == [])
        #expect(rig.send(fingers(3, y: 0.27), after: 0.05) == [.dismiss])
    }

    @Test func movingBackUpRestartsTheStroke() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.5), after: 0)
        #expect(rig.send(fingers(3, y: 0.45), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.47), after: 0.05) == [])
        // 0.12 below the first touch, but only 0.09 below where the fingers turned around.
        #expect(rig.send(fingers(3, y: 0.38), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.36), after: 0.05) == [.dismiss])
    }

    @Test func swipeUpThenFastDownDismissesFromTheTurningPoint() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.3), after: 0)
        #expect(rig.send(fingers(3, y: 0.47), after: 0.3) == [])
        #expect(rig.send(fingers(3, y: 0.6), after: 0.3) == [])
        #expect(rig.send(fingers(3, y: 0.49), after: 0.05) == [.dismiss])
    }

    @Test func dismissDistanceIsNotScaledBySensitivity() {
        var sensitive = Rig(horizontal: false, sensitivity: 2)
        sensitive.openElsewhere()
        sensitive.send(fingers(3, y: 0.5), after: 0)
        #expect(sensitive.send(fingers(3, y: 0.44), after: 0.05) == [])
        #expect(sensitive.detector.isSwitching)

        var relaxed = Rig(horizontal: false, sensitivity: 0.5)
        relaxed.openElsewhere()
        relaxed.send(fingers(3, y: 0.5), after: 0)
        #expect(relaxed.send(fingers(3, y: 0.39), after: 0.05) == [.dismiss])
    }

    // MARK: Shape of the gesture

    @Test func diagonalSwipeDownDoesNotDismiss() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, x: 0.2, y: 0.6), after: 0)
        #expect(rig.send(fingers(3, x: 0.3, y: 0.48), after: 0.05) == [.cycleForward])
        #expect(rig.detector.isSwitching)
    }

    @Test func pinchOrUnevenDropDoesNotDismiss() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)

        // One finger barely moves.
        let uneven = touches([(0.2, 0.48), (0.3, 0.48), (0.4, 0.56)])
        #expect(rig.send(uneven, after: 0.05) == [])

        // One finger moves up while the others drop.
        let opposed = touches([(0.2, 0.45), (0.3, 0.45), (0.4, 0.62)])
        #expect(rig.send(opposed, after: 0.02) == [])
        #expect(rig.detector.isSwitching)
    }

    @Test func horizontalSwipeDoesNotDismiss() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, x: 0.2), after: 0)
        #expect(rig.send(fingers(3, x: 0.26), after: 0.05) == [.cycleForward])
        #expect(rig.send(fingers(3, x: 0.2), after: 0.05) == [.cycleBackward])
    }

    @Test func swipeUpDoesNotDismiss() {
        var rig = Rig(horizontal: true)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.3), after: 0)
        #expect(rig.send(fingers(3, y: 0.5), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.7), after: 0.05) == [])
    }

    // MARK: Finger count

    @Test func twoFingersDoNotDismiss() {
        var rig = Rig(horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(2, y: 0.6), after: 0)
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(2, y: 0.4), after: 0.05) == [])
    }

    @Test func fourFingersDoNotDismissWhenThreeAreConfigured() {
        var rig = Rig(fingers: 3, horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(4, y: 0.6), after: 0)
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(4, y: 0.4), after: 0.05) == [])

        // Dropping to three within the same contact does not make it a dismissal either.
        #expect(rig.send(fingers(3, y: 0.6), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.4), after: 0.05) == [])
    }

    @Test func fourFingerSwipeDownIsIgnored() {
        var rig = Rig(fingers: 4, horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(4, y: 0.6), after: 0)
        #expect(rig.send(fingers(4, y: 0.43), after: 0.05) == [])
        #expect(rig.detector.eventToken == nil)
    }

    @Test func threeFingersDismissEvenWhenFourAreConfiguredToOpen() {
        var rig = Rig(fingers: 4, horizontal: false)
        let token = rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)
        #expect(rig.send(fingers(3, y: 0.48), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
    }

    @Test func aFourthFingerJoiningRulesOutDismissal() {
        var rig = Rig(fingers: 4, horizontal: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)
        #expect(rig.send(fingers(4, y: 0.6)) == [])
        #expect(rig.send(fingers(4, y: 0.6)) == [])
        #expect(rig.send(fingers(4, y: 0.43), after: 0.05) == [])
    }

    @Test func liftingToThreeAfterAFourFingerOpenDoesNotDismiss() {
        var rig = Rig(fingers: 4, horizontal: false)
        rig.openBySwipe()

        #expect(rig.send(fingers(3, y: 0.55)) == [.release])
        // The switcher is set to stay open; the three remaining fingers flick down.
        var events: [TrackpadSwipeEvent] = []
        events += rig.send(fingers(3, y: 0.55), after: 0.02)
        events += rig.send(fingers(3, y: 0.4), after: 0.05)
        events += rig.send(fingers(3, y: 0.2), after: 0.05)
        #expect(events == [])
    }

    @Test func aFreshThreeFingerContactDismissesAfterAFourFingerOpen() {
        var rig = Rig(fingers: 4, horizontal: false)
        let token = rig.openBySwipe()
        #expect(rig.send([]) == [.release])

        // Lifted completely, switcher set to stay open, then three fingers flick down.
        #expect(rig.send(fingers(3, y: 0.6), after: 0.3) == [])
        #expect(rig.send(fingers(3, y: 0.48), after: 0.05) == [.dismiss])
        #expect(rig.detector.eventToken == token)
    }

    @Test func anExtraFingerDuringAThreeFingerContactRulesOutDismissal() {
        var rig = Rig(fingers: 3, horizontal: false)
        rig.openBySwipe()

        #expect(rig.send(fingers(4, y: 0.55)) == [])
        #expect(rig.send(fingers(3, y: 0.55)) == [])
        #expect(rig.send(fingers(3, y: 0.38), after: 0.05) == [])
    }

    // MARK: Turned off

    @Test func swipeDownIsIgnoredWhenDismissIsTurnedOff() {
        var rig = Rig(horizontal: false, dismissesSwitcher: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)
        #expect(rig.send(fingers(3, y: 0.43), after: 0.05) == [])
        #expect(rig.detector.eventToken == nil)
        #expect(rig.send(fingers(3, y: 0.2), after: 0.05) == [])
    }

    @Test func threeFingersAreIgnoredWhenDismissIsOffAndFourAreConfigured() {
        var rig = Rig(fingers: 4, horizontal: false, dismissesSwitcher: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(3, y: 0.4), after: 0.05) == [])
    }

    @Test func nothingHappensWhenBothFeaturesAreTurnedOff() {
        var rig = Rig(horizontal: false, opensSwitcher: false, dismissesSwitcher: false)
        rig.openElsewhere()
        rig.send(fingers(3, y: 0.6), after: 0)
        #expect(!rig.detector.isSwitching)
        #expect(rig.send(fingers(3, y: 0.4), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.8), after: 0.05) == [])
    }
}

// MARK: - Sensitivity

struct TrackpadSwipeSensitivityTests {
    @Test func higherSensitivityOpensWithAShorterSwipe() {
        var normal = Rig(horizontal: true)
        normal.send(fingers(3, x: 0.2))
        #expect(normal.send(fingers(3, x: 0.22)) == [])

        var sensitive = Rig(horizontal: true, sensitivity: 2)
        sensitive.send(fingers(3, x: 0.2))
        #expect(sensitive.send(fingers(3, x: 0.22)) == [.open])
    }

    @Test func lowerSensitivityNeedsALongerSwipe() {
        var rig = Rig(horizontal: true, sensitivity: 0.5)
        rig.send(fingers(3, x: 0.2))
        #expect(rig.send(fingers(3, x: 0.25)) == [])
        #expect(rig.send(fingers(3, x: 0.27)) == [.open])
    }

    @Test func higherSensitivityCyclesWithAShorterSwipe() {
        var normal = Rig(horizontal: true)
        normal.openBySwipe()
        #expect(normal.send(fingers(3, x: 0.28)) == [])

        var sensitive = Rig(horizontal: true, sensitivity: 2)
        sensitive.openBySwipe()
        #expect(sensitive.send(fingers(3, x: 0.27)) == [])
        #expect(sensitive.send(fingers(3, x: 0.28)) == [.cycleForward])
        #expect(sensitive.send(fingers(3, x: 0.307)) == [.cycleForward])
        #expect(sensitive.send(fingers(3, x: 0.277)) == [.cycleBackward])
    }

    @Test func outOfRangeSensitivityIsClamped() {
        var tooHigh = Rig(horizontal: true, sensitivity: 100)
        tooHigh.send(fingers(3, x: 0.2))
        #expect(tooHigh.send(fingers(3, x: 0.21)) == [])
        #expect(tooHigh.send(fingers(3, x: 0.22)) == [.open])

        var zero = Rig(horizontal: true, sensitivity: 0)
        zero.send(fingers(3, x: 0.2))
        #expect(zero.send(fingers(3, x: 0.25)) == [])
        #expect(zero.send(fingers(3, x: 0.27)) == [.open])
    }
}

// MARK: - Audit Regression Tests

struct TrackpadSwipeAuditRegressionTests {
    @Test func fourFingerPartialLiftCannotDismissWhenSwipeOpenIsDisabled() {
        var rig = Rig(fingers: 4, horizontal: false, opensSwitcher: false, dismissesSwitcher: true)
        let session = UUID()
        rig.phase = .open(session)

        // Four fingers touch, then one lifts leaving three, then those three swipe down quickly.
        #expect(rig.send(fingers(4, y: 0.6)) == [])
        #expect(rig.send(fingers(3, y: 0.6), after: 0.02) == [])
        #expect(rig.send(fingers(3, y: 0.45), after: 0.05) == [])
        #expect(rig.send([], after: 0.02) == [])

        // After a full lift, a fresh three-finger downward swipe dismisses cleanly.
        #expect(rig.send(fingers(3, y: 0.6), after: 0.05) == [])
        #expect(rig.send(fingers(3, y: 0.45), after: 0.05) == [.dismiss])
    }

    @Test func refusedOpenSpendsContactAndNeverBindsReplacementSession() {
        var rig = Rig(fingers: 3, horizontal: false, opensSwitcher: true, dismissesSwitcher: true)
        rig.send(fingers(3, y: 0.5))
        #expect(rig.send(fingers(3, y: 0.55)) == [.open])

        // Open was refused (e.g. ignored frontmost app) and a keyboard session appears right after.
        rig.detector.bindOpenedSession(nil)
        rig.phase = .open(UUID())

        #expect(rig.send(fingers(3, y: 0.40), after: 0.05) == [])
        #expect(rig.send([], after: 0.02) == [])
    }

    @Test func acceptedOpenBindsSynchronouslyAndRejectsReplacementSession() {
        var rig = Rig(fingers: 3, horizontal: false, opensSwitcher: true, dismissesSwitcher: true)
        rig.send(fingers(3, y: 0.5))
        #expect(rig.send(fingers(3, y: 0.55)) == [.open])

        let originalSession = UUID()
        rig.detector.bindOpenedSession(originalSession)

        // Before the next trackpad frame, another session replaces the original one.
        rig.phase = .open(UUID())
        #expect(rig.send(fingers(3, y: 0.40), after: 0.05) == [])
        #expect(rig.send([], after: 0.02) == [])
    }
}
