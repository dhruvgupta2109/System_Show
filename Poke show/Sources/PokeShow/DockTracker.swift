import Cocoa
import ApplicationServices
import PokeShowCore

@MainActor final class DockTracker {
    private(set) var exact = false
    private var cachedBaseline: Double?
    private var cachedOffset = 20.0
    func requestPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
    func dockFrame() -> CGRect? {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var childrenValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &childrenValue) == .success,
              let children = childrenValue as? [AXUIElement] else { return nil }
        for child in children {
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXRoleAttribute as CFString, &role)
            guard (role as? String) == kAXListRole else { continue }
            var p: CFTypeRef?, s: CFTypeRef?
            guard AXUIElementCopyAttributeValue(child, kAXPositionAttribute as CFString, &p) == .success,
                  AXUIElementCopyAttributeValue(child, kAXSizeAttribute as CFString, &s) == .success,
                  let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { continue }
            var point = CGPoint.zero, size = CGSize.zero
            AXValueGetValue(p as! AXValue, .cgPoint, &point)
            AXValueGetValue(s as! AXValue, .cgSize, &size)
            return ScreenGeometry.cocoaRect(fromAX: CGRect(origin: point, size: size),
                                           primaryTop: Double(NSScreen.screens.first?.frame.maxY ?? 0))
        }
        return nil
    }
    func layout(offset: Double) -> (screen: NSScreen, baseline: Double)? {
        let dock = dockFrame()
        let screens = NSScreen.screens
        guard let primary = screens.first else { return nil }
        let screen = dock.flatMap { rect in
            screens.first { $0.frame.intersection(rect).width > 10 && $0.frame.intersection(rect).height > 5 }
        } ?? primary
        var baseline = ScreenGeometry.waterBaseline(screen: screen.frame, visible: screen.visibleFrame,
                                                     offset: offset,
                                                     previous: cachedBaseline.map { $0 - cachedOffset + offset })
        exact = false
        if let dock {
            let local = ScreenGeometry.localRect(dock, screen: screen.frame)
            if local.width > local.height && local.minY < 45 && local.maxY > 8 && local.maxY < 220 {
                let reserved = screen.visibleFrame.minY - screen.frame.minY
                baseline = (reserved > 8 ? reserved : local.maxY) + offset
                exact = true
            }
        }
        baseline = min(max(baseline, 30), screen.frame.height * 0.3)
        cachedBaseline = baseline
        cachedOffset = offset
        return (screen, baseline)
    }
}
