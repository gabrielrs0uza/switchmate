import SwiftUI

struct DynamicWindowFrameModifier: ViewModifier {
    let allowDynamicSizing: Bool
    let dimensions: WindowPreviewHoverContainer.WindowDimensions

    func body(content: Content) -> some View {
        if allowDynamicSizing {
            content
                .frame(
                    width: dimensions.size.width > 0 ? dimensions.size.width : nil,
                    height: dimensions.size.height > 0 ? dimensions.size.height : nil,
                    alignment: .center
                )
                .frame(maxWidth: dimensions.maxDimensions.width, maxHeight: dimensions.maxDimensions.height)
        } else {
            content
                .frame(width: max(dimensions.size.width, 50),
                       height: dimensions.size.height,
                       alignment: .center)
                .frame(maxWidth: dimensions.maxDimensions.width, maxHeight: dimensions.maxDimensions.height)
        }
    }
}

extension View {
    func dynamicWindowFrame(
        allowDynamicSizing: Bool,
        dimensions: WindowPreviewHoverContainer.WindowDimensions
    ) -> some View {
        modifier(DynamicWindowFrameModifier(
            allowDynamicSizing: allowDynamicSizing,
            dimensions: dimensions
        ))
    }
}
