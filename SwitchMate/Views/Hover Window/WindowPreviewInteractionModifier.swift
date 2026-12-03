import Defaults
import SwiftUI

/// Shared interaction modifier for window cards (both standard and compact)
/// Provides: middle click, context menu, and tap handling
struct WindowPreviewInteractionModifier: ViewModifier {
    let windowInfo: WindowInfo
    let handleWindowAction: (WindowAction) -> Void
    let onTap: (() -> Void)?

    @Default(.middleClickAction) private var middleClickAction

    @State private var suppressTap = false

    func body(content: Content) -> some View {
        content
            .onMiddleClick {
                if middleClickAction != .none {
                    handleWindowAction(middleClickAction)
                }
            }
            .onTrackpadScrollActivity { scrolling in suppressTap = scrolling }
            .onTapGesture {
                guard !suppressTap else { return }
                handleWindowTap()
            }
            .contextMenu {
                WindowActionsMenuContent(windowInfo: windowInfo, handleWindowAction: handleWindowAction)
            }
    }

    private func handleWindowTap() {
        if NSEvent.modifierFlags.contains(.shift) {
            WindowUtil.activateAndOpenNewWindow(app: windowInfo.app)
            onTap?()
            return
        }

        if windowInfo.isWindowlessApp {
            WindowUtil.selectWindowlessApp(windowInfo.app)
            onTap?()
        } else if windowInfo.isMinimized {
            handleWindowAction(.minimize)
        } else if windowInfo.isHidden {
            handleWindowAction(.hide)
        } else {
            windowInfo.bringToFront()
            onTap?()
        }
    }
}

extension View {
    /// Applies shared window card interactions (middle click, context menu, tap)
    func windowPreviewInteractions(
        windowInfo: WindowInfo,
        handleWindowAction: @escaping (WindowAction) -> Void,
        onTap: (() -> Void)?
    ) -> some View {
        modifier(WindowPreviewInteractionModifier(
            windowInfo: windowInfo,
            handleWindowAction: handleWindowAction,
            onTap: onTap
        ))
    }
}

struct WindowActionsMenuContent: View {
    let windowInfo: WindowInfo
    let handleWindowAction: (WindowAction) -> Void

    var body: some View {
        let groups = WindowAction.availableGroups(for: windowInfo)
        ForEach(groups) { entry in
            if entry.id != groups.first?.id {
                Divider()
            }
            if entry.id == .arrange {
                Menu {
                    actionButtons(entry.actions)
                } label: {
                    Label(entry.id.localizedName, systemImage: "rectangle.split.2x2")
                }
            } else {
                actionButtons(entry.actions)
            }
        }
    }

    private func actionButtons(_ actions: [WindowAction]) -> some View {
        ForEach(actions, id: \.self) { action in
            Button(role: action == .quit ? .destructive : nil, action: { handleWindowAction(action) }) {
                Label(action.menuTitle(for: windowInfo), systemImage: action.menuIcon(for: windowInfo))
            }
        }
    }
}
