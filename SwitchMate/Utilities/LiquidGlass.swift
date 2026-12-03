import QuartzCore
import SwiftUI

// Oversized on purpose: the OS getters write the runtime type's full size into this buffer, so it must never shrink below it.
private struct PrivateGlassStorage {
    private typealias Block = (UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64)
    private var storage: (Block, Block)
}

@available(macOS 26.0, *)
@_weakLinked
@_silgen_name("$s7SwiftUI5GlassV8explicitAcA01_C0V_tcfC")
private func privateGlassInit(explicit variant: PrivateGlassStorage) -> Glass

@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV8monogramACvgZ") private func glassMonogram() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV5loupeACvgZ") private func glassLoupe() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV7regularACvgZ") private func glassRegular() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV8keyboardACvgZ") private func glassKeyboard() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV8appIconsACvgZ") private func glassAppIcons() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV8avplayerACvgZ") private func glassAVPlayer() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV4dockACvgZ") private func glassDock() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV5clearACvgZ") private func glassClear() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV13controlCenterACvgZ") private func glassControlCenter() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV11siriSnippetACvgZ") private func glassSiriSnippet() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV6cameraACvgZ") private func glassCamera() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV18notificationCenterACvgZ") private func glassNotificationCenter() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV16cartouchePopoverACvgZ") private func glassCartouchePopover() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV4siriACvgZ") private func glassSiri() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV7sidebarACvgZ") private func glassSidebar() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV4menuACvgZ") private func glassMenu() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV7widgetsACvgZ") private func glassWidgets() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV11focusBorderACvgZ") private func glassFocusBorder() -> PrivateGlassStorage
@_weakLinked @_silgen_name("$s7SwiftUI6_GlassV14VariantOptionsV21forceActiveAppearanceAEvgZ") private func glassForceActiveAppearanceOption() -> PrivateGlassStorage

@available(macOS 26.0, *)
enum LiquidGlass {
    private struct Variant {
        let flavor: DockLiquidGlassFlavor
        let symbol: String
        let getter: () -> PrivateGlassStorage
    }

    private static let privateGlassTypeName = "7SwiftUI6_GlassV"
    private static let explicitGlassInitSymbol = "$s7SwiftUI5GlassV8explicitAcA01_C0V_tcfC"
    private static let focusBorderSymbol = "$s7SwiftUI6_GlassV11focusBorderACvgZ"
    private static let forceActiveAppearanceSymbol = "$s7SwiftUI6_GlassV14VariantOptionsV21forceActiveAppearanceAEvgZ"
    private static let disableOuterRefractionSymbol = "$s7SwiftUI6_GlassV14VariantOptionsV22disableOuterRefractionAEvgZ"
    private static let disableEdgeBleedSymbol = "$s7SwiftUI6_GlassV14VariantOptionsV16disableEdgeBleedAEvgZ"
    private static let forceSubduedSymbol = "$s7SwiftUI6_GlassV14VariantOptionsV12forceSubduedAEvgZ"

    /// Every flavor, ordered by how much of the backdrop shows through (measured on macOS 27 as
    /// stripe contrast under the glass, clearest first). Used to find the nearest Clarity step for
    /// a flavor saved by an older build.
    private static let opacityOrdered: [Variant] = [
        Variant(flavor: .loupe, symbol: "$s7SwiftUI6_GlassV5loupeACvgZ", getter: glassLoupe),
        Variant(flavor: .monogram, symbol: "$s7SwiftUI6_GlassV8monogramACvgZ", getter: glassMonogram),
        Variant(flavor: .dock, symbol: "$s7SwiftUI6_GlassV4dockACvgZ", getter: glassDock),
        Variant(flavor: .controlCenter, symbol: "$s7SwiftUI6_GlassV13controlCenterACvgZ", getter: glassControlCenter),
        Variant(flavor: .clearGlass, symbol: "$s7SwiftUI6_GlassV5clearACvgZ", getter: glassClear),
        Variant(flavor: .avPlayer, symbol: "$s7SwiftUI6_GlassV8avplayerACvgZ", getter: glassAVPlayer),
        Variant(flavor: .widgets, symbol: "$s7SwiftUI6_GlassV7widgetsACvgZ", getter: glassWidgets),
        Variant(flavor: .appIcons, symbol: "$s7SwiftUI6_GlassV8appIconsACvgZ", getter: glassAppIcons),
        Variant(flavor: .camera, symbol: "$s7SwiftUI6_GlassV6cameraACvgZ", getter: glassCamera),
        Variant(flavor: .keyboard, symbol: "$s7SwiftUI6_GlassV8keyboardACvgZ", getter: glassKeyboard),
        Variant(flavor: .cartouchePopover, symbol: "$s7SwiftUI6_GlassV16cartouchePopoverACvgZ", getter: glassCartouchePopover),
        Variant(flavor: .regular, symbol: "$s7SwiftUI6_GlassV7regularACvgZ", getter: glassRegular),
        Variant(flavor: .notificationCenter, symbol: "$s7SwiftUI6_GlassV18notificationCenterACvgZ", getter: glassNotificationCenter),
        Variant(flavor: .menu, symbol: "$s7SwiftUI6_GlassV4menuACvgZ", getter: glassMenu),
        Variant(flavor: .sidebar, symbol: "$s7SwiftUI6_GlassV7sidebarACvgZ", getter: glassSidebar),
        Variant(flavor: .siri, symbol: "$s7SwiftUI6_GlassV4siriACvgZ", getter: glassSiri),
        Variant(flavor: .siriSnippet, symbol: "$s7SwiftUI6_GlassV11siriSnippetACvgZ", getter: glassSiriSnippet),
    ]

    /// The Clarity slider's steps, clearest first. Of the 17 flavors only these look different from
    /// their neighbours and get steadily more frosted; the rest duplicate a step (clear = avPlayer;
    /// sidebar = regular = menu = notificationCenter = cartouchePopover), add a dark tint (widgets,
    /// appIcons, camera, keyboard, siri) or fringe colors (loupe).
    static let clarityScale: [DockLiquidGlassFlavor] = [.monogram, .dock, .clearGlass, .cartouchePopover, .siriSnippet]

    /// Whether Refraction changes this flavor. The clearest step is nothing but a lens: no option
    /// flattens it (each one measured on macOS 27 either leaves it untouched or adds a scrim).
    static func refractionAdjustable(for flavor: DockLiquidGlassFlavor) -> Bool {
        guard supportsRefractionControl else { return false }
        let index = sliderIndex(for: flavor)
        return availableFlavors.indices.contains(index) && availableFlavors[index] != .monogram
    }

    private static func resolvable(_ symbol: String) -> Bool {
        dlsym(dlopen(nil, RTLD_NOW), symbol) != nil
    }

    private static func runtimeTypeFits<T>(_ typeName: String, in _: T.Type) -> Bool {
        guard let runtimeType = _typeByName(typeName) else { return false }
        func fits<U>(_: U.Type) -> Bool {
            MemoryLayout<U>.size > 32
                && MemoryLayout<U>.size <= MemoryLayout<T>.size
                && MemoryLayout<U>.alignment <= MemoryLayout<T>.alignment
        }
        return _openExistential(runtimeType, do: fits)
    }

    static let usesModernPipeline: Bool = {
        guard #available(macOS 27.0, *) else { return false }
        return supportsModernGlass && !availableFlavors.isEmpty
    }()

    static let availableFlavors: [DockLiquidGlassFlavor] = {
        guard supportsModernGlass else { return [] }
        return clarityScale.filter { flavor in
            opacityOrdered.contains { $0.flavor == flavor && resolvable($0.symbol) }
        }
    }()

    private static let supportsModernGlass: Bool = runtimeTypeFits(privateGlassTypeName, in: PrivateGlassStorage.self)
        && resolvable(explicitGlassInitSymbol)

    static func sliderIndex(for flavor: DockLiquidGlassFlavor) -> Int {
        if let index = availableFlavors.firstIndex(of: flavor) { return index }
        guard let targetPosition = opacityOrdered.firstIndex(where: { $0.flavor == flavor }) else {
            return availableFlavors.count / 2
        }
        var bestIndex = availableFlavors.count / 2
        var bestDistance = Int.max
        for (index, candidate) in availableFlavors.enumerated() {
            guard let position = opacityOrdered.firstIndex(where: { $0.flavor == candidate }) else { continue }
            let distance = abs(position - targetPosition)
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        return bestIndex
    }

    private struct GlassKey: Hashable {
        let flavor: DockLiquidGlassFlavor
        let refraction: Bool
    }

    @MainActor private static var glassCache: [GlassKey: Glass] = [:]
    @MainActor private static var borderGlassCache: Glass?

    private struct VariantOptionsLayout {
        let addedOptionsOffset: Int
        let removedOptionsOffset: Int

        func adding(_ bits: UInt64, to storage: PrivateGlassStorage) -> PrivateGlassStorage {
            var patched = storage
            withUnsafeMutableBytes(of: &patched) { raw in
                let added = raw.load(fromByteOffset: addedOptionsOffset, as: UInt64.self)
                let removed = raw.load(fromByteOffset: removedOptionsOffset, as: UInt64.self)
                raw.storeBytes(of: added | bits, toByteOffset: addedOptionsOffset, as: UInt64.self)
                raw.storeBytes(of: removed & ~bits, toByteOffset: removedOptionsOffset, as: UInt64.self)
            }
            return patched
        }
    }

    private static let forceActiveAppearanceBit = variantOptionBit(forceActiveAppearanceSymbol, glassForceActiveAppearanceOption)

    /// Bits that turn the lens off. `forceSubdued` does the visible work (measured on macOS 27: it
    /// drops the bent edges and the bright rim, leaving soft frosted glass); the two edge options
    /// barely change a pixel alone but keep the edge flat where the subdued look still bends it.
    /// Resolved dynamically via `dlsym` so Xcode 26 SDKs (which don't declare these macOS 27
    /// symbols in their TBD) still link cleanly while macOS 27 resolves them at runtime.
    private static let refractionOffBits: UInt64 = [
        dynamicVariantOptionBit(forceSubduedSymbol),
        dynamicVariantOptionBit(disableOuterRefractionSymbol),
        dynamicVariantOptionBit(disableEdgeBleedSymbol),
    ].compactMap { $0 }.reduce(0, |)

    /// Whether the Refraction setting can change the glass on this system.
    static var supportsRefractionControl: Bool {
        usesModernPipeline && variantOptionsLayout != nil && refractionOffBits != 0
    }

    private static func dynamicVariantOptionBit(_ symbol: String) -> UInt64? {
        guard let ptr = dlsym(dlopen(nil, RTLD_NOW), symbol) else { return nil }
        // Use a 128-byte C struct (`CATransform3D`) with `@convention(c)` so both arm64 (`x8`)
        // and x86_64 (`rdi`) pass an indirect return buffer matching Swift's resilient getter ABI
        // without hitting Swift 6.4 Release WMO's `@convention(thin)` IRGen crash.
        let getter = unsafeBitCast(ptr, to: (@convention(c) () -> CATransform3D).self)
        let bit = withUnsafeBytes(of: getter()) { $0.load(as: UInt64.self) }
        return bit.nonzeroBitCount == 1 ? bit : nil
    }

    private static func variantOptionBit(_ symbol: String, _ getter: () -> PrivateGlassStorage) -> UInt64? {
        guard resolvable(symbol) else { return nil }
        let bit = withUnsafeBytes(of: getter()) { $0.load(as: UInt64.self) }
        return bit.nonzeroBitCount == 1 ? bit : nil
    }

    private static let variantOptionsLayout: VariantOptionsLayout? = {
        guard supportsModernGlass, let bit = forceActiveAppearanceBit,
              let glassType = _typeByName(privateGlassTypeName),
              let probe = opacityOrdered.first(where: { resolvable($0.symbol) })?.getter(),
              let offsets = variantOptionOffsets(of: probe, glassType: glassType)
        else { return nil }
        let layout = VariantOptionsLayout(addedOptionsOffset: offsets.added, removedOptionsOffset: offsets.removed)
        let variant = Mirror(reflecting: reflectedGlass(layout.adding(bit, to: probe), glassType: glassType)).descendant("variant")
        guard let variant,
              let added = Mirror(reflecting: variant).descendant("addedOptions", "rawValue") as? Int,
              let removed = Mirror(reflecting: variant).descendant("removedOptions", "rawValue") as? Int,
              UInt64(bitPattern: Int64(added)) & bit != 0,
              UInt64(bitPattern: Int64(removed)) & bit == 0
        else { return nil }
        return layout
    }()

    private static func reflectedGlass(_ storage: PrivateGlassStorage, glassType: Any.Type) -> Any {
        func load<T>(_: T.Type) -> Any {
            withUnsafeBytes(of: storage) { $0.load(as: T.self) }
        }
        return _openExistential(glassType, do: load)
    }

    private static func variantOptionOffsets(of storage: PrivateGlassStorage, glassType: Any.Type) -> (added: Int, removed: Int)? {
        guard let variantField = Mirror(reflecting: reflectedGlass(storage, glassType: glassType)).children.first,
              variantField.label == "variant"
        else { return nil }
        func layout<T>(_: T.Type) -> (size: Int, alignment: Int) {
            (MemoryLayout<T>.size, MemoryLayout<T>.alignment)
        }
        var offset = 0
        var optionOffsets: [String: Int] = [:]
        for field in Mirror(reflecting: variantField.value).children {
            let fieldLayout = _openExistential(type(of: field.value), do: layout)
            offset = (offset + fieldLayout.alignment - 1) / fieldLayout.alignment * fieldLayout.alignment
            if let label = field.label, fieldLayout.size == MemoryLayout<UInt64>.size {
                optionOffsets[label] = offset
            }
            offset += fieldLayout.size
        }
        guard offset == _openExistential(type(of: variantField.value), do: layout).size,
              let added = optionOffsets["addedOptions"],
              let removed = optionOffsets["removedOptions"],
              max(added, removed) + MemoryLayout<UInt64>.size <= MemoryLayout<PrivateGlassStorage>.size
        else { return nil }
        return (added, removed)
    }

    /// The switcher panel and Settings are both key windows, so the active look is always forced:
    /// the glass then looks the same wherever it is drawn, and only `refraction` changes it.
    private static func makeGlass(_ storage: PrivateGlassStorage, refraction: Bool) -> Glass {
        var bits: UInt64 = forceActiveAppearanceBit ?? 0
        if !refraction { bits |= refractionOffBits }
        guard bits != 0, let variantOptionsLayout else {
            return privateGlassInit(explicit: storage)
        }
        return privateGlassInit(explicit: variantOptionsLayout.adding(bits, to: storage))
    }

    private static let focusBorderResolvable: Bool = resolvable(focusBorderSymbol)

    /// The bright rim drawn over the switcher panel while Refraction is on.
    @MainActor
    static func borderGlass() -> Glass? {
        if let borderGlassCache { return borderGlassCache }
        guard usesModernPipeline, focusBorderResolvable else { return nil }
        let glass = makeGlass(glassFocusBorder(), refraction: true)
        borderGlassCache = glass
        return glass
    }

    @MainActor
    static func glass(for flavor: DockLiquidGlassFlavor, refraction: Bool = true) -> Glass? {
        guard usesModernPipeline else { return nil }
        let index = sliderIndex(for: flavor)
        guard availableFlavors.indices.contains(index) else { return nil }
        let key = GlassKey(flavor: availableFlavors[index], refraction: refraction)
        if let cached = glassCache[key] { return cached }
        guard let variant = opacityOrdered.first(where: { $0.flavor == key.flavor }) else { return nil }
        let glass = makeGlass(variant.getter(), refraction: refraction)
        glassCache[key] = glass
        return glass
    }
}
