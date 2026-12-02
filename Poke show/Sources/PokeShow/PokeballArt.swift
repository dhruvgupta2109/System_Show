import Cocoa
import SpriteKit

@MainActor final class PokeballNode: SKNode {
    let top: SKSpriteNode
    let bottom: SKSpriteNode
    let band = SKShapeNode(rectOf: CGSize(width: 28, height: 3.6), cornerRadius: 1)
    let button = SKShapeNode(circleOfRadius: 5)
    let light = SKShapeNode(circleOfRadius: 2.4)
    let halo = SKSpriteNode(texture: PokeballNode.glowTexture)
    nonisolated static let radius = 15.0
    static let fullTexture: SKTexture = {
        let size = CGSize(width: 128, height: 128)
        let image = NSImage(size: size, flipped: false) { _ in
            let circle = NSBezierPath(ovalIn: CGRect(x: 4, y: 4, width: 120, height: 120))
            NSGraphicsContext.saveGraphicsState(); circle.addClip()
            NSGradient(colors: [NSColor(calibratedWhite: 0.98, alpha: 1), NSColor(calibratedWhite: 0.76, alpha: 1),
                                NSColor(calibratedWhite: 0.42, alpha: 1)])!.draw(in: circle, angle: -55)
            let upper = NSBezierPath(rect: CGRect(x: 0, y: 64, width: 128, height: 64))
            NSGradient(colors: [NSColor(calibratedRed: 1, green: 0.36, blue: 0.32, alpha: 1),
                                NSColor(calibratedRed: 0.86, green: 0.04, blue: 0.09, alpha: 1),
                                NSColor(calibratedRed: 0.40, green: 0.02, blue: 0.07, alpha: 1)])!.draw(in: upper, angle: -55)
            NSColor(calibratedWhite: 1, alpha: 0.35).setFill()
            NSBezierPath(ovalIn: CGRect(x: 23, y: 86, width: 36, height: 18)).fill()
            NSGraphicsContext.restoreGraphicsState()
            NSColor(calibratedWhite: 0.08, alpha: 1).setStroke(); circle.lineWidth = 4; circle.stroke()
            return true
        }
        return SKTexture(image: image)
    }()
    static let glowTexture: SKTexture = {
        let side = 128
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side { for x in 0..<side {
            let radius = hypot((Double(x) + 0.5 - 64) / 64, (Double(y) + 0.5 - 64) / 64)
            let alpha = UInt8(pow(max(0, 1 - radius), 2.5) * 240)
            let offset = (y * side + x) * 4
            for channel in 0..<4 { pixels[offset + channel] = alpha }
        } }
        let image: CGImage = pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: side, height: side,
                bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            return context.makeImage()!
        }
        return SKTexture(cgImage: image)
    }()
    init(radius: Double = PokeballNode.radius) {
        top = SKSpriteNode(texture: SKTexture(rect: CGRect(x: 0, y: 0.5, width: 1, height: 0.5), in: Self.fullTexture))
        bottom = SKSpriteNode(texture: SKTexture(rect: CGRect(x: 0, y: 0, width: 1, height: 0.5), in: Self.fullTexture))
        super.init()
        top.size = CGSize(width: radius * 2, height: radius); top.anchorPoint = CGPoint(x: 0.5, y: 0)
        bottom.size = top.size; bottom.anchorPoint = CGPoint(x: 0.5, y: 1)
        halo.size = CGSize(width: 100, height: 100); halo.blendMode = .add; halo.alpha = 0; halo.zPosition = -1
        band.fillColor = NSColor(calibratedWhite: 0.08, alpha: 1); band.strokeColor = .clear
        button.fillColor = NSColor(calibratedWhite: 0.9, alpha: 1); button.strokeColor = band.fillColor; button.lineWidth = 2
        light.fillColor = .white; light.strokeColor = .clear
        addChild(halo); addChild(bottom); addChild(top); addChild(band); addChild(button); button.addChild(light)
        button.zPosition = 3; band.zPosition = 2
    }
    required init?(coder: NSCoder) { fatalError("Use init(radius:)") }
    func pose(open: Double, glow: Double, color: NSColor = .systemRed) {
        let u = min(1, max(0, open))
        top.position = CGPoint(x: -3 * u, y: 7 * u); top.zRotation = u * 0.6
        band.alpha = 1 - u; button.alpha = 1 - u
        halo.alpha = glow * 0.75; halo.color = color; halo.colorBlendFactor = 0.75
        halo.setScale(0.55 + glow * 0.7)
        light.fillColor = glow > 0.1 ? color : .white
    }
}
