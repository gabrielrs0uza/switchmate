import Combine
import Defaults
import ImageIO
import SwiftUI

struct SettingsMockPreview: View {
    let maxHeight: CGFloat
    /// Steps the highlight through the mock windows so selection colors and hover-only
    /// controls can be seen. Pauses under Reduce Motion, while the pointer is over the
    /// preview and while the window isn't key.
    var cyclesSelection: Bool

    @StateObject private var coordinator: PreviewStateCoordinator

    @State private var wallpaperImage: NSImage? = SettingsWallpaper.cached
    @State private var isPointerInside = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState

    private let cycleTimer = Timer.publish(every: 1.8, on: .main, in: .common).autoconnect()

    init(maxHeight: CGFloat = 200, cyclesSelection: Bool = false) {
        self.maxHeight = maxHeight
        self.cyclesSelection = cyclesSelection
        _coordinator = StateObject(wrappedValue: Self.makeCoordinator(windows: Self.mockWindows))
    }

    private func advanceSelection() {
        guard cyclesSelection, !reduceMotion, !isPointerInside, controlActiveState == .key,
              !coordinator.windows.isEmpty else { return }
        coordinator.setIndex(to: (coordinator.currIndex + 1) % coordinator.windows.count, shouldScroll: false)
    }

    var body: some View {
        if !coordinator.windows.isEmpty {
            WindowPreviewHoverContainer(
                onWindowTap: nil,
                bestGuessMonitor: NSScreen.main!,
                windowSwitcherCoordinator: coordinator,
                mockPreviewActive: true,
                hasScreenRecordingPermission: true
            )
            .allowsHitTesting(false)
            .modifier(ScaledToFit(maxHeight: maxHeight))
            .background {
                GeometryReader { proxy in
                    if let wallpaperImage {
                        Image(nsImage: wallpaperImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                    } else {
                        LinearGradient(
                            colors: [Color(nsColor: .controlAccentColor).opacity(0.35), .teal.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
                // `clipped()` only clips drawing: the filled wallpaper still hit-tests at its full
                // size, which in the pinned header reached over the first settings section.
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onAppear {
                SettingsWallpaper.load { wallpaperImage = $0 }
            }
            .onHover { isPointerInside = $0 }
            .onReceive(cycleTimer) { _ in advanceSelection() }
        }
    }

    private static var cachedMockWindows: [WindowInfo]?

    private static var mockWindows: [WindowInfo] {
        if let cachedMockWindows { return cachedMockWindows }
        let windows = generateMockWindows()
        cachedMockWindows = windows
        return windows
    }

    static func releaseCaches() {
        cachedMockWindows = nil
        SettingsWallpaper.release()
    }

    private static let mockTitles = ["Safari — Docs", "Notes", "Terminal", "Mail"]

    private static func generateMockWindows(count: Int = 4) -> [WindowInfo] {
        let pid = NSRunningApplication.current.processIdentifier
        let dummyAXElement = unsafeBitCast(kCFNull, to: AXUIElement.self)
        let aspectRatios: [(CGFloat, CGFloat)] = [(300, 200), (200, 300), (400, 200), (180, 320)]
        let palettes: [(NSColor, NSColor)] = [(.systemIndigo, .systemTeal), (.systemOrange, .systemPink), (.systemGreen, .systemBlue), (.systemPurple, .systemRed)]

        var windows: [WindowInfo] = []
        for i in 0 ..< count {
            let ratio = aspectRatios[i % aspectRatios.count]
            let palette = palettes[i % palettes.count]
            let image = mockThumbnail(size: CGSize(width: ratio.0 * 2, height: ratio.1 * 2), from: palette.0, to: palette.1)

            let provider = MockPreviewWindow(
                windowID: CGWindowID(i + 1),
                frame: CGRect(x: CGFloat(100 * (i + 1)), y: 100, width: ratio.0, height: ratio.1),
                title: mockTitles[i % mockTitles.count],
                owningApplicationBundleIdentifier: "com.example.preview",
                owningApplicationProcessID: pid + pid_t(i + 1),
                isOnScreen: true,
                windowLayer: 0
            )
            windows.append(WindowInfo(
                windowProvider: provider,
                app: .current,
                image: image,
                axElement: dummyAXElement,
                appAxElement: dummyAXElement,
                closeButton: dummyAXElement,
                lastAccessedTime: Date(),
                isMinimized: false,
                isHidden: false
            ))
        }
        return windows
    }

    /// A drawn stand-in for a window thumbnail: a diagonal gradient with a title bar and a few content rows.
    private static func mockThumbnail(size: CGSize, from start: NSColor, to end: NSColor) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let colors = [start, end].compactMap { $0.usingColorSpace(.deviceRGB)?.cgColor } as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [])
        }

        let barHeight = size.height * 0.1
        context.setFillColor(CGColor(gray: 1, alpha: 0.28))
        context.fill(CGRect(x: 0, y: size.height - barHeight, width: size.width, height: barHeight))

        context.setFillColor(CGColor(gray: 1, alpha: 0.2))
        let rowHeight = size.height * 0.05
        for (row, fraction) in [0.7, 0.5, 0.6].enumerated() {
            let y = size.height - barHeight - CGFloat(row + 1) * rowHeight * 2.2
            let rect = CGRect(x: size.width * 0.08, y: y, width: size.width * fraction, height: rowHeight)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: rowHeight / 2, cornerHeight: rowHeight / 2, transform: nil))
            context.fillPath()
        }

        return context.makeImage()
    }

    private static func makeCoordinator(windows: [WindowInfo]) -> PreviewStateCoordinator {
        let coordinator = PreviewStateCoordinator()
        coordinator.setWindows(windows, bestGuessMonitor: NSScreen.main!)
        coordinator.windowSwitcherActive = true
        if !windows.isEmpty {
            coordinator.setIndex(to: 0)
        }
        return coordinator
    }
}

private struct ScaledToFit: ViewModifier {
    let maxHeight: CGFloat
    @State private var contentSize: CGSize = .zero
    @State private var availableWidth: CGFloat = 0

    private var scale: CGFloat {
        guard contentSize.width > 0, contentSize.height > 0, availableWidth > 0 else { return 1 }
        return min(1, availableWidth / contentSize.width, maxHeight / contentSize.height)
    }

    func body(content: Content) -> some View {
        Color.clear
            .frame(height: contentSize == .zero ? maxHeight : contentSize.height * scale)
            .frame(maxWidth: .infinity)
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { availableWidth = proxy.size.width }
                        .onChange(of: proxy.size.width) { availableWidth = $0 }
                }
            }
            .overlay {
                content
                    .padding(.vertical, 24)
                    .padding(.horizontal, 16)
                    .fixedSize()
                    .background {
                        GeometryReader { proxy in
                            Color.clear
                                .onAppear { contentSize = proxy.size }
                                .onChange(of: proxy.size) { contentSize = $0 }
                        }
                    }
                    .scaleEffect(scale)
            }
    }
}

@MainActor
enum SettingsWallpaper {
    private static var cachedURL: URL?
    private(set) static var cached: NSImage?

    private static let privacyProtectedFolders: [String] = {
        let fileManager = FileManager.default
        let userFolders = [FileManager.SearchPathDirectory.desktopDirectory, .documentDirectory, .downloadsDirectory]
            .compactMap { fileManager.urls(for: $0, in: .userDomainMask).first }
        let others = [fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents"), URL(fileURLWithPath: "/Volumes")]
        return (userFolders + others).map { $0.standardizedFileURL.path + "/" }
    }()

    static func release() {
        cachedURL = nil
        cached = nil
    }

    static func load(completion: @escaping (NSImage?) -> Void) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen)
        else { return completion(nil) }
        let path = url.standardizedFileURL.path
        guard !privacyProtectedFolders.contains(where: { path.hasPrefix($0) }) else { return completion(nil) }
        if url == cachedURL, let cached {
            return completion(cached)
        }

        DispatchQueue.global(qos: .utility).async {
            let image = thumbnail(at: url, maxPixelSize: 1200)
            DispatchQueue.main.async {
                cachedURL = url
                cached = image
                completion(image)
            }
        }
    }

    private nonisolated static func thumbnail(at url: URL, maxPixelSize: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
