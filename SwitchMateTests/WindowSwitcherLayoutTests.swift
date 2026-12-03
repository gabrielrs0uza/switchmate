import CoreGraphics
@testable import SwitchMate
import Testing

struct WindowSwitcherLayoutTests {
    private func resolve(
        _ layout: WindowSwitcherLayout,
        disableImagePreview: Bool = false,
        permission: Bool = true,
        threshold: Int = 0,
        windows: Int = 5
    ) -> WindowSwitcherLayout {
        layout.resolved(
            disableImagePreview: disableImagePreview,
            hasScreenRecordingPermission: permission,
            compactThreshold: threshold,
            windowCount: windows
        )
    }

    @Test func thumbnailsAreShownWhenWindowImagesAreAvailable() {
        #expect(resolve(.thumbnails) == .thumbnails)
        #expect(resolve(.thumbnails, threshold: 6, windows: 5) == .thumbnails)
    }

    @Test func thumbnailsFallBackToTheCompactList() {
        #expect(resolve(.thumbnails, permission: false) == .compactList)
        #expect(resolve(.thumbnails, disableImagePreview: true) == .compactList)
        #expect(resolve(.thumbnails, threshold: 5, windows: 5) == .compactList)
        #expect(resolve(.thumbnails, threshold: 5, windows: 9) == .compactList)
    }

    @Test func compactListAndAppIconsNeverDependOnWindowImages() {
        for layout in [WindowSwitcherLayout.compactList, .appIcons] {
            #expect(resolve(layout) == layout)
            #expect(resolve(layout, permission: false) == layout)
            #expect(resolve(layout, disableImagePreview: true) == layout)
            #expect(resolve(layout, threshold: 1, windows: 40) == layout)
        }
    }

    @Test func appIconsUseTheirOwnGridCell() {
        let preview = CGPoint(x: 300, y: 187.5)
        #expect(WindowPreviewHoverContainer.gridCellDimensions(for: .thumbnails, previewDimensions: preview) == preview)
        #expect(WindowPreviewHoverContainer.gridCellDimensions(for: .compactList, previewDimensions: preview) == preview)

        // The cell plus the column-count spacing equals a card plus its real gap.
        let cell = WindowPreviewHoverContainer.gridCellDimensions(for: .appIcons, previewDimensions: preview)
        let card = WindowSwitcherLayout.appIconCardSize
        #expect(cell.x + HoverContainerPadding.itemSpacing == card.width + WindowSwitcherLayout.appIconCardSpacing)
        #expect(cell.y + HoverContainerPadding.itemSpacing == card.height + WindowSwitcherLayout.appIconCardSpacing)
        #expect(WindowPreviewHoverContainer.cardSpacing(for: .appIcons) == WindowSwitcherLayout.appIconCardSpacing)
    }

    @Test func layoutsHaveDistinctNames() {
        let names = WindowSwitcherLayout.allCases.map(\.localizedName)
        #expect(Set(names).count == names.count)
        #expect(WindowSwitcherLayout.allCases.map(\.rawValue) == ["thumbnails", "compactList", "appIcons"])
    }
}
