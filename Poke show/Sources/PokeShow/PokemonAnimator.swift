import Cocoa
import SpriteKit
import SceneKit
import PokeShowCore

@MainActor final class PokemonArt {
    var textures: [Species: SKTexture] = [:]
    var warps: [Species: [SKWarpGeometryGrid]] = [:]
    var models: [Species: SCNSceneSource] = [:]
    var masks: [Species: AlphaHitMask] = [:]
    private(set) var goldenMagikarp: SKTexture!
    private(set) var goldenMagikarpMask: AlphaHitMask!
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
            let trimmed = Self.trim(cg)
            let texture = SKTexture(cgImage: trimmed)
            masks[species] = AlphaHitMask(image: trimmed)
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
        guard let url = Resources.bundle.url(forResource: "magikarp-golden", withExtension: "png"),
              let image = NSImage(contentsOf: url),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw NSError(domain: "PokeShow", code: 4, userInfo: [NSLocalizedDescriptionKey: "Missing Golden Magikarp artwork."])
        }
        let trimmed = Self.trim(cg)
        goldenMagikarp = SKTexture(cgImage: trimmed); goldenMagikarp.filteringMode = .linear
        goldenMagikarpMask = AlphaHitMask(image: trimmed)
    }
    func texture(for species: Species, variant: PokemonVariant) -> SKTexture? {
        species == .magikarp && variant == .golden ? goldenMagikarp : textures[species]
    }
    func mask(for species: Species, variant: PokemonVariant) -> AlphaHitMask? {
        species == .magikarp && variant == .golden ? goldenMagikarpMask : masks[species]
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
    let id: UUID
    let releasedFromBall: Bool
    let species: Species
    let variant: PokemonVariant
    var name: String { variant.name(for: species) }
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
    init(species: Species, trajectory: JumpTrajectory, born: Double, size: Double, phase: Double, art: PokemonArt,
         id: UUID = UUID(), releasedFromBall: Bool = false, landingY: Double? = nil, bodyLength: Double? = nil,
         variant: PokemonVariant = .normal) {
        self.id = id; self.releasedFromBall = releasedFromBall
        self.variant = species.canBeGolden ? variant : .normal
        self.species = species; self.trajectory = trajectory; self.born = born; self.scale = size; self.phase = phase
        let standardLifetime: Double
        if let landingY {
            standardLifetime = (trajectory.speedY + sqrt(trajectory.speedY * trajectory.speedY
                + 2 * trajectory.gravity * max(0, trajectory.startY - landingY))) / trajectory.gravity + 0.15
        } else { standardLifetime = trajectory.duration + 0.1 }
        switch species {
        case .gyarados:
            let path = BreachSpine(trajectory: trajectory)
            let serpent = GyaradosRig(spine: path, source: art.models[species]!, bodyLength: bodyLength)
            if self.variant == .golden { serpent.applyGoldenPalette() }
            spine = path; lifetime = serpent.lifetime
            rig = serpent; sprite = nil
        case .lapras:
            spine = nil; lifetime = standardLifetime
            rig = LaprasRig(trajectory: trajectory, size: size, source: art.models[species]!); sprite = nil
        case .mantine:
            spine = nil; lifetime = standardLifetime
            rig = MantineRig(trajectory: trajectory, size: size, source: art.models[species]!); sprite = nil
        case .magikarp, .finizen:
            spine = nil; rig = nil; lifetime = standardLifetime
            let image = SKSpriteNode(texture: art.texture(for: species, variant: self.variant))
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
    private var visual: SKSpriteNode? { sprite ?? modelRig?.viewport }
    var renderedTexture: SKTexture? { visual?.texture }
    func setEnergyMix(_ mix: Double, color: NSColor) {
        visual?.color = color; visual?.colorBlendFactor = min(1, max(0, mix))
    }
    func hit(at point: CGPoint, art: PokemonArt) -> Bool {
        guard let visual, let parent = node.parent, active, node.alpha > 0.2 else { return false }
        let mask = sprite == nil ? modelRig?.hitMask : art.mask(for: species, variant: variant)
        return mask?.contains(visual.convert(point, from: parent), size: visual.size) == true
    }
    func visibleHitPoint(art: PokemonArt, surface: (Double) -> Double, sceneSize: CGSize) -> CGPoint? {
        guard let visual, let parent = node.parent, active else { return nil }
        let mask = sprite == nil ? modelRig?.hitMask : art.mask(for: species, variant: variant)
        var candidates: [CGPoint] = []
        for local in mask?.opaquePoints(size: visual.size) ?? [] {
            let p: CGPoint = parent.convert(local, from: visual)
            if p.x > 5 && p.x < sceneSize.width - 5 && p.y > surface(Double(p.x)) + 8 && p.y < sceneSize.height - 10 {
                candidates.append(p)
            }
        }
        guard !candidates.isEmpty else { return nil }
        var cx = 0.0, cy = 0.0
        for p in candidates { cx += Double(p.x); cy += Double(p.y) }
        cx /= Double(candidates.count); cy /= Double(candidates.count)
        return candidates.min {
            hypot(Double($0.x) - cx, Double($0.y) - cy) < hypot(Double($1.x) - cx, Double($1.y) - cy)
        }
    }
    func update(time: Double, baseline: Double, art: PokemonArt) -> Bool {
        let age = time - born
        guard age >= 0 else { return false }
        node.isHidden = false
        let grow = releasedFromBall ? min(1, max(0.001, age / 0.45)) : 1
        let growth = grow * grow * (3 - 2 * grow)
        // A serpent must uncoil head-first from the ball. Shrinking its entire
        // length puts its tail beside its head above water during reconstruction.
        let reconstructSerpent = releasedFromBall && species == .gyarados
        node.setScale(reconstructSerpent ? 1 : growth)
        node.alpha = reconstructSerpent ? min(1, age / 0.3) : 1
        if let spine { node.position = spine.position(at: spine.headDistance(at: age)) }
        else { node.position = trajectory.position(at: age) }
        if let rig {
            rig.animate(age: age, phase: phase)
        } else if let sprite {
            let velocity = trajectory.velocity(at: age)
            let direction = trajectory.distance >= 0 ? 1.0 : -1.0
            node.xScale = -direction * growth
            let limit = species == .magikarp ? 0.95 : 0.85
            var tilt = atan2(velocity.dy, max(abs(velocity.dx), 90)) * 0.6
            tilt = max(-limit, min(limit, tilt))
            if species == .magikarp { tilt += sin(age * 16 + phase) * 0.12 }
            node.zRotation = direction * tilt
            let speed = species == .magikarp ? 18.0 : 8.0
            let frame = Int((age * speed + phase).truncatingRemainder(dividingBy: .pi * 2) / (.pi * 2) * 32) % 32
            sprite.warpGeometry = art.warps[species]![max(0, frame)]
        }
        if releasedFromBall { setEnergyMix(max(0, 1 - age / 0.6), color: .cyan) }
        return age >= lifetime
    }
}
