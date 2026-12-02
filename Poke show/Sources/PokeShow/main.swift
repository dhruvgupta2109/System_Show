import Cocoa
import ApplicationServices
import PokeShowCore

try MainActor.assumeIsolated {
let options = LaunchOptions()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if options.diagnose {
    let data: [String: Any] = [
        "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
        "accessibilityGranted": AXIsProcessTrusted(),
        "artwork": Dictionary(uniqueKeysWithValues: Species.allCases.map {
            ($0.rawValue, Resources.bundle.url(forResource: $0.rawValue, withExtension: "png") != nil)
        }),
        "models": Dictionary(uniqueKeysWithValues: [Species.gyarados, .lapras, .mantine].map {
            ($0.rawValue, Resources.bundle.url(forResource: $0.rawValue, withExtension: "usdz") != nil)
        }),
        "displays": NSScreen.screens.map { ["width": $0.frame.width, "height": $0.frame.height,
            "x": $0.frame.minX, "y": $0.frame.minY, "scale": $0.backingScaleFactor] }
    ]
    let json = try JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: json, as: UTF8.self))
} else {
    let delegate = AppDelegate(options: options)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
}
