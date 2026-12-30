import AppKit
import Observation
import os
import PhoneLinkEngine

private let logger = AppLog(category: "wallpaper")

/// The selected phone's wallpaper, for the sidebar: its picture of the phone and, while the user
/// keeps "Use phone wallpaper as background" on, its background.
@MainActor
@Observable
public final class WallpaperModel {
    /// The phone's wallpaper; `nil` when there is none (or it does not decode).
    public private(set) var image: NSImage? {
        didSet { colors = image.flatMap(Self.colors(of:)) }
    }

    /// The wallpaper reduced to a few pixels: stretched, a soft wash of its colors. Those of a dark
    /// wallpaper are brightened, or the wash would be black.
    public private(set) var colors: NSImage?

    /// The user's setting (default on), kept in the app's preferences.
    public var usesAsBackground: Bool {
        didSet { defaults.set(usesAsBackground, forKey: PreferenceKeys.useWallpaperAsBackground) }
    }

    /// The background shows: the setting is on, macOS's Reduce Transparency is off, and there is a
    /// wallpaper.
    public var showsBackground: Bool {
        usesAsBackground && !transparencyReduced && image != nil
    }

    /// macOS's Reduce Transparency, re-read when the accessibility display options change.
    public private(set) var transparencyReduced: Bool

    private let api: any WallpaperApiProtocol
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let reducesTransparency: @MainActor () -> Bool
    @ObservationIgnored private var accessibilityObserver: NSObjectProtocol?

    public convenience init(api: any WallpaperApiProtocol, hub: EngineEventHub) {
        self.init(
            api: api,
            hub: hub,
            defaults: .standard,
            reducesTransparency: { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
        )

        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.accessibilityChanged() }
        }
    }

    init(
        api: any WallpaperApiProtocol,
        hub: EngineEventHub,
        defaults: UserDefaults,
        reducesTransparency: @escaping @MainActor () -> Bool
    ) {
        self.api = api
        self.defaults = defaults
        self.reducesTransparency = reducesTransparency
        transparencyReduced = reducesTransparency()
        usesAsBackground = defaults.object(forKey: PreferenceKeys.useWallpaperAsBackground) as? Bool ?? true

        hub.onEvent { [weak self] event in
            self?.handle(event)
        }
        hub.onStart { [weak self] in
            self?.reload()
        }
    }

    private static func colors(of image: NSImage) -> NSImage? {
        let width = 3, height = 4
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        if let bytes = context.data?.assumingMemoryBound(to: UInt8.self) {
            // Four bytes a pixel, the last unused.
            let channels = (0..<height * context.bytesPerRow).filter { $0 % 4 != 3 && $0 % context.bytesPerRow < width * 4 }
            let brightest = Double(channels.map { bytes[$0] }.max() ?? 0)
            if brightest > 0 {
                let gain = min(max(190 / brightest, 1), 6)
                for index in channels { bytes[index] = UInt8(min(Double(bytes[index]) * gain, 255)) }
            }
        }
        return context.makeImage().map { NSImage(cgImage: $0, size: .zero) }
    }

    /// Re-reads Reduce Transparency.
    public func accessibilityChanged() {
        transparencyReduced = reducesTransparency()
    }

    public func reload() {
        do {
            guard let wallpaper = try api.wallpaper() else {
                image = nil
                return
            }
            image = NSImage(data: wallpaper.image)
            if image == nil {
                logger.notice("phone wallpaper not decoded; the sidebar shows none")
            }
        } catch let error as FeatureApiError where error == .NotStarted || error == .NoPhone {
            image = nil
        } catch {
            logger.error("phone wallpaper not read: \(error: error)")
        }
    }

    private func handle(_ event: EngineEvent) {
        switch event {
        case .wallpaper(.changed), .resync(feature: .wallpaper), .phoneChanged, .phoneUnlinked, .accountRemoved:
            reload()
        default:
            break
        }
    }
}
