import Cocoa
import SpriteKit
import PokeShowCore

@MainActor final class SplashEffects {
    struct Droplet {
        let node: SKSpriteNode
        let x: Double, y: Double, vx: Double, vy: Double, born: Double, life: Double
    }
    struct Ring { let node: SKShapeNode; let x: Double, born: Double, power: Double }
    let root = SKNode()
    private(set) var droplets: [Droplet] = []
    private var rings: [Ring] = []
    private var pool: [SKSpriteNode] = []
    private var random = SeededRandom(seed: 907)
    private let texture: SKTexture
    init(parent: SKNode) {
        let image = NSImage(size: CGSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.white.setFill()
            NSBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 12, height: 12)).fill()
            return true
        }
        texture = SKTexture(image: image)
        root.zPosition = 30; parent.addChild(root)
    }
    var particleCount: Int { droplets.count }
    func ripple(x: Double, time: Double, power: Double) {
        if rings.count >= 24 { rings.removeFirst().node.removeFromParent() }
        let node = SKShapeNode(ellipseOf: CGSize(width: 24, height: 5))
        node.fillColor = .clear
        node.strokeColor = NSColor(calibratedRed: 0.70, green: 0.98, blue: 1, alpha: 0.8)
        node.lineWidth = 1.1
        root.addChild(node); rings.append(Ring(node: node, x: x, born: time, power: power))
    }
    func splash(x: Double, y: Double, time: Double, power: Double, entry: Bool) {
        ripple(x: x, time: time, power: power)
        let count = min(240 - droplets.count, Int(18 * power))
        for _ in 0..<max(0, count) {
            let node = pool.popLast() ?? SKSpriteNode(texture: texture)
            let radius = random.value(1.3...3.4) * sqrt(power)
            node.size = CGSize(width: radius, height: radius * random.value(1.2...2.4))
            node.color = NSColor(calibratedRed: 0.65, green: 0.95, blue: 1, alpha: 1)
            node.colorBlendFactor = 0.8; node.alpha = 0.9
            root.addChild(node)
            droplets.append(Droplet(node: node, x: x + random.value(-10...10) * power, y: y + 2,
                vx: random.value(-100...100) * sqrt(power),
                vy: random.value(60...160) * sqrt(power) * (entry ? 1.15 : 0.8),
                born: time, life: random.value(0.5...1.0)))
        }
    }
    func update(time: Double, surface: (Double) -> Double) {
        for i in droplets.indices.reversed() {
            let p = droplets[i], age = time - p.born
            let x = p.x + p.vx * age, y = p.y + p.vy * age - 230 * age * age
            if age > p.life || (age > 0.15 && y < surface(x)) {
                p.node.removeFromParent(); pool.append(p.node); droplets.remove(at: i)
            } else {
                p.node.position = CGPoint(x: x, y: y)
                p.node.zRotation = -atan2(p.vx, p.vy - 460 * age)
                p.node.alpha = pow(max(0, 1 - age / p.life), 0.7)
            }
        }
        for i in rings.indices.reversed() {
            let r = rings[i], age = time - r.born
            if age > 1.6 { r.node.removeFromParent(); rings.remove(at: i); continue }
            r.node.position = CGPoint(x: r.x, y: surface(r.x) - 2)
            r.node.xScale = 0.5 + age * 3.2 * r.power
            r.node.yScale = 0.5 + age * 0.7
            r.node.alpha = pow(max(0, 1 - age / 1.6), 1.5)
        }
    }
    func clear() {
        for p in droplets { p.node.removeFromParent(); pool.append(p.node) }
        for r in rings { r.node.removeFromParent() }
        droplets.removeAll(); rings.removeAll()
    }
}
