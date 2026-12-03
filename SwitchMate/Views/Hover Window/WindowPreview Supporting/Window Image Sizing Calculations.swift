import Cocoa
import Defaults

// Holds logic related to precomputing image thumbnail sizes
extension WindowPreviewHoverContainer {
    struct WindowDimensions: Equatable {
        let size: CGSize
        let maxDimensions: CGSize
    }

    static let dynamicSwitcherMinimumImageWidth: CGFloat = 50
    static let dynamicSwitcherMinimumCardWidth: CGFloat = 240

    /// The largest card image box the switcher may use, derived from the size settings.
    static func calculateOverallMaxDimensions(windows: [WindowInfo]) -> CGPoint {
        guard Defaults[.allowDynamicImageSizing] else {
            return CGPoint(x: Defaults[.previewWidth], y: Defaults[.previewHeight])
        }

        let maxHeight = max(1, Defaults[.previewHeight])
        let maxWidth = max(1, Defaults[.previewWidth])
        let minImageWidth = min(maxWidth, dynamicSwitcherMinimumImageWidth)
        let minCardWidth = min(maxWidth, dynamicSwitcherMinimumCardWidth)

        var widestWindow = minImageWidth
        for window in windows {
            guard let cgImage = window.image else { continue }
            let aspectRatio = CGFloat(cgImage.width) / CGFloat(cgImage.height)
            let width = min(max(maxHeight * aspectRatio, minImageWidth), maxWidth)
            widestWindow = max(widestWindow, width)
        }

        return CGPoint(x: max(1, min(max(widestWindow, minCardWidth), maxWidth)), y: maxHeight)
    }

    static func precomputeWindowDimensions(
        windows: [WindowInfo],
        overallMaxDimensions: CGPoint
    ) -> [Int: WindowDimensions] {
        var dimensionsMap: [Int: WindowDimensions] = [:]

        guard Defaults[.allowDynamicImageSizing] else {
            let fixedSize = CGSize(width: Defaults[.previewWidth], height: Defaults[.previewHeight])
            for index in windows.indices {
                dimensionsMap[index] = WindowDimensions(size: fixedSize, maxDimensions: fixedSize)
            }
            return dimensionsMap
        }

        // Rows share one height; each card takes the width its image needs at that height.
        let maxDims = CGSize(width: overallMaxDimensions.x, height: overallMaxDimensions.y)
        let minImageWidth = min(maxDims.width, dynamicSwitcherMinimumImageWidth)

        for (index, window) in windows.enumerated() {
            if let cgImage = window.image {
                let aspectRatio = CGFloat(cgImage.width) / CGFloat(cgImage.height)
                let width = min(max(maxDims.height * aspectRatio, minImageWidth), maxDims.width)
                dimensionsMap[index] = WindowDimensions(
                    size: CGSize(width: width, height: maxDims.height),
                    maxDimensions: maxDims
                )
            } else {
                let compactRowHeight: CGFloat = 36
                let fallbackSize = CGSize(width: min(300, maxDims.width), height: compactRowHeight)
                dimensionsMap[index] = WindowDimensions(size: fallbackSize, maxDimensions: maxDims)
            }
        }

        return dimensionsMap
    }

    func getDimensions(for index: Int, dimensionsMap: [Int: WindowDimensions]) -> WindowDimensions {
        let fallback = WindowDimensions(
            size: CGSize(width: 100, height: 100),
            maxDimensions: CGSize(width: 100, height: 100)
        )
        guard index >= 0, index < previewStateCoordinator.windows.count else {
            return fallback
        }
        return dimensionsMap[index] ?? fallback
    }

    // MARK: - Layout grid

    /// Gap between cards for each switcher layout.
    static func cardSpacing(for layout: WindowSwitcherLayout) -> CGFloat {
        switch layout {
        case .thumbnails: HoverContainerPadding.itemSpacing
        case .compactList: 4
        case .appIcons: WindowSwitcherLayout.appIconCardSpacing
        }
    }

    /// The cell `calculateEffectiveMaxColumnsAndRows` fits on screen. Thumbnails and the compact
    /// list use the preview size; App Icons cards have a fixed size and a tighter gap, which is
    /// folded into the cell because the column count assumes `HoverContainerPadding.itemSpacing`.
    static func gridCellDimensions(for layout: WindowSwitcherLayout, previewDimensions: CGPoint) -> CGPoint {
        guard layout == .appIcons else { return previewDimensions }
        let size = WindowSwitcherLayout.appIconCardSize
        let spacingDelta = WindowSwitcherLayout.appIconCardSpacing - HoverContainerPadding.itemSpacing
        return CGPoint(x: size.width + spacingDelta, y: size.height + spacingDelta)
    }

    // MARK: - Helper Functions

    /// Calculates how many columns and rows the switcher grid may use on a screen.
    /// - Parameters:
    ///   - bestGuessMonitor: The screen to calculate for
    ///   - overallMaxDimensions: The maximum preview dimensions (width and height)
    ///   - switcherMaxRows: User setting for the grid limit along the scroll axis
    ///   - totalItems: Total number of items to display
    /// - Returns: Tuple of (maxColumns, maxRows)
    static func calculateEffectiveMaxColumnsAndRows(
        bestGuessMonitor: NSScreen,
        overallMaxDimensions: CGPoint,
        switcherMaxRows: Int,
        totalItems: Int? = nil
    ) -> (maxColumns: Int, maxRows: Int) {
        let screenWidth = bestGuessMonitor.visibleFrame.width
        let screenHeight = bestGuessMonitor.visibleFrame.height
        let itemSpacing = HoverContainerPadding.itemSpacing
        let globalPadding = HoverContainerPadding.totalPerSide() * 2

        let previewWidth = overallMaxDimensions.x
        let previewHeight = overallMaxDimensions.y

        let calculatedMaxColumns = max(1, Int((screenWidth - globalPadding + itemSpacing) / (previewWidth + itemSpacing)))
        let calculatedMaxRows = max(1, Int((screenHeight - globalPadding + itemSpacing) / (previewHeight + itemSpacing)))

        if Defaults[.windowSwitcherScrollDirection] == .vertical {
            let columns = Defaults[.switcherIgnoreScreenLimit] ? switcherMaxRows : min(switcherMaxRows, calculatedMaxColumns)
            return (columns, calculatedMaxRows)
        }

        if let totalItems, totalItems <= calculatedMaxColumns {
            return (calculatedMaxColumns, 1)
        }
        return (calculatedMaxColumns, switcherMaxRows)
    }

    /// Organizes items into rows, filled left to right.
    /// - Parameters:
    ///   - items: Array of items to chunk
    ///   - maxColumns: Maximum items per row
    ///   - maxRows: Maximum rows the items are balanced across
    ///   - fillToLimit: If true, every row takes `maxColumns` items instead of balancing across rows
    /// - Returns: Array of rows
    static func chunkArray<T>(
        items: [T],
        maxColumns: Int,
        maxRows: Int,
        fillToLimit: Bool = false
    ) -> [[T]] {
        let totalItems = items.count

        guard totalItems > 0, maxColumns > 0, maxRows > 0 else {
            return []
        }

        let itemsPerRow: Int
        if fillToLimit {
            itemsPerRow = maxColumns
        } else {
            let actualRowsNeeded = min(maxRows, Int(ceil(Double(totalItems) / Double(maxColumns))))
            itemsPerRow = Int(ceil(Double(totalItems) / Double(actualRowsNeeded)))
        }

        var chunks: [[T]] = []
        var startIndex = 0
        while startIndex < totalItems {
            let endIndex = min(startIndex + itemsPerRow, totalItems)
            chunks.append(Array(items[startIndex ..< endIndex]))
            startIndex = endIndex
        }
        return chunks
    }

    /// Navigates the window switcher grid
    /// - Returns: New index after navigation
    static func navigateWindowSwitcher(
        from currentIndex: Int,
        direction: ArrowDirection,
        totalItems: Int
    ) -> Int {
        guard let coordinator = SharedPreviewWindowCoordinator.activeInstance?.windowSwitcherCoordinator else {
            let delta = (direction == .right || direction == .down) ? 1 : -1
            return (currentIndex + delta + totalItems) % totalItems
        }

        let bestGuessMonitor = NSScreen.main ?? NSScreen.screens.first!
        let layout = WindowSwitcherLayout.current(
            hasScreenRecordingPermission: SharedPreviewWindowCoordinator.activeInstance?.hasScreenRecordingPermission ?? true,
            windowCount: coordinator.windows.count
        )
        let (maxColumns, maxRows) = calculateEffectiveMaxColumnsAndRows(
            bestGuessMonitor: bestGuessMonitor,
            overallMaxDimensions: gridCellDimensions(for: layout, previewDimensions: coordinator.dimensionState.overallMaxPreviewDimension),
            switcherMaxRows: Defaults[.switcherMaxRows],
            totalItems: totalItems
        )

        return navigateInGrid(
            from: currentIndex,
            direction: direction,
            totalItems: totalItems,
            maxColumns: maxColumns,
            maxRows: maxRows,
            fillToLimit: Defaults[.windowSwitcherScrollDirection] == .vertical
        )
    }

    /// Navigates in a 2D grid of rows
    /// - Returns: New flat index after navigation
    static func navigateInGrid(
        from currentIndex: Int,
        direction: ArrowDirection,
        totalItems: Int,
        maxColumns: Int,
        maxRows: Int,
        fillToLimit: Bool = false
    ) -> Int {
        guard totalItems > 0, currentIndex >= 0, currentIndex < totalItems else {
            return currentIndex
        }

        let chunks = chunkArray(items: Array(0 ..< totalItems), maxColumns: maxColumns, maxRows: maxRows, fillToLimit: fillToLimit)

        var currentChunkIndex = 0
        var currentPositionInChunk = 0

        for (chunkIdx, chunk) in chunks.enumerated() {
            if let posInChunk = chunk.firstIndex(of: currentIndex) {
                currentChunkIndex = chunkIdx
                currentPositionInChunk = posInChunk
                break
            }
        }

        var targetChunkIndex = currentChunkIndex
        var targetPositionInChunk = currentPositionInChunk

        switch direction {
        case .left:
            targetPositionInChunk -= 1
            if targetPositionInChunk < 0 {
                targetChunkIndex = (currentChunkIndex - 1 + chunks.count) % chunks.count
                targetPositionInChunk = chunks[targetChunkIndex].count - 1
            }
        case .right:
            targetPositionInChunk += 1
            if targetPositionInChunk >= chunks[currentChunkIndex].count {
                targetChunkIndex = (currentChunkIndex + 1) % chunks.count
                targetPositionInChunk = 0
            }
        case .up:
            targetChunkIndex = (currentChunkIndex - 1 + chunks.count) % chunks.count
            targetPositionInChunk = min(currentPositionInChunk, chunks[targetChunkIndex].count - 1)
        case .down:
            targetChunkIndex = (currentChunkIndex + 1) % chunks.count
            targetPositionInChunk = min(currentPositionInChunk, chunks[targetChunkIndex].count - 1)
        }

        return chunks[targetChunkIndex][targetPositionInChunk]
    }
}
