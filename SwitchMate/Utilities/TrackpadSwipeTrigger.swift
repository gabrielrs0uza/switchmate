import AppKit
import Defaults

struct SwipeTouch: Equatable {
    let id: Int
    let position: CGPoint
}

enum TrackpadSwipeEvent: Equatable {
    /// A swipe asked for the switcher to open. The receiver decides whether a session starts.
    case open
    case cycleForward
    case cycleBackward
    /// The contact that opened the switcher (or stepped through its windows) lifted.
    case release
    /// The gesture source was torn down while it owned a session.
    case cancel
    /// A fast three-finger swipe down asked for the switcher to close without selecting.
    case dismiss
    /// A second fast three-finger swipe up while the switcher is already open asked to escalate
    /// to macOS Mission Control.
    case escalateToMissionControl
}

/// What the switcher is doing right now, as seen by the gesture detector. The token identifies
/// one switcher session so motion from an old session can never act on a newer one.
enum TrackpadSwipeSessionPhase: Equatable {
    case closed
    case opening(UUID)
    case open(UUID)

    var token: UUID? {
        switch self {
        case .closed: nil
        case let .opening(token), let .open(token): token
        }
    }
}

struct TrackpadSwipeConfiguration: Equatable {
    /// Finger count that opens the switcher and steps through it.
    var fingers = 3
    var horizontal = false
    var sensitivity: CGFloat = 1
    /// Swipes may open the switcher and step through its windows.
    var opensSwitcher = true
    /// A fast three-finger swipe down closes an open switcher.
    var dismissesSwitcher = true
    /// A second fast three-finger swipe up while the switcher is already open escalates to Mission Control.
    var escalatesToMissionControl = false
}

/// Turns raw trackpad touch frames into switcher events.
///
/// Positions are normalized to the trackpad (0...1) with Y growing upward, so a swipe up has a
/// positive Y travel. A contact is everything between fingers landing and lifting to one or none.
struct TrackpadSwipeDetector {
    static let openDistance: CGFloat = 0.03
    static let stepDistance: CGFloat = 0.055
    static let maxOffAxisDistance: CGFloat = 0.1
    static let axisDominanceRatio: CGFloat = 1.5
    static let sensitivityRange: ClosedRange<CGFloat> = 0.5 ... 2

    /// Dismissal always takes exactly three fingers, whatever count opens the switcher.
    static let dismissFingers = 3
    /// Escalation to Mission Control always takes exactly three fingers (matching macOS Mission Control).
    static let escalateFingers = 3
    /// Every finger must drop (or rise for escalation) this far (not scaled by sensitivity)...
    static let dismissDistance: CGFloat = 0.10
    static let escalateDistance: CGFloat = 0.10
    /// ...within this long of the vertical stroke starting.
    static let dismissWindow: TimeInterval = 0.2
    static let escalateWindow: TimeInterval = 0.2
    /// Vertical jitter tolerated before a stroke counts as moving.
    static let strokeSlop: CGFloat = 0.01

    private static let epsilon = 1e-9

    private struct Engagement {
        /// Session this contact acts on. Nil only for an opener waiting to learn its session.
        var token: UUID?
        /// This contact opened the switcher, so lifting it releases the session.
        let ownsSession: Bool
        var baseCount: Int
        var sawExtraFinger = false
        /// Whether this contact has emitted at least one horizontal cycle step.
        var didCycle = false
    }

    private enum Contact {
        /// Watching for a gesture to start.
        case idle
        /// Driving a switcher session.
        case engaged(Engagement)
        /// Ignored until the fingers lift.
        case spent
    }

    /// The current downward stroke, measured from where the fingers last stopped rising.
    private struct Stroke {
        var origin: [Int: CGPoint]
        var originTime: TimeInterval
        var peak: CGFloat
        var trough: CGFloat
        var hasDescended = false
        /// A timed-out downward stroke cannot dismiss until the fingers rise again.
        var hasTimedOut = false
    }

    /// The current upward stroke, measured from where the fingers last stopped falling.
    private struct UpStroke {
        var origin: [Int: CGPoint]
        var originTime: TimeInterval
        var trough: CGFloat
        var peak: CGFloat
        var hasAscended = false
        /// A timed-out upward stroke cannot escalate until the fingers drop again.
        var hasTimedOut = false
    }

    private var contact: Contact = .idle
    private var anchor: [Int: CGPoint] = [:]
    private var navAccumX: CGFloat = 0
    private var stroke: Stroke?
    private var upStroke: UpStroke?

    /// Session the events returned by the last `handle` call apply to. Nil for `.open`.
    private(set) var eventToken: UUID?
    /// Whether the contact that produced the last `handle` result actively stepped through windows.
    private(set) var eventDidCycle = false

    /// True while a contact is driving a switcher session.
    var isSwitching: Bool {
        if case .engaged = contact { return true }
        return false
    }

    mutating func handle(
        _ touches: [SwipeTouch],
        at time: TimeInterval,
        phase: TrackpadSwipeSessionPhase,
        configuration: TrackpadSwipeConfiguration
    ) -> [TrackpadSwipeEvent] {
        eventToken = nil
        eventDidCycle = false

        switch contact {
        case .spent:
            if touches.count <= 1 { endContact(remainingTouches: touches.count) }
            return []
        case let .engaged(engagement):
            return handleEngaged(engagement, touches: touches, time: time, phase: phase, configuration: configuration)
        case .idle:
            guard touches.count > 1 else {
                clearTracking()
                return []
            }
            if let token = phase.token {
                attach(to: token, touches: touches, time: time, configuration: configuration)
                return []
            }
            return handleClosed(touches, time: time, configuration: configuration)
        }
    }

    /// Forgets the current contact. Returns true if that contact had opened a session that is
    /// now left without a gesture to release it.
    @discardableResult
    mutating func reset() -> Bool {
        var ownedSession = false
        if case let .engaged(engagement) = contact {
            ownedSession = engagement.ownsSession
        }
        contact = .idle
        clearTracking()
        eventToken = nil
        eventDidCycle = false
        return ownedSession
    }

    /// Synchronously binds the session token accepted for an `.open` event, or spends the contact
    /// if the open was refused so a held contact cannot bind to a later or replacement session.
    mutating func bindOpenedSession(_ token: UUID?) {
        guard case var .engaged(engagement) = contact, engagement.ownsSession, engagement.token == nil else {
            return
        }
        if let token {
            engagement.token = token
            contact = .engaged(engagement)
        } else {
            spend()
        }
    }

    // MARK: - Closed

    private mutating func handleClosed(
        _ touches: [SwipeTouch],
        time: TimeInterval,
        configuration: TrackpadSwipeConfiguration
    ) -> [TrackpadSwipeEvent] {
        guard configuration.opensSwitcher else {
            clearTracking()
            return []
        }
        if touches.count > configuration.fingers {
            spend()
            return []
        }
        guard touches.count == configuration.fingers else {
            clearTracking()
            return []
        }
        guard let deltas = travel(touches) else { return [] }

        let horizontal = configuration.horizontal
        let alongAxis = deltas.map { horizontal ? $0.x : $0.y }
        let acrossAxis = deltas.map { horizontal ? abs($0.y) : abs($0.x) }
        if acrossAxis.contains(where: { $0 >= Self.maxOffAxisDistance }) {
            spend()
            return []
        }
        let openDistance = Self.openDistance * distanceScale(configuration)
        let allPositive = alongAxis.allSatisfy { $0 >= openDistance }
        let allNegative = alongAxis.allSatisfy { $0 <= -openDistance }
        guard allPositive || allNegative else { return [] }
        guard zip(alongAxis.map(abs), acrossAxis).allSatisfy({ $0 > $1 * Self.axisDominanceRatio }) else { return [] }

        // Vertically only a swipe up opens. A swipe down means "close", so it must never open.
        if !horizontal, allNegative {
            spend()
            return []
        }

        contact = .engaged(Engagement(token: nil, ownsSession: true, baseCount: configuration.fingers))
        rebase(touches)
        startStroke(touches, time: time)
        return [.open]
    }

    // MARK: - Attaching to an existing session

    private mutating func attach(
        to token: UUID,
        touches: [SwipeTouch],
        time: TimeInterval,
        configuration: TrackpadSwipeConfiguration
    ) {
        let count = touches.count
        let verticalActionFingers = max(Self.dismissFingers, Self.escalateFingers)
        let maxAllowedFingers = configuration.opensSwitcher
            ? max(verticalActionFingers, configuration.fingers)
            : verticalActionFingers
        if count > maxAllowedFingers {
            spend()
            return
        }
        let canDismiss = configuration.dismissesSwitcher && count == Self.dismissFingers
        let canEscalate = configuration.escalatesToMissionControl && count == Self.escalateFingers
        let canNavigate = configuration.opensSwitcher && count == configuration.fingers
        guard canDismiss || canEscalate || canNavigate else {
            clearTracking()
            return
        }
        contact = .engaged(Engagement(token: token, ownsSession: false, baseCount: count))
        rebase(touches)
        startStroke(touches, time: time)
        startUpStroke(touches, time: time)
    }

    // MARK: - Engaged

    private mutating func handleEngaged(
        _ current: Engagement,
        touches: [SwipeTouch],
        time: TimeInterval,
        phase: TrackpadSwipeSessionPhase,
        configuration: TrackpadSwipeConfiguration
    ) -> [TrackpadSwipeEvent] {
        var engagement = current
        let count = touches.count

        // An opener learns its session on the first frame after `.open`. No session means the
        // open was refused; a different session means this one ended elsewhere.
        if engagement.token == nil {
            guard let token = phase.token else {
                endContact(remainingTouches: count)
                return []
            }
            engagement.token = token
        } else if phase.token != engagement.token {
            endContact(remainingTouches: count)
            return []
        }
        let token = engagement.token

        let canNavigate = configuration.opensSwitcher && engagement.baseCount == configuration.fingers
        let canDismiss = configuration.dismissesSwitcher
            && engagement.baseCount == Self.dismissFingers
            && !engagement.sawExtraFinger
        // Strictly gated on `!engagement.ownsSession` and `!engagement.didCycle` so neither the
        // opening swipe-up nor upward drift mid-slide can accidentally escalate to Mission Control.
        let canEscalate = configuration.escalatesToMissionControl
            && !engagement.ownsSession
            && !engagement.didCycle
            && engagement.baseCount == Self.escalateFingers
            && !engagement.sawExtraFinger

        if count < engagement.baseCount {
            endContact(remainingTouches: count)
            let shouldRelease = engagement.ownsSession || engagement.didCycle
            eventToken = shouldRelease ? token : nil
            eventDidCycle = shouldRelease && engagement.didCycle
            return shouldRelease ? [.release] : []
        }

        if count > engagement.baseCount {
            if !engagement.ownsSession {
                // Fingers landed one by one: three first, then the configured fourth.
                guard configuration.opensSwitcher, count == configuration.fingers else {
                    spend()
                    return []
                }
                engagement.baseCount = count
            }
            // More fingers than the contact started with is no longer a clean three-finger gesture.
            engagement.sawExtraFinger = true
            clearTracking()
            contact = .engaged(engagement)
            return []
        }

        guard hasStableBaseline(for: touches) else {
            rebase(touches)
            startStroke(touches, time: time)
            startUpStroke(touches, time: time)
            contact = .engaged(engagement)
            return []
        }

        if canDismiss, shouldDismiss(touches, time: time) {
            spend()
            eventToken = token
            return [.dismiss]
        }

        if canEscalate, shouldEscalate(touches, time: time) {
            spend()
            eventToken = token
            return [.escalateToMissionControl]
        }

        guard canNavigate, let deltas = travel(touches) else {
            contact = .engaged(engagement)
            return []
        }

        // While engaged the anchor follows every frame, including rejected vertical or pinch motion.
        anchor = positions(of: touches)
        contact = .engaged(engagement)
        let fingerCount = CGFloat(deltas.count)
        let dx = deltas.reduce(0) { $0 + $1.x } / fingerCount
        let dy = deltas.reduce(0) { $0 + $1.y } / fingerCount
        let meanAbsX = deltas.reduce(0) { $0 + abs($1.x) } / fingerCount
        // Opposing finger motion cancels in dx but adds in meanAbsX.
        guard abs(dy) <= abs(dx) * Self.axisDominanceRatio, abs(dx) >= meanAbsX / 2 else { return [] }

        navAccumX += dx
        let step = Self.stepDistance * distanceScale(configuration)
        var events: [TrackpadSwipeEvent] = []
        while navAccumX >= step - Self.epsilon {
            navAccumX -= step
            events.append(.cycleForward)
        }
        while navAccumX <= -step + Self.epsilon {
            navAccumX += step
            events.append(.cycleBackward)
        }
        if !events.isEmpty {
            engagement.didCycle = true
            contact = .engaged(engagement)
            eventToken = token
            eventDidCycle = true
        }
        return events
    }

    // MARK: - Dismiss stroke

    private mutating func shouldDismiss(_ touches: [SwipeTouch], time: TimeInterval) -> Bool {
        let mean = touches.map(\.position.y).reduce(0, +) / CGFloat(touches.count)
        guard var current = stroke else {
            startStroke(touches, time: time)
            return false
        }

        // Rising again ends the stroke; the next one is measured from here.
        if mean > current.trough + Self.strokeSlop {
            startStroke(touches, time: time)
            return false
        }
        current.trough = min(current.trough, mean)

        // Still at the top: keep the origin fresh so resting fingers don't use up the time window.
        if mean >= current.peak - Self.strokeSlop {
            current.origin = positions(of: touches)
            current.originTime = time
            stroke = current
            return false
        }

        if current.hasTimedOut {
            stroke = current
            return false
        }

        if time - current.originTime > Self.dismissWindow + Self.epsilon {
            guard current.hasDescended else {
                // First movement seen after a pause with no frames: when it began is unknown,
                // so measure a fresh stroke from here rather than calling it slow.
                startStroke(touches, time: time)
                return false
            }
            current.hasTimedOut = true
            stroke = current
            return false
        }

        current.hasDescended = true
        stroke = current

        return touches.allSatisfy { touch in
            guard let origin = current.origin[touch.id] else { return false }
            let dx = touch.position.x - origin.x
            let dy = touch.position.y - origin.y
            return dy <= -(Self.dismissDistance - Self.epsilon) && abs(dy) > abs(dx) * Self.axisDominanceRatio
        }
    }

    private mutating func startStroke(_ touches: [SwipeTouch], time: TimeInterval) {
        guard !touches.isEmpty else {
            stroke = nil
            return
        }
        let mean = touches.map(\.position.y).reduce(0, +) / CGFloat(touches.count)
        stroke = Stroke(origin: positions(of: touches), originTime: time, peak: mean, trough: mean)
    }

    // MARK: - Escalate stroke (2nd 3-finger swipe up → Mission Control)

    private mutating func shouldEscalate(_ touches: [SwipeTouch], time: TimeInterval) -> Bool {
        let mean = touches.map(\.position.y).reduce(0, +) / CGFloat(touches.count)
        guard var current = upStroke else {
            startUpStroke(touches, time: time)
            return false
        }

        // Dropping again ends the upward stroke; the next one is measured from here.
        if mean < current.peak - Self.strokeSlop {
            startUpStroke(touches, time: time)
            return false
        }
        current.peak = max(current.peak, mean)

        // Still at the bottom: keep the origin fresh so resting fingers don't use up the time window.
        if mean <= current.trough + Self.strokeSlop {
            current.origin = positions(of: touches)
            current.originTime = time
            upStroke = current
            return false
        }

        if current.hasTimedOut {
            upStroke = current
            return false
        }

        if time - current.originTime > Self.escalateWindow + Self.epsilon {
            guard current.hasAscended else {
                startUpStroke(touches, time: time)
                return false
            }
            current.hasTimedOut = true
            upStroke = current
            return false
        }

        current.hasAscended = true
        upStroke = current

        return touches.allSatisfy { touch in
            guard let origin = current.origin[touch.id] else { return false }
            let dx = touch.position.x - origin.x
            let dy = touch.position.y - origin.y
            return dy >= (Self.escalateDistance - Self.epsilon) && abs(dy) > abs(dx) * Self.axisDominanceRatio
        }
    }

    private mutating func startUpStroke(_ touches: [SwipeTouch], time: TimeInterval) {
        guard !touches.isEmpty else {
            upStroke = nil
            return
        }
        let mean = touches.map(\.position.y).reduce(0, +) / CGFloat(touches.count)
        upStroke = UpStroke(origin: positions(of: touches), originTime: time, trough: mean, peak: mean)
    }

    // MARK: - Tracking helpers

    private func distanceScale(_ configuration: TrackpadSwipeConfiguration) -> CGFloat {
        1 / min(max(configuration.sensitivity, Self.sensitivityRange.lowerBound), Self.sensitivityRange.upperBound)
    }

    private func positions(of touches: [SwipeTouch]) -> [Int: CGPoint] {
        Dictionary(touches.map { ($0.id, $0.position) }, uniquingKeysWith: { first, _ in first })
    }

    private func hasStableBaseline(for touches: [SwipeTouch]) -> Bool {
        anchor.count == touches.count && touches.allSatisfy { anchor[$0.id] != nil }
    }

    /// Travel of every finger since the anchor. New or missing fingers restart the measurement.
    private mutating func travel(_ touches: [SwipeTouch]) -> [CGPoint]? {
        guard hasStableBaseline(for: touches) else {
            rebase(touches)
            return nil
        }
        return touches.compactMap { touch in
            anchor[touch.id].map { CGPoint(x: touch.position.x - $0.x, y: touch.position.y - $0.y) }
        }
    }

    private mutating func rebase(_ touches: [SwipeTouch]) {
        navAccumX = 0
        anchor = positions(of: touches)
    }

    private mutating func clearTracking() {
        navAccumX = 0
        anchor.removeAll()
        stroke = nil
        upStroke = nil
    }

    private mutating func spend() {
        contact = .spent
        clearTracking()
    }

    private mutating func endContact(remainingTouches: Int) {
        contact = remainingTouches <= 1 ? .idle : .spent
        clearTracking()
    }
}

/// Listens to raw trackpad touches and reports switcher swipes.
///
/// The tap runs on the main run loop and events are delivered synchronously, so the session
/// phase read for one frame already reflects everything the previous frame caused.
final class TrackpadSwipeTrigger {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var unmanagedSelf: Unmanaged<TrackpadSwipeTrigger>?
    private var retryWorkItem: DispatchWorkItem?
    private var detector = TrackpadSwipeDetector()
    private let sessionPhase: () -> TrackpadSwipeSessionPhase
    private let onSwipe: (TrackpadSwipeEvent, UUID?, Bool) -> UUID?

    /// Both closures are called on the main thread.
    init(
        sessionPhase: @escaping () -> TrackpadSwipeSessionPhase,
        onSwipe: @escaping (TrackpadSwipeEvent, UUID?, Bool) -> UUID?
    ) {
        self.sessionPhase = sessionPhase
        self.onSwipe = onSwipe
        setupEventTap()
    }

    /// Reinstalls the tap with a clean detector, e.g. after wake.
    func reset() {
        invalidate()
        setupEventTap()
    }

    /// Removes the tap. The trigger stays alive until this is called.
    func invalidate() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        BackgroundScrollSuppressor.shared.setMultiFingerTouch(false)
        removeEventTap()
        if detector.reset() {
            _ = onSwipe(.cancel, nil, false)
        }
    }

    private static let eventCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let trigger = Unmanaged<TrackpadSwipeTrigger>.fromOpaque(refcon).takeUnretainedValue()
        if let passthrough = reEnableIfNeeded(tap: trigger.eventTap, type: type, event: event) {
            BackgroundScrollSuppressor.shared.setMultiFingerTouch(false)
            if trigger.detector.reset() {
                _ = trigger.onSwipe(.cancel, nil, false)
            }
            return passthrough
        }
        if type.rawValue == NSEvent.EventType.gesture.rawValue {
            trigger.handle(event)
        }
        return Unmanaged.passUnretained(event)
    }

    private func setupEventTap() {
        guard eventTap == nil else { return }
        let retainedSelf = Unmanaged.passRetained(self)
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: NSEvent.EventTypeMask.gesture.rawValue,
            callback: TrackpadSwipeTrigger.eventCallback,
            userInfo: retainedSelf.toOpaque()
        ) else {
            retainedSelf.release()
            let retry = DispatchWorkItem { [weak self] in
                self?.retryWorkItem = nil
                self?.setupEventTap()
            }
            retryWorkItem = retry
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: retry)
            return
        }

        unmanagedSelf = retainedSelf
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    private func removeEventTap() {
        guard let eventTap else { return }
        CGEvent.tapEnable(tap: eventTap, enable: false)
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CFMachPortInvalidate(eventTap)
        unmanagedSelf?.release()
        unmanagedSelf = nil
        self.eventTap = nil
        runLoopSource = nil
    }

    private func handle(_ cgEvent: CGEvent) {
        guard let nsEvent = NSEvent(cgEvent: cgEvent) else { return }
        let touches = nsEvent.allTouches().filter { $0.type == .indirect }
        guard !touches.isEmpty else { return }

        if touches.contains(where: { $0.phase == .cancelled }) {
            BackgroundScrollSuppressor.shared.setMultiFingerTouch(false)
            if detector.reset() {
                _ = onSwipe(.cancel, nil, false)
            }
            return
        }

        let down = touches.filter { NSTouch.Phase.touching.contains($0.phase) && !$0.isResting }
        BackgroundScrollSuppressor.shared.setMultiFingerTouch(down.count >= 3)
        let swipeTouches = down.count > 1
            ? down.map { SwipeTouch(id: $0.identity.hash, position: $0.normalizedPosition) }
            : []

        let configuration = TrackpadSwipeConfiguration(
            fingers: min(max(Defaults[.trackpadSwitcherSwipeFingers], 3), 4),
            horizontal: Defaults[.trackpadSwitcherSwipeDirection] == .horizontal,
            sensitivity: Defaults[.trackpadSwitcherSwipeSensitivity],
            opensSwitcher: Defaults[.enableTrackpadSwitcherSwipe],
            dismissesSwitcher: Defaults[.enableTrackpadSwipeDownToDismiss],
            escalatesToMissionControl: Defaults[.trackpadSwipeUpAgainForMissionControl]
        )
        let events = detector.handle(swipeTouches, at: nsEvent.timestamp, phase: sessionPhase(), configuration: configuration)
        let token = detector.eventToken
        let didCycle = detector.eventDidCycle
        for event in events {
            let openedToken = onSwipe(event, token, didCycle)
            if event == .open {
                detector.bindOpenedSession(openedToken)
            }
        }
    }
}
