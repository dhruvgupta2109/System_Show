import Cocoa
import SpriteKit

@MainActor final class OceanTargetElement: NSAccessibilityElement {
    var press: (() -> Bool)?
    override func accessibilityPerformPress() -> Bool { press?() ?? false }
}

@MainActor final class OceanView: SKView {
    private var accessibilityTargets: [UUID: OceanTargetElement] = [:]
    private let infoID = UUID()
    var onInteraction: (() -> Void)?
    var onPointerMoved: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let scene else { return }
        performClick(at: scene.convertPoint(fromView: convert(event.locationInWindow, from: nil)))
    }
    @discardableResult func performClick(at point: CGPoint) -> Bool {
        guard let ocean = scene as? OceanScene, ocean.handleClick(at: point) else { return false }
        onInteraction?(); return true
    }
    override func mouseMoved(with event: NSEvent) { onPointerMoved?() }
    override func mouseDragged(with event: NSEvent) { onPointerMoved?() }
    override func accessibilityChildren() -> [Any]? {
        guard let ocean = scene as? OceanScene, let window else { return [] }
        var elements: [OceanTargetElement] = []
        var visibleIDs: Set<UUID> = []
        func add(_ id: UUID, _ label: String, point: CGPoint, action: @escaping () -> Bool) {
            let local = ocean.convertPoint(toView: point)
            let rect = convert(CGRect(x: local.x - 9, y: local.y - 9, width: 18, height: 18), to: nil)
            let element = accessibilityTargets[id] ?? OceanTargetElement()
            accessibilityTargets[id] = element; visibleIDs.insert(id)
            element.setAccessibilityRole(.button); element.setAccessibilityLabel(label)
            element.setAccessibilityEnabled(true)
            element.setAccessibilityParent(self); element.setAccessibilityFrame(window.convertToScreen(rect))
            element.press = action; elements.append(element)
        }
        add(infoID, "Poke Show stats and info", point: ocean.infoCenter) { [weak self] in
            self?.performClick(at: ocean.infoCenter) ?? false
        }
        if isPaused || ocean.isPaused { return elements }
        if ocean.captures.canCapture {
            for pokemon in ocean.jumps where ocean.time - pokemon.born > (pokemon.releasedFromBall ? 0.55 : 0.03) {
                guard let point = pokemon.visibleHitPoint(art: ocean.art, surface: ocean.surface, sceneSize: ocean.size) else { continue }
                add(pokemon.id, "Catch \(pokemon.name)", point: point) { [weak self, weak pokemon] in
                    guard let self, let pokemon,
                          let current = pokemon.visibleHitPoint(art: ocean.art, surface: ocean.surface, sceneSize: ocean.size) else { return false }
                    return self.performClick(at: current)
                }
            }
        }
        for actor in ocean.captures.encounters where actor.clickable {
            let point = CGPoint(x: actor.ball.position.x, y: actor.ball.position.y + 5)
            add(actor.record.id, "Release \(actor.record.name) from \(actor.record.ballKind.name)", point: point) { [weak self, weak actor] in
                guard let self, let actor else { return false }
                return self.performClick(at: CGPoint(x: actor.ball.position.x, y: actor.ball.position.y + 5))
            }
        }
        accessibilityTargets = accessibilityTargets.filter { visibleIDs.contains($0.key) }
        return elements
    }
}

/// Mouse routing changes only over visible, alpha-tested targets. No keyboard monitoring or event tap.
@MainActor final class OceanInput {
    private weak var window: NSWindow?
    private weak var view: OceanView?
    private weak var scene: OceanScene?
    private var timer: Timer?
    private var monitor: Any?
    private var wasInteractive = false
    init(window: NSWindow, view: OceanView, scene: OceanScene) {
        self.window = window; self.view = view; self.scene = scene
        window.acceptsMouseMovedEvents = true
        view.onPointerMoved = { [weak self] in self?.refresh() }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer!, forMode: .common)
        refresh()
    }
    @discardableResult func route(at point: CGPoint) -> Bool {
        guard let window, let view, let scene else { return false }
        let hit = scene.infoHit(point) || (!view.isPaused && scene.interactiveHit(at: point))
        if window.ignoresMouseEvents == hit { window.ignoresMouseEvents = !hit }
        return hit
    }
    func refresh() {
        guard let window, let view, let scene else { return }
        let local = view.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        // Never take over a drag that started in the user's application.
        let hit: Bool
        if NSEvent.pressedMouseButtons != 0 {
            window.ignoresMouseEvents = true; hit = false
        } else { hit = route(at: scene.convertPoint(fromView: local)) }
        if hit && !wasInteractive { NSCursor.pointingHand.set() }
        else if !hit && wasInteractive { NSCursor.arrow.set() }
        wasInteractive = hit
    }
    func stop() {
        timer?.invalidate(); timer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
        window?.ignoresMouseEvents = true
    }
}
