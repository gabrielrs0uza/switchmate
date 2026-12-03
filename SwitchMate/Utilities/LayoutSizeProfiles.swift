import Defaults
import Foundation

/// Density and app icon size are kept separately for each switcher layout: a list wants
/// different spacing and icons than a grid of thumbnails, and changing one layout used to
/// change the others.
///
/// The renderer keeps reading `globalPaddingMultiplier` and `switcherAppIconScale`, which hold
/// the values of the layout in use. Picking a layout loads its saved values into them, and any
/// change to them (Settings or the CLI) is saved for that layout only.
enum LayoutSizeProfiles {
    struct Sizes: Equatable {
        var paddingMultiplier: Double
        var appIconScale: Double
    }

    struct Store: Equatable {
        var paddingMultipliers: [String: Double]
        var appIconScales: [String: Double]

        func sizes(for layout: WindowSwitcherLayout) -> Sizes? {
            guard let padding = paddingMultipliers[layout.rawValue],
                  let scale = appIconScales[layout.rawValue] else { return nil }
            return Sizes(paddingMultiplier: padding, appIconScale: scale)
        }

        mutating func save(_ sizes: Sizes, for layout: WindowSwitcherLayout) {
            paddingMultipliers[layout.rawValue] = sizes.paddingMultiplier
            appIconScales[layout.rawValue] = sizes.appIconScale
        }

        /// Gives every layout without saved values the values in use now, so the first time
        /// layouts are kept apart nothing looks different.
        mutating func seedMissing(with sizes: Sizes) {
            for layout in WindowSwitcherLayout.allCases where self.sizes(for: layout) == nil {
                save(sizes, for: layout)
            }
        }
    }

    // MARK: Live sync

    private static var observations: [Defaults.Observation] = []

    private static var store: Store {
        get { Store(paddingMultipliers: Defaults[.layoutPaddingMultipliers], appIconScales: Defaults[.layoutAppIconScales]) }
        set {
            if Defaults[.layoutPaddingMultipliers] != newValue.paddingMultipliers {
                Defaults[.layoutPaddingMultipliers] = newValue.paddingMultipliers
            }
            if Defaults[.layoutAppIconScales] != newValue.appIconScales {
                Defaults[.layoutAppIconScales] = newValue.appIconScales
            }
        }
    }

    private static var activeSizes: Sizes {
        get { Sizes(paddingMultiplier: Double(Defaults[.globalPaddingMultiplier]), appIconScale: Double(Defaults[.switcherAppIconScale])) }
        set {
            if Double(Defaults[.globalPaddingMultiplier]) != newValue.paddingMultiplier {
                Defaults[.globalPaddingMultiplier] = CGFloat(newValue.paddingMultiplier)
            }
            if Double(Defaults[.switcherAppIconScale]) != newValue.appIconScale {
                Defaults[.switcherAppIconScale] = CGFloat(newValue.appIconScale)
            }
        }
    }

    /// Starts keeping the values apart. Call once at launch.
    static func start() {
        guard observations.isEmpty else { return }
        var seeded = store
        seeded.seedMissing(with: activeSizes)
        store = seeded

        // The observers run as the change is made, so the layout read there is the one that was
        // in use, even when a value change and a layout switch arrive back to back.
        observations.append(Defaults.observe(.windowSwitcherLayout, options: []) { change in
            DispatchQueue.main.async { load(change.newValue) }
        })
        observations.append(Defaults.observe(keys: .globalPaddingMultiplier, .switcherAppIconScale, options: []) {
            let layout = Defaults[.windowSwitcherLayout]
            let sizes = activeSizes
            DispatchQueue.main.async { save(sizes, for: layout) }
        })
        load(Defaults[.windowSwitcherLayout])
    }

    private static func load(_ layout: WindowSwitcherLayout) {
        if let sizes = store.sizes(for: layout) {
            activeSizes = sizes
        } else {
            save(activeSizes, for: layout)
        }
    }

    private static func save(_ sizes: Sizes, for layout: WindowSwitcherLayout) {
        var updated = store
        updated.save(sizes, for: layout)
        store = updated
    }
}
