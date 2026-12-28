import AppKit

/// The values to copy from Windows, kept in UserDefaults.
struct Settings: Equatable {
    var enabled: Bool, speed: Int, precision: Bool, scale: Int

    static let scales = [100, 125, 150, 175, 200, 225, 250, 300]
    private static let store = UserDefaults.standard

    static func load() -> Settings {
        store.register(defaults: ["enabled": true, "speed": 10, "precision": true, "scale": suggestedScale()])
        return Settings(enabled: store.bool(forKey: "enabled"),
                        speed: min(max(store.integer(forKey: "speed"), 1), 20),
                        precision: store.bool(forKey: "precision"),
                        scale: min(max(store.integer(forKey: "scale"), 100), 500))
    }

    func save() {
        Settings.store.set(enabled, forKey: "enabled")
        Settings.store.set(speed, forKey: "speed")
        Settings.store.set(precision, forKey: "precision")
        Settings.store.set(scale, forKey: "scale")
    }

    /// The scaling at which Windows would draw things as large as this Mac does on the main display
    private static func suggestedScale() -> Int {
        let percent = 100 / pointsPerPixel()
        return scales.min { abs(Double($0) - percent) < abs(Double($1) - percent) }!
    }
}

/// Windows moves the cursor in physical pixels, macOS in points. Points per physical pixel of the main display.
func pointsPerPixel() -> Double {
    let id = CGMainDisplayID()
    let all = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
    let modes = CGDisplayCopyAllDisplayModes(id, all) as? [CGDisplayMode] ?? []
    let native = modes.filter { $0.ioFlags & UInt32(kDisplayModeNativeFlag) != 0 }.map(\.pixelWidth).max()
    let turned = Int(CGDisplayRotation(id)) % 180 != 0
    guard let native, native > 0, !turned else { return 1 / Double(NSScreen.main?.backingScaleFactor ?? 1) }
    return min(1, Double(CGDisplayBounds(id).width) / Double(native))
}
