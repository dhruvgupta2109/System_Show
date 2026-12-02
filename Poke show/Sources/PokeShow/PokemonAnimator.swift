import Cocoa
import SpriteKit
import SceneKit
import PokeShowCore

@MainActor final class PokemonArt {
    var textures: [Species: SKTexture] = [:]
    var warps: [Species: [SKWarpGeometryGrid]] = [:]
    var models: [Species: SCNSceneSource] = [:]
    init() throws {
        for species in [Species.gyarados, .lapras, .mantine] {
            guard let url = Resources.bundle.url(forResource: species.rawValue, withExtension: "usdz"),
                  let source = SCNSceneSource(url: url, options: nil) else {
                throw NSError(domain: "PokeShow", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing 3D model: \(species.name)"])
            }
            let scene = try source.scene(options: nil)
            var skinCount = 0
            scene.rootNode.enumerateChildNodes { node, _ in if node.skinner != nil { skinCount += 1 } }
            guard skinCount > 0 else { throw NSError(domain: "PokeShow", code: 3, userInfo: [NSLocalizedDescriptionKey: "Missing skeleton: \(species.name)"]) }
            models[species] = source
        }
        for species in Species.allCases {
            guard let url = Resources.bundle.url(forResource: species.rawValue, withExtension: "png"),
                  let image = NSImage(contentsOf: url),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw NSError(domain: "PokeShow", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing artwork: \(species.name). Rebuild the app with its resources."])
            }
            let texture = SKTexture(cgImage: Self.trim(cg))
            texture.filteringMode = .linear
            textures[species] = texture
            if species == .magikarp || species == .finizen {
            warps[species] = (0..<32).map { frame in
                let phase = Double(frame) / 32 * .pi * 2
                var points: [SIMD2<Float>] = []
                for row in 0...6 { for col in 0...8 {
                    let x = Double(col) / 8, y = Double(row) / 6
                    var dx = 0.0, dy = 0.0
                    switch species {
                    case .gyarados:
                        // Keep the head steady; propagate a connected wave down the body and tail.
                        let tail = pow(x, 1.4) * (1 - y * 0.5)
                        dx = 0.035 * sin(phase + y * 4) * tail
                        dy = 0.09 * sin(phase + x * 4.5) * tail
                    case .mantine:
                        let wing = pow(abs(x - 0.5) * 2, 1.5)
                        dy = 0.11 * sin(phase) * wing
                        dx = 0.025 * cos(phase) * (x - 0.5)
                    case .lapras:
                        let flipper = max(0, 0.4 - y) * 2.5
                        dy = 0.045 * sin(phase + x * 5) * flipper
                    case .magikarp:
                        dy = 0.055 * sin(phase + x * 4) * pow(x, 2)
                        dx = 0.02 * cos(phase * 2) * sin(y * .pi)
                    case .finizen:
                        dy = 0.085 * sin(phase + x * 4) * pow(x, 2)
                    }
                    points.append(SIMD2(Float(x + dx), Float(y + dy)))
                } }
                return SKWarpGeometryGrid(columns: 8, rows: 6, sourcePositions: [], destinationPositions: points)
            }
            }
        }
    }
    private static func trim(_ image: CGImage) -> CGImage {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        var bounds = CGRect(x: 0, y: 0, width: width, height: height)
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.draw(image, in: bounds)
            var minX = width, minY = height, maxX = 0, maxY = 0
            for y in 0..<height { for x in 0..<width where bytes[(y * width + x) * 4 + 3] > 8 {
                minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
            } }
            if maxX > minX && maxY > minY {
                // CGContext's memory row order and CGImage crop coordinates both start at the image top.
                bounds = CGRect(x: max(0, minX - 3), y: max(0, minY - 3),
                                width: min(width - max(0, minX - 3), maxX - minX + 7),
                                height: min(height - max(0, minY - 3), maxY - minY + 7))
            }
        }
        return image.cropping(to: bounds) ?? image
    }
}

@MainActor final class PokemonJump {
    let species: Species
    let node = SKNode()
    let trajectory: JumpTrajectory
    let born: Double
    let scale: Double
    let phase: Double
    let lifetime: Double
    private let sprite: SKSpriteNode?
    private let rig: CreatureRig?
    var modelRig: ModelRig? { rig as? ModelRig }
    private let spine: BreachSpine?
    var exited = false
    var entered = false
    var wasAbove = false
    var tailWasAbove = false
    var tailExited = false
    var tailEntered = false
    var entryX = 0.0
    var lastBodySplash = 0.0
    var previousAge = 0.0
    var active: Bool { !node.isHidden }
    var contactPoint: CGPoint {
        guard let rig, let parent = node.parent else { return node.position }
        return parent.convert(.zero, from: rig.contact)
    }
    var tailPoint: CGPoint? {
        guard let marker = rig?.tailContact, let parent = node.parent else { return nil }
        return parent.convert(.zero, from: marker)
    }
    init(species: Species, trajectory: JumpTrajectory, born: Double, size: Double, phase: Double, art: PokemonArt) {
        self.species = species; self.trajectory = trajectory; self.born = born; self.scale = size; self.phase = phase
        switch species {
        case .gyarados:
            let path = BreachSpine(trajectory: trajectory)
            let serpent = GyaradosRig(spine: path, source: art.models[species]!)
            spine = path; lifetime = serpent.lifetime
            rig = serpent; sprite = nil
        case .lapras:
            spine = nil; lifetime = trajectory.duration + 0.1
            rig = LaprasRig(trajectory: trajectory, size: size, source: art.models[species]!); sprite = nil
        case .mantine:
            spine = nil; lifetime = trajectory.duration + 0.1
            rig = MantineRig(trajectory: trajectory, size: size, source: art.models[species]!); sprite = nil
        case .magikarp, .finizen:
            spine = nil; rig = nil; lifetime = trajectory.duration + 0.1
            let image = SKSpriteNode(texture: art.textures[species])
            let textureSize = image.texture!.size()
            let factor = size / max(textureSize.width, textureSize.height)
            image.size = CGSize(width: textureSize.width * factor, height: textureSize.height * factor)
            image.subdivisionLevels = 2; sprite = image
        }
        if let rig { node.addChild(rig.root) }
        if let sprite { node.addChild(sprite) }
        node.zPosition = species == .gyarados ? 3 : 4
        node.isHidden = true
    }
    func update(time: Double, baseline: Double, art: PokemonArt) -> Bool {
        let age = time - born
        guard age >= 0 else { return false }
        node.isHidden = false
        if let spine { node.position = spine.position(at: spine.headDistance(at: age)) }
        else { node.position = trajectory.position(at: age) }
        if let rig {
            rig.animate(age: age, phase: phase)
        } else if let sprite {
            let velocity = trajectory.velocity(at: age)
            let direction = trajectory.distance >= 0 ? 1.0 : -1.0
            node.xScale = -direction
            let limit = species == .magikarp ? 0.95 : 0.85
            var tilt = atan2(velocity.dy, max(abs(velocity.dx), 90)) * 0.6
            tilt = max(-limit, min(limit, tilt))
            if species == .magikarp { tilt += sin(age * 16 + phase) * 0.12 }
            node.zRotation = direction * tilt
            let speed = species == .magikarp ? 18.0 : 8.0
            let frame = Int((age * speed + phase).truncatingRemainder(dividingBy: .pi * 2) / (.pi * 2) * 32) % 32
            sprite.warpGeometry = art.warps[species]![max(0, frame)]
        }
        return age >= lifetime
    }
}
