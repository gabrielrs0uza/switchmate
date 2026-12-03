import Foundation

/// What happens to a switcher card after the user closes its window or quits its app.
enum SwitcherCardTransition: Equatable {
    /// Drop just this card; the app still has other windows.
    case removeWindow
    /// The app lost its last window but keeps running: show its windowless card in the same slot.
    case becomeWindowless
    /// The app is gone: drop every card it owns.
    case removeApp

    enum Trigger {
        case close
        case quit
    }

    /// - Parameters:
    ///   - appHasOtherWindows: The app still has a window, in the switcher or filtered out of it (another Space, say).
    ///   - listsWindowlessApps: The open switcher shows running apps that have no windows.
    ///   - appIsWindowlessCandidate: The app passes the filters a windowless card has to pass when the switcher opens.
    ///   - appIsTerminated: The app quit as its last window closed, as single-window apps do.
    static func after(
        _ trigger: Trigger,
        appHasOtherWindows: Bool,
        listsWindowlessApps: Bool,
        appIsWindowlessCandidate: Bool,
        appIsTerminated: Bool
    ) -> SwitcherCardTransition {
        switch trigger {
        case .quit:
            return .removeApp
        case .close:
            if appIsTerminated { return .removeApp }
            if appHasOtherWindows { return .removeWindow }
            return listsWindowlessApps && appIsWindowlessCandidate ? .becomeWindowless : .removeWindow
        }
    }
}
