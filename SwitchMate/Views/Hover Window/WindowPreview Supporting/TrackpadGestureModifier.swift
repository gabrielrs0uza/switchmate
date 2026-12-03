import Cocoa
import SwiftUI

/// Reports when a trackpad scroll is in progress over a card, so a tap that ends a scroll is not mistaken for a selection.
struct TrackpadScrollActivityModifier: ViewModifier {
    var onScrollingChanged: (Bool) -> Void

    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                isHovering = hovering
            }
            .background(
                TrackpadScrollMonitor(isActive: $isHovering, onScrollingChanged: onScrollingChanged)
                    .frame(width: 0, height: 0)
            )
    }
}

struct TrackpadScrollMonitor: NSViewRepresentable {
    @Binding var isActive: Bool
    var onScrollingChanged: (Bool) -> Void

    func makeNSView(context: Context) -> NSView {
        NSView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.isActive = isActive
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onScrollingChanged: onScrollingChanged)
    }

    class Coordinator {
        var isActive = false
        var onScrollingChanged: (Bool) -> Void

        private var scrollMonitor: Any?
        private var isScrolling = false
        private var scrollEndTimer: Timer?
        private var scrollCooldownTimer: Timer?

        init(onScrollingChanged: @escaping (Bool) -> Void) {
            self.onScrollingChanged = onScrollingChanged
            scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handleScroll(event)
                return event
            }
        }

        deinit {
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
            }
            scrollEndTimer?.invalidate()
            scrollCooldownTimer?.invalidate()
        }

        private func handleScroll(_ event: NSEvent) {
            guard isActive, event.hasPreciseScrollingDeltas else { return }

            switch event.phase {
            case .began:
                isScrolling = true
                scrollEndTimer?.invalidate()
                scrollCooldownTimer?.invalidate()
                onScrollingChanged(true)
            case .ended:
                finishScroll()
            case .cancelled:
                isScrolling = false
            default:
                break
            }

            // Backup timer for end detection
            scrollEndTimer?.invalidate()
            scrollEndTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
                self?.finishScroll()
            }
        }

        private func finishScroll() {
            guard isScrolling else { return }
            isScrolling = false

            scrollCooldownTimer?.invalidate()
            scrollCooldownTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
                self?.onScrollingChanged(false)
            }
        }
    }
}

extension View {
    func onTrackpadScrollActivity(_ onScrollingChanged: @escaping (Bool) -> Void) -> some View {
        modifier(TrackpadScrollActivityModifier(onScrollingChanged: onScrollingChanged))
    }
}
