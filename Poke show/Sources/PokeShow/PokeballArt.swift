import Cocoa
import SpriteKit
import PokeShowCore

@MainActor final class PokeballNode: SKNode {
    let kind: PokeballKind
    let top: SKSpriteNode
    let bottom: SKSpriteNode
    let band = SKShapeNode(rectOf: CGSize(width: 28, height: 3.6), cornerRadius: 1)
    let button = SKShapeNode(circleOfRadius: 5)
    let light = SKShapeNode(circleOfRadius: 2.4)
    let halo = SKSpriteNode(texture: PokeballNode.glowTexture)
    nonisolated static let radius = 15.0
    static var fullTexture: SKTexture { BallArtwork.texture(.poke, closed: true) }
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
    init(kind: PokeballKind = .poke, radius: Double = PokeballNode.radius) {
        self.kind = kind
        let shell = BallArtwork.texture(kind)
        top = SKSpriteNode(texture: SKTexture(rect: CGRect(x: 0, y: 0.5, width: 1, height: 0.5), in: shell))
        bottom = SKSpriteNode(texture: SKTexture(rect: CGRect(x: 0, y: 0, width: 1, height: 0.5), in: shell))
        super.init()
        top.size = CGSize(width: radius * 2, height: radius); top.anchorPoint = CGPoint(x: 0.5, y: 0)
        bottom.size = top.size; bottom.anchorPoint = CGPoint(x: 0.5, y: 1)
        halo.size = CGSize(width: 100, height: 100); halo.blendMode = .add; halo.alpha = 0; halo.zPosition = -1
        band.fillColor = BallArtwork.seam(kind); band.strokeColor = .clear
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
