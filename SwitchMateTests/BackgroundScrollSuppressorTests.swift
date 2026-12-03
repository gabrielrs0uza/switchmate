import CoreGraphics
@testable import SwitchMate
import Testing

struct BackgroundScrollSuppressorTests {
    @Test func idleTouchAndLift() {
        var policy = BackgroundScrollPolicy()
        #expect(!policy.suppresses(continuous: true, momentum: false, at: .zero, now: 0))
        policy.updateTouch(true, now: 0)
        #expect(!policy.suppresses(continuous: false, momentum: false, at: .zero, now: 1))
        #expect(policy.suppresses(continuous: true, momentum: false, at: .zero, now: 1))
        policy.updateTouch(false, now: 10)
        policy.updateTouch(false, now: 20)
        #expect(!policy.suppresses(continuous: true, momentum: false, at: .zero, now: 20))
        #expect(policy.suppresses(continuous: true, momentum: true, at: .zero, now: 150_000_009))
        #expect(!policy.suppresses(continuous: true, momentum: true, at: .zero, now: 150_000_010))
    }

    @Test func panelMoveAndHide() {
        var policy = BackgroundScrollPolicy()
        policy.updatePanel(CGRect(x: -10, y: -10, width: 20, height: 20), now: 0)
        #expect(!policy.suppresses(continuous: true, momentum: false, at: .zero, now: 1))
        policy.updatePanel(CGRect(x: 10, y: 10, width: 20, height: 20), now: 2)
        #expect(policy.suppresses(continuous: true, momentum: false, at: .zero, now: 2))
        #expect(!policy.suppresses(continuous: false, momentum: false, at: .zero, now: 2))
        policy.updatePanel(nil, now: 3)
        #expect(policy.suppresses(continuous: true, momentum: false, at: .zero, now: 4))
        #expect(!policy.suppresses(continuous: true, momentum: true, at: .zero, now: 150_000_003))
    }
}
