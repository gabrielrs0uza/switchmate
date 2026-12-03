import AppKit
import Defaults
import SwiftUI

/// Pure presentation state for the floating switcher top bar (optional Space filter, search field,
/// and Mission Control button).
struct SwitcherTopBarConfiguration: Equatable {
    let showsSearchField: Bool
    let showsSpaceFilter: Bool
    let showsMissionControlButton: Bool
    let showsTriggerHint: Bool
    let triggerKeyLabel: String

    var hasVisibleContent: Bool {
        showsSearchField || showsSpaceFilter || showsMissionControlButton
    }

    static func resolve(
        persistence: SwitcherSessionPersistence,
        searchDisplayMode: SearchBarDisplayMode,
        isSearchRevealed: Bool = false,
        isSearchFocused: Bool = false,
        hasQuery: Bool = false,
        showsSpaceFilter: Bool,
        showMissionControlButton: Bool,
        triggerKeyLabel: String? = nil
    ) -> SwitcherTopBarConfiguration {
        let showsSearchField = searchDisplayMode.isEnabled
            && (searchDisplayMode.showsOnOpen(for: persistence) || isSearchRevealed || isSearchFocused || hasQuery)
        let showsTopChrome = persistence == .stayOpen || showsSearchField
        let resolvedTriggerLabel = triggerKeyLabel ?? KeyboardLabel.localizedKey(for: Defaults[.searchTriggerKey])

        return SwitcherTopBarConfiguration(
            showsSearchField: showsSearchField,
            showsSpaceFilter: showsTopChrome && showsSpaceFilter,
            showsMissionControlButton: showsTopChrome && showMissionControlButton,
            showsTriggerHint: showsSearchField && searchDisplayMode.showsTriggerHint(
                for: persistence,
                isFocused: isSearchFocused,
                hasQuery: hasQuery
            ),
            triggerKeyLabel: resolvedTriggerLabel
        )
    }
}

@MainActor
final class SearchFieldPresentationModel: ObservableObject {
    @Published var showsSearchField = true
    @Published var showsSpaceFilter = false
    @Published var showsMissionControlButton = false
    @Published var showsTriggerHint = false
    @Published var triggerKeyLabel = "/"

    var hasVisibleContent: Bool {
        showsSearchField || showsSpaceFilter || showsMissionControlButton
    }

    func apply(_ configuration: SwitcherTopBarConfiguration) {
        if showsSearchField != configuration.showsSearchField {
            showsSearchField = configuration.showsSearchField
        }
        if showsSpaceFilter != configuration.showsSpaceFilter {
            showsSpaceFilter = configuration.showsSpaceFilter
        }
        if showsMissionControlButton != configuration.showsMissionControlButton {
            showsMissionControlButton = configuration.showsMissionControlButton
        }
        if showsTriggerHint != configuration.showsTriggerHint {
            showsTriggerHint = configuration.showsTriggerHint
        }
        if triggerKeyLabel != configuration.triggerKeyLabel {
            triggerKeyLabel = configuration.triggerKeyLabel
        }
    }
}

/// Ensures top-bar buttons respond on the very first click even while the non-activating top bar
/// panel is not the key window.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

private struct TopBarPillSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S
    let backgroundAppearance: BackgroundAppearance

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var isSolidOrCustom: Bool {
        backgroundAppearance.useOpaqueBackground || backgroundAppearance.customBackgroundColor != nil
    }

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    BlurView(
                        shape: shape,
                        cornerRadius: SearchWindow.pillCornerRadius,
                        appearance: backgroundAppearance
                    )

                    if !isSolidOrCustom {
                        shape.fill(
                            isDark
                                ? Color.black.opacity(0.36)
                                : Color.white.opacity(0.42)
                        )
                    }
                }
                .clipShape(shape)
            }
            .clipShape(shape)
            .overlay {
                if !isSolidOrCustom || isDark {
                    shape
                        .inset(by: 0.75)
                        .strokeBorder(
                            isDark
                                ? Color.white.opacity(isSolidOrCustom ? 0.12 : 0.16)
                                : Color.white.opacity(0.65),
                            lineWidth: isDark ? 0.75 : 1
                        )
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                shape
                    .strokeBorder(
                        isDark
                            ? Color.black.opacity(0.55)
                            : Color.black.opacity(0.14),
                        lineWidth: isDark ? 1 : 0.75
                    )
                    .allowsHitTesting(false)
            }
    }
}

private extension View {
    func topBarPillSurface<S: InsettableShape>(
        shape: S,
        backgroundAppearance: BackgroundAppearance
    ) -> some View {
        modifier(TopBarPillSurface(shape: shape, backgroundAppearance: backgroundAppearance))
    }
}

struct SearchFieldView: View {
    @Environment(\.colorScheme) private var colorScheme
    let searchField: NSTextField
    @ObservedObject var presentation: SearchFieldPresentationModel
    let backgroundAppearance: BackgroundAppearance
    let onColorSchemeChange: (Bool) -> Void

    private var isDark: Bool {
        colorScheme == .dark
    }

    var body: some View {
        HStack(spacing: 8) {
            // A crisp brand mark matching macOS Tahoe Spotlight's leading glyph contrast.
            Image("DDMiniIcon")
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 17, height: 17)
                .foregroundStyle(.primary.opacity(isDark ? 0.85 : 0.65))
                .accessibilityHidden(true)

            SearchTextFieldRepresentable(textField: searchField)
            Spacer(minLength: 0)

            if presentation.showsTriggerHint {
                Text(verbatim: presentation.triggerKeyLabel)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary.opacity(isDark ? 0.72 : 0.62))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(isDark ? 0.14 : 0.08))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.primary.opacity(isDark ? 0.18 : 0.12), lineWidth: 0.75)
                    )
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: SearchWindow.searchFieldWidth, height: SearchWindow.topBarHeight)
        .topBarPillSurface(
            shape: Capsule(style: .continuous),
            backgroundAppearance: backgroundAppearance
        )
        .onAppear {
            onColorSchemeChange(colorScheme == .dark)
        }
        .onChange(of: colorScheme) { newScheme in
            onColorSchemeChange(newScheme == .dark)
        }
    }
}

private struct SpaceFilterTopBarPill: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var previewCoordinator: PreviewStateCoordinator
    let backgroundAppearance: BackgroundAppearance

    @State private var hoveredFilter: SwitcherSpaceFilter?

    private var isDark: Bool {
        colorScheme == .dark
    }

    var body: some View {
        HStack(spacing: 2) {
            segmentButton(
                title: String(localized: "All", comment: "Switcher top bar Desktop filter segment for all Desktops"),
                filter: .allSpaces,
                helpText: String(localized: "Show windows from all Desktops", comment: "Tooltip for All Desktops filter button")
            )
            segmentButton(
                title: String(localized: "This Desktop", comment: "Switcher top bar Desktop filter segment for the current Desktop"),
                filter: .currentSpace,
                helpText: String(localized: "Show only windows on the current Desktop", comment: "Tooltip for This Desktop filter button")
            )
        }
        .padding(4)
        .frame(height: SearchWindow.topBarHeight)
        .topBarPillSurface(
            shape: Capsule(style: .continuous),
            backgroundAppearance: backgroundAppearance
        )
    }

    private func segmentButton(title: String, filter: SwitcherSpaceFilter, helpText: String) -> some View {
        let isSelected = previewCoordinator.spaceFilter == filter
        let isHovered = hoveredFilter == filter

        return Button {
            previewCoordinator.setSpaceFilter(filter)
        } label: {
            Text(verbatim: title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(
                    isSelected
                        ? Color.primary
                        : Color.primary.opacity(isHovered ? 0.85 : 0.60)
                )
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 11)
                .frame(maxHeight: .infinity)
                .background {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(
                                isDark
                                    ? Color.white.opacity(0.18)
                                    : Color.white.opacity(0.82)
                            )
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        isDark
                                            ? Color.white.opacity(0.12)
                                            : Color.black.opacity(0.08),
                                        lineWidth: 0.75
                                    )
                            }
                            .shadow(
                                color: isDark ? .clear : Color.black.opacity(0.08),
                                radius: isDark ? 0 : 2,
                                y: isDark ? 0 : 1
                            )
                    } else if isHovered {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(isDark ? 0.10 : 0.06))
                    }
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovering in
            hoveredFilter = hovering ? filter : (hoveredFilter == filter ? nil : hoveredFilter)
        }
    }
}

private struct MissionControlTopBarButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let backgroundAppearance: BackgroundAppearance
    let action: () -> Void

    @State private var isHovering = false

    private var isDark: Bool {
        colorScheme == .dark
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if isHovering {
                    Circle()
                        .fill(Color.primary.opacity(isDark ? 0.14 : 0.08))
                }

                Image(systemName: "rectangle.3.group")
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundStyle(
                        .primary.opacity(
                            isHovering ? 0.95 : (isDark ? 0.85 : 0.72)
                        )
                    )
            }
            .frame(width: SearchWindow.missionControlButtonSize, height: SearchWindow.topBarHeight)
            .topBarPillSurface(
                shape: Circle(),
                backgroundAppearance: backgroundAppearance
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(String(localized: "Open Mission Control (⌘↑)", comment: "Tooltip for the Mission Control button in the switcher top bar"))
        .accessibilityLabel(String(localized: "Open Mission Control", comment: "Accessibility label for the Mission Control button in the switcher top bar"))
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

struct SwitcherTopBarView: View {
    let searchField: NSTextField
    @ObservedObject var presentation: SearchFieldPresentationModel
    @ObservedObject var previewCoordinator: PreviewStateCoordinator
    let onOpenMissionControl: () -> Void
    let onAppearanceModeChange: () -> Void
    let onColorSchemeChange: (Bool) -> Void

    @State private var backgroundAppearance: BackgroundAppearance = .resolve()

    var body: some View {
        topBarContainer
            .fixedSize()
            .task {
                let keys: [Defaults._AnyKey] = BackgroundAppearance.observedKeys + [.appAppearanceMode]
                for await _ in Defaults.updates(keys, initial: true) {
                    let updated = BackgroundAppearance.resolve()
                    if updated != backgroundAppearance { backgroundAppearance = updated }
                    onAppearanceModeChange()
                }
            }
    }

    @ViewBuilder
    private var topBarContainer: some View {
        // Avoid wrapping BlurView pills in GlassEffectContainer: on macOS 26/27 it composites
        // each child's Color.clear.glassEffect(...) layer over sibling text/icons inside ZStack.
        if #available(macOS 15.0, *) {
            topBarRow
                .allowsWindowActivationEvents(true)
        } else {
            topBarRow
        }
    }

    private var topBarRow: some View {
        HStack(spacing: SearchWindow.itemSpacing) {
            if presentation.showsSpaceFilter {
                SpaceFilterTopBarPill(
                    previewCoordinator: previewCoordinator,
                    backgroundAppearance: backgroundAppearance
                )
            }

            if presentation.showsSearchField {
                SearchFieldView(
                    searchField: searchField,
                    presentation: presentation,
                    backgroundAppearance: backgroundAppearance,
                    onColorSchemeChange: onColorSchemeChange
                )
            }

            if presentation.showsMissionControlButton {
                MissionControlTopBarButton(
                    backgroundAppearance: backgroundAppearance,
                    action: onOpenMissionControl
                )
            }
        }
        .frame(height: SearchWindow.topBarHeight)
        .padding(SearchWindow.panelInset)
    }
}

struct SearchTextFieldRepresentable: NSViewRepresentable {
    let textField: NSTextField

    func makeNSView(context: Context) -> NSTextField {
        textField
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {}
}

class SearchWindow: NSPanel, NSTextFieldDelegate {
    static let searchFieldWidth: CGFloat = 300
    static let missionControlButtonSize: CGFloat = 40
    static let fallbackSpaceFilterWidth: CGFloat = 148
    static let topBarHeight: CGFloat = 40
    static let pillCornerRadius: CGFloat = topBarHeight / 2
    static let itemSpacing: CGFloat = 8
    /// Breathing room around the floating pills so outer hairline rims and curved
    /// capsule/circle edges are never clipped against the borderless panel bounds.
    static let panelInset: CGFloat = 2
    static let panelHeight: CGFloat = topBarHeight + panelInset * 2

    private var searchField: NSTextField!
    private weak var previewCoordinator: PreviewStateCoordinator?
    private let presentation = SearchFieldPresentationModel()
    var onOpenMissionControl: (() -> Void)?

    init(previewCoordinator: PreviewStateCoordinator, onOpenMissionControl: (() -> Void)? = nil) {
        self.previewCoordinator = previewCoordinator
        self.onOpenMissionControl = onOpenMissionControl
        super.init(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: Self.searchFieldWidth + Self.panelInset * 2,
                height: Self.panelHeight
            ),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        setupWindow()
        setupSearchField(previewCoordinator: previewCoordinator)
    }

    var isFocused: Bool {
        presentation.showsSearchField && (NSApp.keyWindow === self) && (searchField.currentEditor() != nil)
    }

    var hasVisibleContent: Bool {
        presentation.hasVisibleContent
    }

    private var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func nsAppearance(for mode: AppAppearanceMode) -> NSAppearance? {
        switch mode {
        case .system:
            nil
        case .light:
            NSAppearance(named: .aqua)
        case .dark:
            NSAppearance(named: .darkAqua)
        }
    }

    static func styledPlaceholder(
        _ text: String,
        font: NSFont = NSFont.systemFont(ofSize: 14),
        isDark: Bool
    ) -> NSAttributedString {
        let alpha: CGFloat = isDark ? 0.68 : 0.58
        var resolvedColor = NSColor.labelColor.withAlphaComponent(alpha)
        NSAppearance(named: isDark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            resolvedColor = NSColor.labelColor.withAlphaComponent(alpha)
        }
        return NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: resolvedColor,
            ]
        )
    }

    func syncAppearance(for mode: AppAppearanceMode = Defaults[.appAppearanceMode]) {
        let targetAppearance = Self.nsAppearance(for: mode)
        if appearance?.name != targetAppearance?.name {
            appearance = targetAppearance
        }
        if searchField != nil {
            updatePlaceholder()
        }
        invalidateShadow()
    }

    private func setupWindow() {
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
        animationBehavior = .none
        syncAppearance()
    }

    private func setupSearchField(previewCoordinator: PreviewStateCoordinator) {
        searchField = NSTextField()
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.backgroundColor = .clear
        searchField.textColor = .labelColor
        searchField.focusRingType = .none
        searchField.font = NSFont.systemFont(ofSize: 14)
        searchField.usesSingleLineMode = true
        searchField.delegate = self
        updatePlaceholder()

        let topBarView = SwitcherTopBarView(
            searchField: searchField,
            presentation: presentation,
            previewCoordinator: previewCoordinator,
            onOpenMissionControl: { [weak self] in
                self?.onOpenMissionControl?()
            },
            onAppearanceModeChange: { [weak self] in
                self?.syncAppearance()
            },
            onColorSchemeChange: { [weak self] isDark in
                self?.updatePlaceholder(isDark: isDark)
                self?.invalidateShadow()
            }
        )
        let hostingView = FirstMouseHostingView(rootView: topBarView)
        hostingView.frame = contentView!.bounds
        hostingView.autoresizingMask = [.width, .height]
        contentView = hostingView
    }

    func configureTopBar(_ configuration: SwitcherTopBarConfiguration) {
        presentation.apply(configuration)
        updatePlaceholder()
        invalidateShadow()
    }

    func configureHint(
        for persistence: SwitcherSessionPersistence,
        displayMode: SearchBarDisplayMode,
        isFocused: Bool,
        hasQuery: Bool
    ) {
        presentation.triggerKeyLabel = KeyboardLabel.localizedKey(for: Defaults[.searchTriggerKey])
        presentation.showsTriggerHint = displayMode.showsTriggerHint(
            for: persistence,
            isFocused: isFocused,
            hasQuery: hasQuery
        )
        updatePlaceholder()
    }

    private func updatePlaceholder(isDark: Bool? = nil) {
        let text = Self.placeholder(
            launchesApps: Defaults[.launchAppsFromSearch],
            showsTriggerHint: presentation.showsTriggerHint,
            triggerKeyLabel: presentation.triggerKeyLabel
        )
        let dark = isDark ?? isDarkAppearance
        let font = searchField.font ?? NSFont.systemFont(ofSize: 14)
        searchField.textColor = .labelColor
        searchField.placeholderString = text
        searchField.placeholderAttributedString = Self.styledPlaceholder(
            text,
            font: font,
            isDark: dark
        )
    }

    static func placeholder(
        launchesApps: Bool,
        showsTriggerHint: Bool = false,
        triggerKeyLabel: String = "/"
    ) -> String {
        if showsTriggerHint {
            return String(localized: "Press \(triggerKeyLabel) to search", comment: "Switcher search field placeholder while holding the switcher shortcut")
        }
        return launchesApps
            ? String(localized: "Search windows or apps…", comment: "Switcher search field placeholder when installed apps can be launched from search")
            : String(localized: "Search windows…", comment: "Switcher search field placeholder")
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        if presentation.showsTriggerHint {
            presentation.showsTriggerHint = false
            updatePlaceholder()
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let textField = obj.object as? NSTextField else { return }
        if !textField.stringValue.isEmpty, presentation.showsTriggerHint {
            presentation.showsTriggerHint = false
            updatePlaceholder()
        }
        previewCoordinator?.searchQuery = textField.stringValue
    }

    private func resolvedTopBarWidth(maxAllowedWidth: CGFloat? = nil) -> CGFloat {
        contentView?.layoutSubtreeIfNeeded()
        let fitted = contentView?.fittingSize.width ?? 0
        let fallback = estimatedTopBarWidth()
        let rawWidth = fitted > 1 ? fitted : fallback
        let minimumWidth = Self.missionControlButtonSize + Self.panelInset * 2
        guard let maxAllowedWidth, maxAllowedWidth > 0 else {
            return max(minimumWidth, rawWidth)
        }
        return max(minimumWidth, min(rawWidth, maxAllowedWidth))
    }

    private func estimatedTopBarWidth() -> CGFloat {
        var widths: [CGFloat] = []
        if presentation.showsSpaceFilter {
            widths.append(Self.fallbackSpaceFilterWidth)
        }
        if presentation.showsSearchField {
            widths.append(Self.searchFieldWidth)
        }
        if presentation.showsMissionControlButton {
            widths.append(Self.missionControlButtonSize)
        }
        let horizontalInsets = Self.panelInset * 2
        guard !widths.isEmpty else { return Self.searchFieldWidth + horizontalInsets }
        let totalSpacing = CGFloat(max(0, widths.count - 1)) * Self.itemSpacing
        return widths.reduce(0, +) + totalSpacing + horizontalInsets
    }

    func showSearch(relativeTo window: NSWindow, animated: Bool = false) {
        guard window.isVisible, presentation.hasVisibleContent else { return }

        let frame = window.frame
        if frame.width <= 0 || frame.height <= 0 {
            DispatchQueue.main.async { [weak self] in
                self?.showSearch(relativeTo: window, animated: animated)
            }
            return
        }

        syncAppearance()
        let destination = targetFrame(relativeTo: frame, on: window.screen)
        if animated, !isVisible, animationsEnabled {
            let offsetY: CGFloat = destination.midY >= frame.midY ? -8 : 8
            setFrame(destination.offsetBy(dx: 0, dy: offsetY), display: false)
            alphaValue = 0
            orderFront(nil)
            invalidateShadow()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().setFrame(destination, display: true)
                self.animator().alphaValue = 1
            }
        } else {
            alphaValue = 1
            setFrame(destination, display: true)
            orderFront(nil)
            invalidateShadow()
        }
    }

    func targetFrame(relativeTo frame: NSRect, on windowScreen: NSScreen?) -> NSRect {
        let searchHeight: CGFloat = Self.panelHeight
        let gap: CGFloat = -20 - Self.panelInset

        guard let screen = windowScreen ?? NSScreen.main else {
            let searchWidth = resolvedTopBarWidth()
            return NSRect(
                x: frame.midX - searchWidth / 2,
                y: frame.maxY + gap,
                width: searchWidth,
                height: searchHeight
            )
        }

        let screenFrame = screen.visibleFrame
        let searchWidth = resolvedTopBarWidth(maxAllowedWidth: screenFrame.width - 20)
        let spaceAbove = screenFrame.maxY - frame.maxY
        let spaceBelow = frame.minY - screenFrame.minY
        let requiredVerticalSpace = searchHeight + gap

        var searchFrame: NSRect

        if spaceAbove >= requiredVerticalSpace {
            // Fits above
            searchFrame = NSRect(
                x: frame.midX - searchWidth / 2,
                y: frame.maxY + gap,
                width: searchWidth,
                height: searchHeight
            )
        } else if spaceBelow >= requiredVerticalSpace {
            // Fits below
            searchFrame = NSRect(
                x: frame.midX - searchWidth / 2,
                y: frame.minY - searchHeight - gap,
                width: searchWidth,
                height: searchHeight
            )
        } else {
            // Neither fits - position to the side
            let spaceRight = screenFrame.maxX - frame.maxX
            let spaceLeft = frame.minX - screenFrame.minX

            if spaceRight >= searchWidth + gap {
                // Position to the right
                searchFrame = NSRect(
                    x: frame.maxX + gap,
                    y: frame.maxY - searchHeight,
                    width: searchWidth,
                    height: searchHeight
                )
            } else if spaceLeft >= searchWidth + gap {
                // Position to the left
                searchFrame = NSRect(
                    x: frame.minX - searchWidth - gap,
                    y: frame.maxY - searchHeight,
                    width: searchWidth,
                    height: searchHeight
                )
            } else {
                // No room anywhere - overlay at top of window
                searchFrame = NSRect(
                    x: frame.midX - searchWidth / 2,
                    y: frame.maxY - searchHeight - gap,
                    width: searchWidth,
                    height: searchHeight
                )
            }
        }

        if searchFrame.minX < screenFrame.minX {
            searchFrame.origin.x = screenFrame.minX + 10
        } else if searchFrame.maxX > screenFrame.maxX {
            searchFrame.origin.x = screenFrame.maxX - searchWidth - 10
        }
        if searchFrame.minY < screenFrame.minY {
            searchFrame.origin.y = screenFrame.minY + 10
        } else if searchFrame.maxY > screenFrame.maxY {
            searchFrame.origin.y = screenFrame.maxY - searchHeight - 10
        }

        return searchFrame
    }

    func hideSearch() {
        orderOut(nil)
        alphaValue = 1
        presentation.showsTriggerHint = false
        searchField.stringValue = ""
        previewCoordinator?.searchQuery = ""
    }

    func updateSearchText(_ text: String) {
        guard searchField.stringValue != text else { return }
        if !text.isEmpty, presentation.showsTriggerHint {
            presentation.showsTriggerHint = false
            updatePlaceholder()
        }
        searchField.stringValue = text
        if let editor = searchField.currentEditor() {
            editor.selectedRange = NSRange(location: text.count, length: 0)
        }
    }

    func focusSearchField() {
        guard presentation.showsSearchField else { return }
        presentation.showsTriggerHint = false
        updatePlaceholder()
        makeKeyAndOrderFront(nil)
        DispatchQueue.main.async {
            self.searchField.becomeFirstResponder()
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
