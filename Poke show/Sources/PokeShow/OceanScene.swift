import Cocoa
import SpriteKit
import PokeShowCore

@MainActor final class OceanScene: SKScene {
    let settings: Settings
    let art: PokemonArt
    let seed: UInt64
    private(set) var sessionStatistics = ShowStatistics()
    var showMenu: (() -> Void)?
    let infoCenter = CGPoint(x: 28, y: 28)
    func infoHit(_ point: CGPoint) -> Bool { hypot(point.x - infoCenter.x, point.y - infoCenter.y) <= 17 }
    func updateStatistics(_ change: (inout ShowStatistics) -> Void) {
        change(&settings.statistics); change(&sessionStatistics)
    }
    var nextGoldens: [Species: Double] { goldenTimer.next.mapValues { max(0, $0 - time) } }
    private(set) var water: WaterRenderer!
    private(set) var effects: SplashEffects!
    private(set) var captures: CaptureSystem!
    private(set) var releasedCompletions: Set<UUID> = []
    private let air = SKCropNode()
    private(set) var jumps: [PokemonJump] = []
    private var impacts: [Impact] = []
    private var clock = SimulationClock()
    private var random: SeededRandom
    private var scheduler: JumpScheduler
    private var goldenTimer: GoldenEncounterTimer
    private(set) var goldenCounts: [String: Int] = [:]
    private(set) var releasedGoldenIDs: Set<UUID> = []
    private var waveTimer: WaveTimer
    private var waves: [TravelingWave] = []
    private(set) var waveCount = 0
    private(set) var tailOrderingPassed = true
    private(set) var completedSerpents = 0
    private(set) var completedSerpentCycles = 0
    private(set) var tailBreaches = 0
    private(set) var renderedModels: Set<Species> = []
    private(set) var maximumSerpentJointError = 0.0
    private(set) var maximumSerpentPathError = 0.0
    private(set) var maximumSerpentScaleDistortion = 0.0
    private(set) var time = 0.0
    var baseline = 90.0
    var targetBaseline = 90.0
    var showcase = false
    var previewFrozen = false
    private var nextParade = 0.0
    private(set) var counts: [String: Int] = [:]
    private(set) var peakActive = 0
    private(set) var peakParticles = 0
    private(set) var frames = 0

    init(size: CGSize, settings: Settings, art: PokemonArt, seed: UInt64) {
        self.settings = settings; self.art = art; self.seed = seed
        random = SeededRandom(seed: seed); scheduler = JumpScheduler(seed: seed)
        goldenTimer = GoldenEncounterTimer(seed: seed)
        waveTimer = WaveTimer(seed: seed)
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill
    }
    required init?(coder: NSCoder) { fatalError("Use init(size:settings:art:seed:)") }
    override func didMove(to view: SKView) {
        guard water == nil else { return }
        water = WaterRenderer(parent: self)
        air.maskNode = water.airMask; air.zPosition = 10
        addChild(air)
        effects = SplashEffects(parent: self)
        captures = CaptureSystem(scene: self, air: air)
        let info = SKShapeNode(circleOfRadius: 15)
        info.position = infoCenter; info.zPosition = 100
        info.fillColor = NSColor(calibratedRed: 0.04, green: 0.14, blue: 0.20, alpha: 0.9)
        info.strokeColor = NSColor.white.withAlphaComponent(0.65); info.lineWidth = 1
        let label = SKLabelNode(fontNamed: "HelveticaNeue-Medium")
        label.text = "i"; label.fontSize = 20; label.fontColor = .white
        label.verticalAlignmentMode = .center; label.position.y = 0.5
        info.addChild(label); addChild(info)
        renderWater()
    }
    override func didChangeSize(_ oldSize: CGSize) {
        guard water != nil else { return }
        clearJumps(); captures?.resize(width: size.width); renderWater()
    }
    func resetClock() { clock.resetFrame() }
    override func update(_ currentTime: TimeInterval) {
        guard !previewFrozen else { return }
        let dt = clock.tick(timestamp: currentTime)
        guard dt > 0, water != nil else { return }
        step(dt: dt)
    }
    func surface(_ x: Double) -> Double {
        OceanSurface.height(x: x, time: time, baseline: baseline, impacts: impacts, waves: waves)
    }
    func renderWater() { water?.update(size: size, baseline: baseline, time: time, impacts: impacts, waves: waves) }
    var nextWaveIn: Double? { settings.wavesEnabled ? waveTimer.nextTime.map { max(0, $0 - time) } : nil }
    func sendWave(automatic: Bool = false) {
        if waves.count >= 2 { waves.removeFirst() }
        waves.append(TravelingWave(born: time, amplitude: settings.waveSize.amplitude,
                                   width: random.value(76...100), speed: random.value(180...225)))
        waveCount += 1
        updateStatistics { if automatic { $0.automaticWaves += 1 } else { $0.manualWaves += 1 } }
        waveTimer.sentManually(at: time, cadence: settings.waveCadence)
    }
    func step(dt: Double) {
        time += dt; frames += 1
        updateStatistics { $0.activeSeconds += dt }
        baseline += (targetBaseline - baseline) * (1 - exp(-dt * 3))
        impacts.removeAll { time - $0.born > 4 }
        waves.removeAll { $0.finished(at: time, displayWidth: size.width) }
        if waveTimer.due(at: time, enabled: settings.wavesEnabled, cadence: settings.waveCadence) { sendWave(automatic: true) }
        if showcase && time >= nextParade { parade(); nextParade = time + 13 }
        var launchedGolden = false
        if !showcase && !captures.hasPendingRelease,
           let species = goldenTimer.due(at: time, enabled: settings.enabled,
                                         active: jumps.map(\.species), activity: settings.activity),
           spawn(species, variant: .golden) {
            goldenTimer.appeared(species, at: time)
            launchedGolden = true
        }
        let due = scheduler.due(at: time, enabled: captures.hasPendingRelease || launchedGolden ? [] : settings.enabled,
                                active: jumps.map(\.species), activity: settings.activity)
        for species in due {
            if !spawn(species) { scheduler.retry(species, at: time) }
        }
        for index in jumps.indices.reversed() {
            let jump = jumps[index], age = time - jump.born
            guard age >= 0 else { continue }
            let finished = jump.update(time: time, baseline: baseline, art: art)
            if jump.modelRig?.renderedVisiblePixels == true { renderedModels.insert(jump.species) }
            let p = jump.contactPoint
            if let serpent = jump.modelRig as? GyaradosRig {
                maximumSerpentJointError = max(maximumSerpentJointError, serpent.jointConnectionError)
                maximumSerpentScaleDistortion = max(maximumSerpentScaleDistortion, serpent.scaleDistortion)
                maximumSerpentPathError = max(maximumSerpentPathError, hypot(p.x - jump.node.position.x, p.y - jump.node.position.y))
            }
            let above = p.y > surface(p.x)
            if !jump.exited && above {
                jump.exited = true
                impact(x: p.x, power: jump.species.splash * 0.7, entry: false)
            }
            if !jump.entered && age > jump.trajectory.apexTime,
               jump.wasAbove && !above {
                jump.entered = true
                jump.entryX = p.x
                impact(x: p.x, power: jump.species.splash, entry: true)
            }
            jump.wasAbove = above
            if let tail = jump.tailPoint {
                let tailAbove = tail.y > surface(tail.x)
                if tailAbove && !jump.tailExited {
                    jump.tailExited = true
                    tailBreaches += 1
                    tailOrderingPassed = tailOrderingPassed && jump.entered
                    impact(x: tail.x, power: 0.35, entry: false)
                }
                if jump.tailWasAbove && !tailAbove && !jump.tailEntered {
                    jump.tailEntered = true; impact(x: tail.x, power: 0.55, entry: true)
                }
                jump.tailWasAbove = tailAbove
                if jump.entered && !jump.tailEntered && time - jump.lastBodySplash > 0.28 {
                    effects.splash(x: jump.entryX, y: surface(jump.entryX), time: time, power: 0.16, entry: true)
                    jump.lastBodySplash = time
                }
            }
            jump.previousAge = age
            if finished {
                if jump.releasedFromBall { releasedCompletions.insert(jump.id) }
                if jump.species == .gyarados {
                    completedSerpents += 1
                    if jump.entered && jump.tailExited && jump.tailEntered { completedSerpentCycles += 1 }
                }
                jump.node.removeFromParent(); jumps.remove(at: index)
                // A secondary Magikarp cannot end the cooldown of another still-active one.
                if !jumps.contains(where: { $0.species == jump.species }) {
                    scheduler.finished(jump.species, at: time, activity: settings.activity)
                }
            }
        }
        captures.update(dt: dt, time: time)
        effects.update(time: time, surface: { self.surface($0) })
        renderWater()
        peakActive = max(peakActive, jumps.filter { $0.active }.count)
        updateStatistics { $0.peakAirborne = max($0.peakAirborne, self.jumps.filter { $0.active }.count) }
        peakParticles = max(peakParticles, effects.particleCount)
    }
    func interactiveHit(at point: CGPoint) -> Bool {
        if infoHit(point) { return true }
        guard !isPaused, point.x >= 0, point.x <= size.width, point.y < size.height,
              point.y > surface(point.x), captures != nil else { return false }
        if captures.hitBall(at: point) != nil { return true }
        return captures.canCapture && jumps.contains {
            time - $0.born > ($0.releasedFromBall ? 0.55 : 0.03) && $0.hit(at: point, art: art)
        }
    }
    @discardableResult func handleClick(at point: CGPoint) -> Bool {
        if infoHit(point) { showMenu?(); return true }
        guard interactiveHit(at: point) else { return false }
        if let ball = captures.hitBall(at: point) { captures.release(ball); return true }
        guard let jump = jumps.sorted(by: { $0.node.zPosition > $1.node.zPosition }).first(where: {
            time - $0.born > ($0.releasedFromBall ? 0.55 : 0.03) && $0.hit(at: point, art: art)
        }) else { return false }
        jumps.removeAll { $0 === jump }
        scheduler.finished(jump.species, at: time, activity: settings.activity)
        captures.capture(jump, at: point)
        return true
    }
    func ballLanded(at x: Double) { impact(x: x, power: 0.38, entry: true) }
    @discardableResult func releaseCaptured(_ record: CapturedPokemon, from point: CGPoint) -> Bool {
        guard jumps.count < 6 else { return false }
        let body = record.bodyLength ?? 500
        let span = record.species == .gyarados ? min(330, body * 0.62) : (record.species == .magikarp ? 95 : 180)
        var direction = record.direction
        if (direction > 0 ? size.width - point.x : point.x) < span + 30 { direction = -direction }
        let end = min(max(point.x + direction * span, 25), size.width - 25)
        let rise: Double
        switch record.species {
        case .gyarados: rise = min(90, body * 0.16)
        case .magikarp: rise = 52
        case .lapras: rise = 90
        case .mantine, .finizen: rise = 120
        }
        let path = JumpTrajectory(startX: point.x, startY: point.y + 4, distance: end - point.x, rise: rise)
        let jump = PokemonJump(species: record.species, trajectory: path, born: time, size: record.size,
                               phase: record.phase, art: art, id: record.id, releasedFromBall: true,
                               landingY: surface(end) - record.size * 0.8 - 18, bodyLength: record.bodyLength,
                               variant: record.variant)
        air.addChild(jump.node); jumps.append(jump)
        if jump.variant == .golden { releasedGoldenIDs.insert(jump.id) }
        effects.ripple(x: point.x, time: time, power: 0.5)
        return true
    }
    private func impact(x: Double, power: Double, entry: Bool) {
        updateStatistics { $0.splashes += 1 }
        let y = surface(x)
        impacts.append(Impact(x: x, born: time, power: power))
        if impacts.count > 6 { impacts.removeFirst() }
        effects.splash(x: x, y: y, time: time, power: power, entry: entry)
    }
    @discardableResult func spawn(_ species: Species, lane: Int? = nil, delay: Double = 0.32,
                                 variant: PokemonVariant = .normal) -> Bool {
        guard jumps.count < 6 else { return false }
        let laneWidth = size.width / 5
        let scale = min(species.size * random.value(0.9...1.08), size.height * 0.32,
                        lane == nil ? size.width * 0.24 : laneWidth * 0.86)
        let radius = species == .gyarados ? scale * 0.18 + 24 : scale * 0.75 + 10
        guard size.width > radius * 2 + 20 else { return false }
        for _ in 0..<14 {
            let direction = random.value(0...1) > 0.5 ? 1.0 : -1.0
            let travel: ClosedRange<Double> = species == .gyarados ? 360...460 : (species == .magikarp ? 55...105 : 90...210)
            let distance = random.value(travel)
            let x: Double, end: Double
            if let lane {
                let center = laneWidth * (Double(lane) + 0.5)
                let span = species == .gyarados ? min(size.width * 0.27, 400) : max(15, laneWidth - scale - 20)
                x = center - direction * span * 0.5; end = center + direction * span * 0.5
            } else {
                x = random.value(radius...(size.width - radius))
                end = min(max(x + direction * distance, radius), size.width - radius)
                if abs(end - x) < (species == .gyarados ? 330 : 35) { continue }
            }
            let height = min(random.value(species.height), max(25, size.height - baseline - scale * 0.7 - 30))
            let y = species == .gyarados ? baseline - scale * 0.35 - 8 : baseline - scale * 0.7 - 10
            let path = JumpTrajectory(startX: x, startY: y, distance: end - x, rise: baseline + height - y)
            let born = time + delay
            var blocked = false
            if lane == nil {
                for other in jumps {
                    for sample in [0.2, 0.45, 0.7, 0.9] {
                        let age = path.duration * sample
                        let otherAge = born + age - other.born
                        guard otherAge >= 0 && otherAge <= other.trajectory.duration else { continue }
                        let a = path.position(at: age), b = other.trajectory.position(at: otherAge)
                        if hypot(a.x - b.x, a.y - b.y) < (scale + other.scale) * 0.38 { blocked = true }
                    }
                }
            }
            if blocked { continue }
            let jump = PokemonJump(species: species, trajectory: path, born: born, size: scale,
                                   phase: random.value(0...6), art: art, variant: variant)
            air.addChild(jump.node); jumps.append(jump)
            effects.ripple(x: x, time: time, power: 0.6)
            counts[species.rawValue, default: 0] += 1
            updateStatistics { $0.saw(species, variant: jump.variant) }
            if jump.variant == .golden { goldenCounts[species.rawValue, default: 0] += 1 }
            return true
        }
        return false
    }
    func parade(golden: Bool = false) {
        clearJumps()
        for (lane, species) in Species.allCases.enumerated() {
            spawn(species, lane: lane, delay: 0.25 + Double(lane) * 0.04,
                  variant: golden && species.canBeGolden ? .golden : .normal)
        }
        scheduler.postponeAll(until: time + 9)
    }
    func preview(_ species: Species, variant: PokemonVariant = .normal) {
        clearJumps()
        spawn(species, variant: variant)
        scheduler.postponeAll(until: time + (jumps.first?.lifetime ?? 6) + 1)
    }
    func clearJumps() {
        for jump in jumps { jump.node.removeFromParent() }
        jumps.removeAll(); impacts.removeAll(); effects?.clear()
        scheduler.postponeAll(until: time)
    }
    func removeDisabled() {
        for i in jumps.indices.reversed() where !settings.enabled.contains(jumps[i].species) {
            let jump = jumps.remove(at: i); jump.node.removeFromParent()
            scheduler.retry(jump.species, at: time)
        }
    }
    func report() -> [String: Any] {
        ["simulationSeconds": time, "frames": frames, "speciesAppearances": counts,
         "goldenAppearances": goldenCounts, "releasedGoldenCount": releasedGoldenIDs.count,
         "nextGoldenAt": Dictionary(uniqueKeysWithValues: goldenTimer.next.map { ($0.key.rawValue, $0.value) }),
         "activeJumps": jumps.count, "peakActive": peakActive, "particles": effects.particleCount,
         "peakParticles": peakParticles, "loadedArtwork": art.textures.count,
         "travelingWaves": waveCount, "tailOrderingPassed": tailOrderingPassed, "completedSerpents": completedSerpents,
         "completedSerpentCycles": completedSerpentCycles, "tailBreaches": tailBreaches,
         "maximumSerpentJointError": maximumSerpentJointError, "maximumSerpentPathError": maximumSerpentPathError,
         "maximumSerpentScaleDistortion": maximumSerpentScaleDistortion,
         "captures": captures.captures, "floatingBalls": captures.floatingCount,
         "ballLandings": captures.landings, "releases": captures.releases,
         "releasedCompletions": releasedCompletions.count,
         "rendered3DModels": renderedModels.map(\.rawValue).sorted(), "bundled3DModels": art.models.count,
         "baselinePoints": baseline, "displayWidth": size.width, "displayHeight": size.height]
    }
}
