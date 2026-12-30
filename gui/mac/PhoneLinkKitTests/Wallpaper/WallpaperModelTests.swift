import AppKit
import Foundation
import Testing
import PhoneLinkEngine
@testable import PhoneLinkKit

@MainActor
@Suite struct WallpaperModelTests {
    private let api = WallpaperApiFake()
    private let hub = EngineEventHub()
    private let defaults = WallpaperTestDefaults()
    private let transparency = TransparencySetting()

    private func model() -> WallpaperModel {
        let transparency = transparency
        return WallpaperModel(api: api, hub: hub, defaults: defaults, reducesTransparency: { transparency.reduced })
    }

    private static let picture = EdgesTestImage.jpeg(width: 40, height: 80)

    @Test func theWallpaperLoadsOnStartAndOnItsEvents() {
        let model = model()
        #expect(model.image == nil)
        api.result = .success(PhoneWallpaper(image: Self.picture, origin: .phoneLink))
        hub.postStarted()
        #expect(model.image != nil)

        api.result = .success(nil)
        hub.post(.wallpaper(change: .changed))
        #expect(model.image == nil)

        api.result = .success(PhoneWallpaper(image: Self.picture, origin: .crossDevice))
        hub.post(.resync(feature: .photos))
        #expect(model.image == nil, "another feature's resync")
        hub.post(.resync(feature: .wallpaper))
        #expect(model.image != nil)

        api.result = .failure(.NotStarted)
        hub.post(.accountRemoved)
        #expect(model.image == nil)
    }

    @Test func aFailedReadKeepsTheLastImageAndBytesThatDoNotDecodeAreNone() {
        let model = model()
        api.result = .success(PhoneWallpaper(image: Self.picture, origin: .phoneLink))
        hub.postStarted()

        api.result = .failure(.Store(message: "disk"))
        hub.post(.wallpaper(change: .changed))
        #expect(model.image != nil)

        api.result = .success(PhoneWallpaper(image: Data("garbage".utf8), origin: .phoneLink))
        hub.post(.phoneChanged)
        #expect(model.image == nil)
    }

    @Test func theColorsOfADarkWallpaperAreBrightened() throws {
        func wash(red: CGFloat, green: CGFloat) throws -> NSColor {
            let context = try #require(CGContext(data: nil, width: 30, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.setFillColor(CGColor(srgbRed: red, green: green, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 30, height: 60))
            let bitmap = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
            let model = model()
            api.result = .success(PhoneWallpaper(image: try #require(bitmap.representation(using: .png, properties: [:])), origin: .phoneLink))
            model.reload()
            let colors = try #require(model.colors?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            return try #require(NSBitmapImageRep(cgImage: colors).colorAt(x: 1, y: 1))
        }

        let dark = try wash(red: 0.2, green: 0.1)
        #expect(abs(dark.redComponent - 0.745) < 0.03 && abs(dark.greenComponent - 0.37) < 0.04, "brighter, the same hue")
        let bright = try wash(red: 0.9, green: 0.4)
        #expect(abs(bright.redComponent - 0.9) < 0.03 && abs(bright.greenComponent - 0.4) < 0.03, "as it is")
        #expect(try wash(red: 0, green: 0).redComponent == 0)
    }

    @Test func theBackgroundNeedsTheSettingTransparencyAndAnImage() {
        let model = model()
        #expect(model.usesAsBackground, "on by default")
        #expect(!model.showsBackground, "no image yet")
        api.result = .success(PhoneWallpaper(image: Self.picture, origin: .phoneLink))
        model.reload()
        #expect(model.showsBackground)

        model.usesAsBackground = false
        #expect(!model.showsBackground)
        #expect(defaults.object(forKey: PreferenceKeys.useWallpaperAsBackground) as? Bool == false)
        #expect(!self.model().usesAsBackground, "the setting is kept")

        model.usesAsBackground = true
        transparency.reduced = true
        model.accessibilityChanged()
        #expect(model.transparencyReduced)
        #expect(!model.showsBackground)
    }
}

@MainActor
private final class TransparencySetting {
    var reduced = false
}

private final class WallpaperApiFake: WallpaperApiProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<PhoneWallpaper?, FeatureApiError> = .failure(.NotStarted)

    var result: Result<PhoneWallpaper?, FeatureApiError> {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }

    func wallpaper() throws -> PhoneWallpaper? {
        try result.get()
    }
}

/// A defaults domain that lives only in memory.
private final class WallpaperTestDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: nil)!
    }

    override func object(forKey defaultName: String) -> Any? {
        values[defaultName]
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        values[defaultName] = value
    }

    override func set(_ value: Bool, forKey defaultName: String) {
        values[defaultName] = value
    }
}
