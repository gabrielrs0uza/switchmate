import Cocoa
import Defaults
import ScreenCaptureKit
import SwiftUI

/// Pure freshness & write-guard rules for window thumbnail caching and Mission Control protection.
enum ThumbnailCachePolicy {
    /// Debounce delay after a Space switch before refreshing on-screen thumbnails,
    /// allowing macOS Space transition animations to finish so windows are at full size.
    static let postTransitionRefreshDelay: TimeInterval = 0.4

    enum LookupDecision: Equatable {
        /// Cached image is valid within `screenCaptureCacheLifespan` and was not skipped during Mission Control.
        case useCached
        /// No usable cached image, expired past `screenCaptureCacheLifespan`, skipped during Mission Control, or forced refresh.
        case captureRequired
    }

    static func evaluate(
        hasCachedImage: Bool,
        imageAge: TimeInterval,
        isDirty: Bool,
        hardCacheLifespan: TimeInterval,
        forceRefresh: Bool = false
    ) -> LookupDecision {
        if forceRefresh {
            return .captureRequired
        }
        guard hasCachedImage else {
            return .captureRequired
        }
        if isDirty {
            return .captureRequired
        }
        let effectiveHardLifespan = max(0, hardCacheLifespan)
        if effectiveHardLifespan == 0 || imageAge > effectiveHardLifespan {
            return .captureRequired
        }
        return .useCached
    }

    enum CacheWriteDecision: Equatable {
        /// Accept the new image, update `imageCapturedTime`, and clear `needsImageRefresh`.
        case acceptNewImage
        /// Keep the existing cached image and its timestamp untouched.
        case preserveExistingImage
        /// Reject the incoming image and leave the entry without an image.
        case dropNewImage
    }

    static func evaluateCacheWrite(
        hasExistingImage: Bool,
        newImageSize: CGSize?,
        minUsableDimension: CGFloat = 10,
        isMissionControlActive: Bool
    ) -> CacheWriteDecision {
        if isMissionControlActive {
            return hasExistingImage ? .preserveExistingImage : .dropNewImage
        }
        let newImageIsUsable: Bool = if let size = newImageSize {
            size.width >= minUsableDimension && size.height >= minUsableDimension
        } else {
            false
        }
        if newImageIsUsable {
            return .acceptNewImage
        }
        return hasExistingImage ? .preserveExistingImage : .dropNewImage
    }
}

class SpaceWindowCacheManager {
    private var windowCache: [pid_t: Set<WindowInfo>] = [:]
    private let cacheLock = NSLock()

    private var pendingRemoved: [WindowInfo] = []
    private var pendingAdded: [WindowInfo] = []
    private var pendingUpdated: [WindowInfo] = []
    private var flushScheduled = false

    private func enqueueCoordinatorChanges(removed: Set<WindowInfo> = [], added: Set<WindowInfo> = [], updated: [WindowInfo] = []) {
        guard !removed.isEmpty || !added.isEmpty || !updated.isEmpty else { return }
        pendingRemoved.append(contentsOf: removed)
        pendingAdded.append(contentsOf: added)
        pendingUpdated.append(contentsOf: updated)
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.flushCoordinatorChanges()
        }
    }

    private func takePendingCoordinatorChanges() -> (removed: [WindowInfo], added: [WindowInfo], updated: [WindowInfo]) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        let batch = (pendingRemoved, pendingAdded, pendingUpdated)
        pendingRemoved.removeAll()
        pendingAdded.removeAll()
        pendingUpdated.removeAll()
        flushScheduled = false
        return batch
    }

    private func flushCoordinatorChanges() {
        let batch = takePendingCoordinatorChanges()
        guard let coordinator = SharedPreviewWindowCoordinator.activeInstance?.windowSwitcherCoordinator else { return }
        MainActor.assumeIsolated {
            coordinator.applyCacheChanges(removed: batch.removed, added: batch.added, updated: batch.updated)
        }
    }

    private func notifyCoordinatorOfRemovedWindows(_ removedWindows: Set<WindowInfo>) {
        enqueueCoordinatorChanges(removed: removedWindows)
    }

    private func notifyCoordinatorOfAddedWindows(_ addedWindows: Set<WindowInfo>) {
        enqueueCoordinatorChanges(added: addedWindows)
    }

    private func notifyCoordinatorOfUpdatedWindows(_ updatedWindows: [WindowInfo]) {
        enqueueCoordinatorChanges(updated: updatedWindows)
    }

    func readCache(pid: pid_t) -> Set<WindowInfo> {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return windowCache[pid] ?? []
    }

    func writeCache(pid: pid_t, windowSet: Set<WindowInfo>) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        let oldWindowSet = windowCache[pid] ?? []
        windowCache[pid] = windowSet


        let oldWindowIDs = Set(oldWindowSet.map(\.id))
        let newWindowIDs = Set(windowSet.map(\.id))

        let removedWindowIDs = oldWindowIDs.subtracting(newWindowIDs)
        let removedWindows = oldWindowSet.filter { removedWindowIDs.contains($0.id) }
        notifyCoordinatorOfRemovedWindows(Set(removedWindows))

        let addedWindowIDs = newWindowIDs.subtracting(oldWindowIDs)
        let addedWindows = windowSet.filter { addedWindowIDs.contains($0.id) }
        notifyCoordinatorOfAddedWindows(Set(addedWindows))

        let persistingWindowIDs = oldWindowIDs.intersection(newWindowIDs)
        var updatedWindows: [WindowInfo] = []

        for windowID in persistingWindowIDs {
            if let oldWindow = oldWindowSet.first(where: { $0.id == windowID }),
               let newWindow = windowSet.first(where: { $0.id == windowID }),
               oldWindow != newWindow || oldWindow.viewSnapshot != newWindow.viewSnapshot
            {
                updatedWindows.append(newWindow)
            }
        }

        notifyCoordinatorOfUpdatedWindows(updatedWindows)
    }

    func updateCache(pid: pid_t, update: (inout Set<WindowInfo>) -> Void) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        var currentWindowSet = windowCache[pid] ?? []
        let oldWindowSet = currentWindowSet
        update(&currentWindowSet)
        windowCache[pid] = currentWindowSet


        let oldWindowIDs = Set(oldWindowSet.map(\.id))
        let newWindowIDs = Set(currentWindowSet.map(\.id))

        let removedWindowIDs = oldWindowIDs.subtracting(newWindowIDs)
        let removedWindows = oldWindowSet.filter { removedWindowIDs.contains($0.id) }
        notifyCoordinatorOfRemovedWindows(Set(removedWindows))

        let addedWindowIDs = newWindowIDs.subtracting(oldWindowIDs)
        let addedWindows = currentWindowSet.filter { addedWindowIDs.contains($0.id) }
        notifyCoordinatorOfAddedWindows(Set(addedWindows))

        let persistingWindowIDs = oldWindowIDs.intersection(newWindowIDs)
        var updatedWindows: [WindowInfo] = []

        for windowID in persistingWindowIDs {
            if let oldWindow = oldWindowSet.first(where: { $0.id == windowID }),
               let newWindow = currentWindowSet.first(where: { $0.id == windowID }),
               oldWindow != newWindow || oldWindow.viewSnapshot != newWindow.viewSnapshot
            {
                updatedWindows.append(newWindow)
            }
        }

        notifyCoordinatorOfUpdatedWindows(updatedWindows)
    }

    func removeFromCache(pid: pid_t, windowId: CGWindowID) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if var windowSet = windowCache[pid],
           let windowToRemove = windowSet.first(where: { $0.id == windowId })
        {
            windowSet.remove(windowToRemove)
            if windowSet.isEmpty {
                windowCache.removeValue(forKey: pid)
            } else {
                windowCache[pid] = windowSet
            }
            notifyCoordinatorOfRemovedWindows([windowToRemove])
        }
    }

    func cachedPIDs() -> [pid_t] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return windowCache.keys.filter { !(windowCache[$0]?.isEmpty ?? true) }
    }

    func purgeAll() {
        for pid in cachedPIDs() {
            writeCache(pid: pid, windowSet: [])
        }
    }

    func getAllWindows() -> [WindowInfo] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return Array(windowCache.values.flatMap { $0 }).sorted(by: { $0.lastAccessedTime > $1.lastAccessedTime })
    }

    /// Marks matching cached window(s) for `pid` as needing refresh (e.g., when a capture was skipped
    /// while Mission Control was active) while keeping their current cached images visible until recaptured.
    func markImagesNeedingRefresh(pid: pid_t, windowID: CGWindowID? = nil, axElement: AXUIElement? = nil) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard let windowSet = windowCache[pid], !windowSet.isEmpty else { return }
        var updatedSet = Set<WindowInfo>()
        updatedSet.reserveCapacity(windowSet.count)
        for var window in windowSet {
            let matches = (windowID == nil && axElement == nil)
                || (windowID != nil && window.id == windowID)
                || (axElement != nil && window.axElement == axElement)
            if matches {
                window.needsImageRefresh = true
            }
            updatedSet.insert(window)
        }
        windowCache[pid] = updatedSet
    }
}
