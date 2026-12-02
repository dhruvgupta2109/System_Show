import Cocoa
import SpriteKit
import PokeShowCore

@MainActor final class CaptureEncounter {
    enum Stage { case throwing, absorbing, falling, floating, releasing }
    let record: CapturedPokemon
    let ball: PokeballNode
    let holder = SKNode()
    let beam = SKShapeNode()
    let sparks = SKNode()
    let reflection: SKSpriteNode
    var pokemon: PokemonJump?
    var stage: Stage
    var stageBegan: Double
    var motion: FloatingBallMotion
    let capturePoint: CGPoint
    let throwStart: CGPoint
    let destination: CGPoint
    var releasedAt: Double?
    var lastRipple = 0.0
    var holding: Bool { releasedAt == nil }
    var clickable: Bool { stage == .floating }
    init(record: CapturedPokemon, point: CGPoint, start: CGPoint, destination: CGPoint, time: Double,
         floating: Bool = false) {
        self.record = record; capturePoint = point; throwStart = start; self.destination = destination
        ball = PokeballNode(kind: record.ballKind)
        reflection = SKSpriteNode(texture: BallArtwork.texture(record.ballKind, closed: true))
        stage = floating ? .floating : .throwing; stageBegan = time
        motion = FloatingBallMotion(position: floating ? start : destination, variation: record.phase, floating: floating)
        ball.position = start; ball.zPosition = 8
        holder.position = point; holder.zPosition = 7
        beam.fillColor = NSColor.systemRed.withAlphaComponent(0.5); beam.strokeColor = .clear; beam.zPosition = 9
        sparks.zPosition = 10
        for i in 0..<22 {
            let dot = SKShapeNode(circleOfRadius: i % 4 == 0 ? 2.2 : 1.1)
            dot.fillColor = i % 3 == 0 ? .white : NSColor(calibratedRed: 1, green: 0.4, blue: 0.48, alpha: 1)
            dot.strokeColor = .clear; dot.blendMode = .add; sparks.addChild(dot)
        }
        sparks.alpha = 0
        reflection.size = CGSize(width: 29, height: 8); reflection.yScale = -1
        reflection.alpha = 0; reflection.zPosition = 7
    }
    func remove() {
        ball.removeFromParent(); holder.removeFromParent(); beam.removeFromParent()
        sparks.removeFromParent(); reflection.removeFromParent()
    }
}

@MainActor final class CaptureSystem {
    private(set) var encounters: [CaptureEncounter] = []
    private weak var scene: OceanScene?
    private let air: SKNode
    private var lastSaved = 0.0
    private var ballRandom: SeededRandom
    private var queuedReleases: Set<UUID> = []
    private var nextQueuedRelease = 0.0
    var queuedCount: Int { queuedReleases.count }
    var heldCount: Int { encounters.filter(\.holding).count }
    private(set) var captures = 0
    private(set) var landings = 0
    private(set) var releases = 0
    private(set) var releasedIDs: Set<UUID> = []
    private(set) var capturedSpecies: Set<Species> = []
    var canCapture: Bool { encounters.filter(\.holding).count < 64 }
    var floatingCount: Int { encounters.filter { $0.stage == .floating }.count }
    var hasPendingRelease: Bool { !queuedReleases.isEmpty || encounters.contains { $0.stage == .releasing && $0.releasedAt == nil } }
    init(scene: OceanScene, air: SKNode) {
        self.scene = scene; self.air = air
        ballRandom = SeededRandom(seed: scene.seed ^ 0xBA115E1EC710)
        for record in scene.settings.capturedBalls.prefix(64) {
            let x = min(max(record.fraction, 0.02), 0.98) * scene.size.width
            let point = CGPoint(x: x, y: scene.surface(x) + PokeballNode.radius * 0.45)
            let actor = CaptureEncounter(record: record, point: point, start: point, destination: point,
                                         time: scene.time, floating: true)
            attach(actor)
        }
        scene.updateStatistics { $0.peakHeld = max($0.peakHeld, self.heldCount) }
    }
    private func attach(_ actor: CaptureEncounter) {
        guard let scene else { return }
        air.addChild(actor.holder); air.addChild(actor.ball); air.addChild(actor.beam); air.addChild(actor.sparks)
        scene.addChild(actor.reflection); encounters.append(actor)
    }
    func capture(_ pokemon: PokemonJump, at point: CGPoint) {
        guard let scene, canCapture else { return }
        let x = min(max(point.x + 22, 25), scene.size.width - 25)
        let destination = CGPoint(x: x, y: min(max(point.y + 18, scene.surface(x) + 42), scene.size.height - 35))
        let start = CGPoint(x: min(max(x + (pokemon.trajectory.distance > 0 ? -65 : 65), 25), scene.size.width - 25),
                            y: scene.surface(x) + 9)
        let record = CapturedPokemon(id: pokemon.id, species: pokemon.species, variant: pokemon.variant, size: pokemon.scale,
                                    phase: pokemon.phase, direction: pokemon.trajectory.distance >= 0 ? 1 : -1,
                                    bodyLength: (pokemon.modelRig as? GyaradosRig)?.bodyLength,
                                    fraction: x / scene.size.width,
                                    ballKind: PokeballKind.choose(for: pokemon.species, variant: pokemon.variant, using: &ballRandom))
        let actor = CaptureEncounter(record: record, point: point, start: start, destination: destination, time: scene.time)
        actor.pokemon = pokemon
        let originalPosition = pokemon.node.position
        pokemon.node.removeFromParent()
        pokemon.node.position = CGPoint(x: originalPosition.x - point.x, y: originalPosition.y - point.y)
        actor.holder.addChild(pokemon.node)
        attach(actor); captures += 1; capturedSpecies.insert(pokemon.species)
        scene.updateStatistics { $0.caught(record); $0.peakHeld = max($0.peakHeld, self.heldCount) }
        save()
    }
    func hitBall(at point: CGPoint) -> CaptureEncounter? {
        guard let scene, point.y > scene.surface(point.x) else { return nil }
        return encounters.reversed().first { actor in
            actor.clickable && hypot(point.x - actor.ball.position.x, point.y - actor.ball.position.y) <= PokeballNode.radius - 0.5
        }
    }
    func release(_ actor: CaptureEncounter) {
        guard let scene, actor.clickable else { return }
        queuedReleases.remove(actor.record.id)
        actor.stage = .releasing; actor.stageBegan = scene.time
        actor.ball.pose(open: 0, glow: 0.2, color: .cyan)
    }
    func releaseAll() {
        queuedReleases.formUnion(encounters.filter(\.holding).map { $0.record.id })
    }
    func releaseWhenReady(_ id: UUID) {
        guard encounters.contains(where: { $0.record.id == id && $0.holding }) else { return }
        queuedReleases.insert(id)
    }
    func update(dt: Double, time: Double) {
        guard let scene else { return }
        // Soft separation lets balls drift together without sitting on top of one another.
        for i in encounters.indices where encounters[i].stage == .floating {
            for j in encounters.indices where j > i && encounters[j].stage == .floating {
                let dx = Double(encounters[j].motion.position.x - encounters[i].motion.position.x)
                if abs(dx) < 35 {
                    let force: Double = (35.0 - abs(dx)) * dt * 3.0
                    let impulse: Double = dx >= 0 ? force : -force
                    encounters[i].motion.nudge(-impulse); encounters[j].motion.nudge(impulse)
                }
            }
        }
        var removed = false
        for i in encounters.indices.reversed() {
            let actor = encounters[i], age = time - actor.stageBegan
            switch actor.stage {
            case .throwing:
                let u = min(1, age / 0.28), arc = sin(u * .pi) * 28
                actor.ball.position = CGPoint(x: actor.throwStart.x + (actor.destination.x - actor.throwStart.x) * u,
                                              y: actor.throwStart.y + (actor.destination.y - actor.throwStart.y) * u + arc)
                actor.ball.zRotation = -actor.record.direction * u * .pi * 2
                if u >= 1 { actor.stage = .absorbing; actor.stageBegan = time; actor.ball.zRotation = 0 }
            case .absorbing:
                let u = min(1, max(0, (age - 0.12) / 0.58)), eased = u * u * (3 - 2 * u)
                actor.ball.position = actor.destination
                actor.ball.pose(open: min(1, age / 0.15) * (1 - max(0, (age - 0.65) / 0.15)),
                                glow: sin(min(1, age / 0.85) * .pi), color: BallArtwork.energy(actor.record.ballKind))
                actor.holder.position = CGPoint(x: actor.capturePoint.x + (actor.destination.x - actor.capturePoint.x) * eased,
                                                y: actor.capturePoint.y + (actor.destination.y - actor.capturePoint.y) * eased)
                actor.holder.setScale(max(0.001, 1 - eased)); actor.holder.alpha = 1 - pow(u, 4)
                actor.pokemon?.setEnergyMix(min(1, u * 1.6), color: .systemRed)
                drawBeam(actor, from: actor.destination, to: actor.holder.position, width: 12 * (1 - u) + 2, alpha: sin(u * .pi))
                poseSparks(actor, u: u, releasing: false)
                if age >= 0.85 {
                    actor.pokemon?.node.removeFromParent(); actor.pokemon = nil; actor.holder.removeFromParent()
                    actor.beam.path = nil; actor.sparks.alpha = 0
                    actor.stage = .falling; actor.stageBegan = time
                    actor.motion = FloatingBallMotion(position: actor.destination,
                        velocity: CGVector(dx: actor.record.direction * 25, dy: 45), variation: actor.record.phase)
                }
            case .falling, .floating:
                if actor.motion.step(dt: dt, time: time, width: scene.size.width, surface: scene.surface) {
                    actor.stage = .floating; actor.stageBegan = time; landings += 1
                    scene.ballLanded(at: actor.motion.position.x)
                    save()
                }
                actor.ball.position = actor.motion.position; actor.ball.zRotation = actor.motion.rotation
                actor.ball.pose(open: 0, glow: actor.stage == .falling ? exp(-age * 6) * 0.4 : 0)
                if actor.stage == .floating {
                    actor.reflection.position = CGPoint(x: actor.motion.position.x, y: scene.surface(actor.motion.position.x) - 4)
                    actor.reflection.alpha = 0.13
                    if time - actor.lastRipple > 1.4 {
                        scene.effects.ripple(x: actor.motion.position.x, time: time, power: 0.13); actor.lastRipple = time
                    }
                }
            case .releasing:
                actor.motion.step(dt: dt, time: time, width: scene.size.width, surface: scene.surface)
                actor.ball.position = actor.motion.position
                actor.ball.zRotation *= exp(-dt * 8)
                actor.ball.pose(open: min(1, age / 0.2), glow: 0.6 + sin(age * 8) * 0.2, color: .cyan)
                if actor.releasedAt == nil && age >= 0.2,
                   scene.releaseCaptured(actor.record, from: actor.motion.position) {
                    actor.releasedAt = time; releases += 1; releasedIDs.insert(actor.record.id); save()
                    scene.updateStatistics { $0.released(actor.record) }
                    scene.settings.saveStatistics()
                }
                if let releasedAt = actor.releasedAt {
                    let u = min(1, (time - releasedAt) / 1.0)
                    poseSparks(actor, u: u, releasing: true)
                    actor.ball.pose(open: 1 - max(0, (u - 0.5) * 2), glow: max(0, 1 - u), color: .cyan)
                    actor.ball.position.y -= max(0, u - 0.5) * 65
                    actor.ball.alpha = 1 - pow(u, 2); actor.reflection.alpha = 0.13 * (1 - u)
                    if u >= 1 { actor.remove(); encounters.remove(at: i); removed = true }
                }
            }
            if actor.clickable && queuedReleases.contains(actor.record.id) && time >= nextQueuedRelease {
                release(actor); nextQueuedRelease = time + 0.4
            }
        }
        if removed || time - lastSaved > 6 { save(); lastSaved = time }
    }
    private func drawBeam(_ actor: CaptureEncounter, from a: CGPoint, to b: CGPoint, width: Double, alpha: Double) {
        let d = max(1, hypot(b.x - a.x, b.y - a.y)), sx = -(b.y - a.y) / d, sy = (b.x - a.x) / d
        let path = CGMutablePath()
        path.move(to: CGPoint(x: a.x + sx * 3, y: a.y + sy * 3))
        path.addLine(to: CGPoint(x: b.x + sx * width, y: b.y + sy * width))
        path.addLine(to: CGPoint(x: b.x - sx * width, y: b.y - sy * width))
        path.addLine(to: CGPoint(x: a.x - sx * 3, y: a.y - sy * 3)); path.closeSubpath()
        actor.beam.path = path; actor.beam.alpha = alpha
    }
    private func poseSparks(_ actor: CaptureEncounter, u: Double, releasing: Bool) {
        actor.sparks.alpha = sin(u * .pi)
        let origin = releasing ? actor.motion.position : actor.destination
        for (i, node) in actor.sparks.children.enumerated() {
            let angle = Double(i) * 2.39996 + (releasing ? u : -u) * 2
            let radius = (releasing ? u : 1 - u) * Double(22 + i * 2)
            node.position = CGPoint(x: origin.x + cos(angle) * radius, y: origin.y + sin(angle) * radius * 0.7 + (releasing ? u * 20 : 0))
            (node as? SKShapeNode)?.fillColor = releasing ? (i % 3 == 0 ? .white : .cyan) : .systemRed
            node.setScale(1 - u * 0.5)
        }
    }
    func resize(width: Double) { for actor in encounters { actor.motion.resize(width: width) } }
    func save() {
        guard let scene else { return }
        let records = encounters.filter(\.holding).map { actor in
            var record = actor.record
            let x = actor.stage == .throwing || actor.stage == .absorbing ? actor.destination.x : actor.motion.position.x
            record.fraction = min(0.98, max(0.02, x / max(1, scene.size.width))); return record
        }
        if scene.settings.capturedBalls != records { scene.settings.capturedBalls = records }
        scene.settings.saveStatistics()
    }
}
