import CoreGraphics
import Foundation
import os

struct BackgroundScrollPolicy {
    private(set) var activeMultiFingerTouch = false
    // nil while hidden. Coordinates match CGEvent.location across displays.
    private var panelFrame: CGRect?
    private var cooldownUntil: UInt64 = 0
    private var panelCooldownUntil: UInt64 = 0
    private static let cooldown: UInt64 = 150_000_000

    mutating func updateTouch(_ active: Bool, now: UInt64) {
        if activeMultiFingerTouch && !active { cooldownUntil = now + Self.cooldown }
        activeMultiFingerTouch = active
    }

    mutating func updatePanel(_ frame: CGRect?, now: UInt64) {
        if panelFrame != nil && frame == nil {
            panelCooldownUntil = now + Self.cooldown
            cooldownUntil = panelCooldownUntil
        }
        panelFrame = frame
    }

    func suppresses(continuous: Bool, momentum: Bool, at location: CGPoint, now: UInt64) -> Bool {
        guard continuous else { return false }
        if activeMultiFingerTouch { return true }
        if let panelFrame {
            if !panelFrame.contains(location) { return true }
            return momentum && now < cooldownUntil
        }
        return now < panelCooldownUntil || (momentum && now < cooldownUntil)
    }
}

final class BackgroundScrollSuppressor {
    static let shared = BackgroundScrollSuppressor()
    private let state = OSAllocatedUnfairLock(initialState: BackgroundScrollPolicy())
    // Accessed only on EventTapThread. The singleton owns the tap for the app's lifetime.
    private var tap: CFMachPort?

    func setMultiFingerTouch(_ active: Bool) {
        state.withLock { $0.updateTouch(active, now: DispatchTime.now().uptimeNanoseconds) }
    }

    func setPanelFrame(_ frame: CGRect?) {
        state.withLock { $0.updatePanel(frame, now: DispatchTime.now().uptimeNanoseconds) }
    }

    func start() {
        EventTapThread.shared.perform { self.install() }
    }

    private func install() {
        guard tap == nil else { return }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << CGEventType.scrollWheel.rawValue,
            callback: Self.callback,
            userInfo: nil
        ), let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.start() }
            return
        }
        tap = port
        EventTapThread.shared.add(source)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private static let callback: CGEventTapCallBack = { _, type, event, _ in
        let suppressor = BackgroundScrollSuppressor.shared
        if let passthrough = reEnableIfNeeded(tap: suppressor.tap, type: type, event: event) {
            return passthrough
        }
        guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
        let continuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        let momentum = event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0
        let location = event.location
        let suppress = suppressor.state.withLock {
            $0.suppresses(continuous: continuous, momentum: momentum, at: location, now: DispatchTime.now().uptimeNanoseconds)
        }
        return suppress ? nil : Unmanaged.passUnretained(event)
    }
}
