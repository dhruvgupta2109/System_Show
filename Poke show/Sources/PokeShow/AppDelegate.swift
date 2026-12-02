import Cocoa
import SpriteKit
import SceneKit
import Metal
import PokeShowCore

struct LaunchOptions {
    var showcase = false
    var diagnose = false
    var smokeSeconds: Double?
    var interactionSeconds: Double?
    var previewPath: String?
    var previewSpecies: Species?
    var previewTime = 1.1
    var previewWave = false
    var previewNative = false
    var previewHold = false
    var golden = false
    var showControls = false
    var releaseAllTest = false
    var guideExportPath: String?
    var ballExportPath: String?
    var interactionStage: String?
    var reportPath: String?
    var seed = UInt64.random(in: 0...UInt64.max)
    init(arguments: [String] = CommandLine.arguments) {
        var i = 1
        while i < arguments.count {
            switch arguments[i] {
            case "--showcase": showcase = true
            case "--diagnose": diagnose = true
            case "--smoke-test":
                if i + 1 < arguments.count { i += 1; smokeSeconds = max(8, Double(arguments[i]) ?? 16) }
            case "--interaction-test":
                if i + 1 < arguments.count { i += 1; interactionSeconds = max(12, Double(arguments[i]) ?? 16) }
            case "--interaction-stage":
                if i + 1 < arguments.count { i += 1; interactionStage = arguments[i] }
            case "--render-preview":
                if i + 1 < arguments.count { i += 1; previewPath = arguments[i] }
            case "--preview-species":
                if i + 1 < arguments.count { i += 1; previewSpecies = Species(rawValue: arguments[i]) }
            case "--preview-time":
                if i + 1 < arguments.count { i += 1; previewTime = max(0, Double(arguments[i]) ?? 1.1) }
            case "--preview-wave": previewWave = true
            case "--preview-native": previewNative = true
            case "--preview-hold": previewHold = true
            case "--preview-golden", "--golden-test": golden = true
            case "--show-controls": showControls = true
            case "--release-all-test": releaseAllTest = true
            case "--export-golden-guide":
                if i + 1 < arguments.count { i += 1; guideExportPath = arguments[i] }
            case "--export-balls":
                if i + 1 < arguments.count { i += 1; ballExportPath = arguments[i] }
            case "--report":
                if i + 1 < arguments.count { i += 1; reportPath = arguments[i] }
            case "--seed":
                if i + 1 < arguments.count { i += 1; seed = UInt64(arguments[i]) ?? 42 }
            default: break
            }
            i += 1
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let options: LaunchOptions
    let settings: Settings
    let dock = DockTracker()
    var window: DesktopOverlay!
    var view: OceanView!
    private var input: OceanInput!
    var scene: OceanScene!
    private var statusItem: NSStatusItem!
    private var pauseItem: NSMenuItem!
    private var activityItems: [NSMenuItem] = []
    private var heightItems: [NSMenuItem] = []
    private var pokemonItems: [NSMenuItem] = []
    private var economyItem: NSMenuItem!
    private var wavesItem: NSMenuItem!
    private var waveCountdownItem: NSMenuItem!
    private var waveCadenceItems: [NSMenuItem] = []
    private var waveSizeItems: [NSMenuItem] = []
    private var layoutTimer: Timer?
    private var userPaused = false
    private var systemSleeping = false
    private var sessionActive = true
    private var smokePausePassed = false
    private var smokeResumePassed = false
    private var smokeControlsPassed = false
    private var smokeTimeBeforePause = 0.0
    private var dashboard: OceanDashboardController?
    var dashboardPaused: Bool { userPaused }

    init(options: LaunchOptions) {
        self.options = options
        settings = Settings(testing: options.smokeSeconds != nil || options.interactionSeconds != nil || options.previewPath != nil
                            || options.guideExportPath != nil || options.ballExportPath != nil)
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let layout = dock.layout(offset: settings.offset) else { fail("No connected display was found."); return }
        do {
            let art = try PokemonArt()
            window = DesktopOverlay(screen: layout.screen)
            view = OceanView(frame: CGRect(origin: .zero, size: layout.screen.frame.size))
            view.allowsTransparency = true
            view.preferredFramesPerSecond = settings.economy ? 30 : 60
            view.ignoresSiblingOrder = true
            scene = OceanScene(size: layout.screen.frame.size, settings: settings, art: art, seed: options.seed)
            scene.baseline = layout.baseline; scene.targetBaseline = layout.baseline
            scene.showcase = options.showcase || options.smokeSeconds != nil
            view.presentScene(scene)
            window.contentView = view
            window.setFrame(layout.screen.frame, display: true)
            window.orderFrontRegardless()
            input = OceanInput(window: window, view: view, scene: scene)
            view.onInteraction = { [weak self] in
                guard let self else { return }
                self.scene.previewFrozen = false
                self.input.refresh()
            }
            setupMenu()
            scene.showMenu = { [weak self] in self?.showDashboard() }
            observeLifecycle()
            layoutTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshLayout() }
            }
            if let seconds = options.smokeSeconds { configureSmoke(seconds: seconds) }
            if let seconds = options.interactionSeconds { configureInteractionTest(seconds: seconds) }
            if let path = options.previewPath { configurePreview(path: path) }
            if let path = options.guideExportPath { exportGoldenGuide(path: path) }
            if let path = options.ballExportPath { exportBallSheet(path: path) }
            if options.showControls { showDashboard() }
        } catch { fail(error.localizedDescription) }
    }
    func applicationWillTerminate(_ notification: Notification) {
        layoutTimer?.invalidate()
        input?.stop(); scene?.captures?.save()
        settings.saveStatistics()
        NSStatusBar.system.removeStatusItem(statusItem)
    }
    private func fail(_ message: String) {
        fputs("Poke Show: \(message)\n", stderr)
        if options.smokeSeconds == nil && options.previewPath == nil {
            let alert = NSAlert(); alert.messageText = "Poke Show could not start"
            alert.informativeText = message; alert.runModal()
        }
        exit(1)
    }
    private func observeLifecycle() {
        NotificationCenter.default.addObserver(self, selector: #selector(refreshLayout),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            center.addObserver(self, selector: #selector(sleep), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(self, selector: #selector(wake), name: name, object: nil)
        }
        center.addObserver(self, selector: #selector(lock), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(unlock), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
    }
    @objc func refreshLayout() {
        guard let window, let scene, let layout = dock.layout(offset: settings.offset) else { return }
        if window.frame != layout.screen.frame {
            window.setFrame(layout.screen.frame, display: true)
            view.setFrameSize(layout.screen.frame.size)
            scene.size = layout.screen.frame.size
        }
        scene.targetBaseline = layout.baseline
        if !userPaused && !systemSleeping && sessionActive && view.isPaused { resumeRendering() }
    }
    @objc private func sleep() { systemSleeping = true; suspendRendering() }
    @objc private func wake() {
        systemSleeping = false; refreshLayout(); resumeRendering()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.resumeRendering() }
    }
    @objc private func lock() { sessionActive = false; suspendRendering() }
    @objc private func unlock() { sessionActive = true; wake() }
    private func suspendRendering() { scene?.isPaused = true; view?.isPaused = true }
    private func resumeRendering() {
        guard !userPaused, !systemSleeping, sessionActive, CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        scene?.resetClock(); scene?.isPaused = false; view?.isPaused = false
        window?.orderFrontRegardless()
    }
    private func item(_ title: String, action: Selector?, key: String = "", tag: Int = 0) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: key)
        result.target = self; result.tag = tag
        return result
    }
    private func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Poke Show")
        statusItem.button?.toolTip = "Poke Show — Pokémon ocean"
        let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false
        let title = item("Poke Show", action: nil); title.isEnabled = false; menu.addItem(title)
        let hint = item("Click Pokémon to catch · Click balls to release", action: nil)
        hint.isEnabled = false; menu.addItem(hint)
        menu.addItem(.separator())
        menu.addItem(item("Stats & Field Guide…", action: #selector(showDashboard)))
        menu.addItem(item("Release All Captured Pokémon", action: #selector(releaseAllPokemon)))
        pauseItem = item("Pause", action: #selector(togglePause), key: "p"); menu.addItem(pauseItem)
        menu.addItem(item("Show All Five", action: #selector(showAll), key: "s"))
        let previews = item("Preview One Pokémon", action: nil); let previewMenu = NSMenu()
        for (index, species) in Species.allCases.enumerated() {
            previewMenu.addItem(item(species.name, action: #selector(previewPokemon(_:)), tag: index))
        }
        previews.submenu = previewMenu; menu.addItem(previews)
        let activity = item("Activity", action: nil); let levels = NSMenu()
        for (index, value) in Activity.allCases.enumerated() {
            let option = item(value.title, action: #selector(setActivity(_:)), tag: index)
            activityItems.append(option); levels.addItem(option)
        }
        activity.submenu = levels; menu.addItem(activity)
        let height = item("Water Above Dock", action: nil); let heights = NSMenu()
        for offset in [0, 10, 20, 30, 40] {
            let option = item("\(offset) pt", action: #selector(setHeight(_:)), tag: offset)
            heightItems.append(option); heights.addItem(option)
        }
        height.submenu = heights; menu.addItem(height)
        let waves = item("Waves", action: nil); let waveMenu = NSMenu(); waveMenu.delegate = self
        wavesItem = item("Automatic Waves", action: #selector(toggleWaves))
        waveMenu.addItem(wavesItem)
        waveMenu.addItem(item("Send Wave Left → Right Now", action: #selector(sendWave), key: "w"))
        waveCountdownItem = item("Next Wave", action: nil); waveCountdownItem.isEnabled = false
        waveMenu.addItem(waveCountdownItem)
        waveMenu.addItem(.separator())
        let interval = item("Wave Timer", action: nil); let intervals = NSMenu()
        for (index, cadence) in WaveCadence.allCases.enumerated() {
            let option = item(cadence.title, action: #selector(setWaveCadence(_:)), tag: index)
            waveCadenceItems.append(option); intervals.addItem(option)
        }
        interval.submenu = intervals; waveMenu.addItem(interval)
        let waveSize = item("Wave Size", action: nil); let sizes = NSMenu()
        for (index, size) in WaveSize.allCases.enumerated() {
            let option = item(size.title, action: #selector(setWaveSize(_:)), tag: index)
            waveSizeItems.append(option); sizes.addItem(option)
        }
        waveSize.submenu = sizes; waveMenu.addItem(waveSize)
        waves.submenu = waveMenu; menu.addItem(waves)
        let pokemon = item("Pokémon", action: nil); let speciesMenu = NSMenu()
        for (index, species) in Species.allCases.enumerated() {
            let option = item(species.name, action: #selector(toggleSpecies(_:)), tag: index)
            pokemonItems.append(option); speciesMenu.addItem(option)
        }
        pokemon.submenu = speciesMenu; menu.addItem(pokemon)
        economyItem = item("Economy Mode · 30 fps", action: #selector(toggleEconomy)); menu.addItem(economyItem)
        menu.addItem(.separator())
        menu.addItem(item("Enable Precise Dock Tracking…", action: #selector(enableTracking)))
        menu.addItem(item("How to Test…", action: #selector(showGuide)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Poke Show", action: #selector(quit), key: "q"))
        statusItem.menu = menu; menuNeedsUpdate(menu)
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        pauseItem.title = userPaused ? "Resume" : "Pause"
        for item in activityItems { item.state = Activity.allCases[item.tag] == settings.activity ? .on : .off }
        for item in heightItems { item.state = Double(item.tag) == settings.offset ? .on : .off }
        for item in pokemonItems { item.state = settings.enabled.contains(Species.allCases[item.tag]) ? .on : .off }
        economyItem.state = settings.economy ? .on : .off
        wavesItem.state = settings.wavesEnabled ? .on : .off
        waveCountdownItem.title = settings.wavesEnabled
            ? "Next Wave in \(Int(ceil(scene.nextWaveIn ?? 0))) s" : "Wave Timer Stopped"
        for item in waveCadenceItems { item.state = WaveCadence.allCases[item.tag] == settings.waveCadence ? .on : .off }
        for item in waveSizeItems { item.state = WaveSize.allCases[item.tag] == settings.waveSize ? .on : .off }
    }
    @objc func togglePause() {
        userPaused.toggle()
        if userPaused { suspendRendering() } else { resumeRendering() }
    }
    @objc func showDashboard() {
        if dashboard == nil { dashboard = OceanDashboardController(app: self) }
        dashboard?.open()
    }
    @objc private func releaseAllPokemon() { performDashboardAction(.releaseAll) }
    func performDashboardAction(_ action: DashboardAction) {
        func animate() {
            scene.previewFrozen = false
            if userPaused { togglePause() }
            resumeRendering()
        }
        switch action {
        case .pause: togglePause()
        case .releaseAll: animate(); scene.captures.releaseAll()
        case .release(let id): animate(); scene.captures.releaseWhenReady(id)
        case .wave: animate(); scene.sendWave()
        case .showAll: animate(); scene.parade()
        case .preview(let species): animate(); scene.preview(species)
        case .activity(let activity): settings.activity = activity
        case .offset(let offset): settings.offset = offset; refreshLayout()
        case .waves(let enabled): settings.wavesEnabled = enabled
        case .cadence(let cadence): settings.waveCadence = cadence
        case .waveSize(let size): settings.waveSize = size
        case .economy(let enabled): settings.economy = enabled; view.preferredFramesPerSecond = enabled ? 30 : 60
        case .species(let species, let enabled):
            if enabled { settings.enabled.insert(species) } else { settings.enabled.remove(species) }
            scene.removeDisabled()
        case .tracking: enableTracking()
        case .quit: quit()
        }
        if let menu = statusItem.menu { menuNeedsUpdate(menu) }
    }
    private func writeImage(_ image: NSImage, path: String) {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(3) }
        do { try data.write(to: URL(fileURLWithPath: path), options: .atomic); print("Artwork saved: \(path)") }
        catch { fail(error.localizedDescription) }
        NSApp.terminate(nil)
    }
    private func exportGoldenGuide(path: String) {
        let pathCurve = JumpTrajectory(startX: 0, startY: 0, distance: 390, rise: 140)
        let rig = GyaradosRig(spine: BreachSpine(trajectory: pathCurve), source: scene.art.models[.gyarados]!)
        rig.applyGoldenPalette(); rig.animate(age: 1.2, phase: 0)
        let points = rig.bones.values.map { $0.simdWorldPosition }
        let minX = points.map(\.x).min()!, maxX = points.map(\.x).max()!
        let minY = points.map(\.y).min()!, maxY = points.map(\.y).max()!
        rig.camera.simdPosition = SIMD3((minX + maxX) / 2, (minY + maxY) / 2, 2000)
        rig.camera.camera!.orthographicScale = Double(max(maxX - minX, maxY - minY) + 220) / 2
        writeImage(rig.renderer.snapshot(atTime: 1.2, with: CGSize(width: 600, height: 600),
                                        antialiasingMode: .multisampling4X), path: path)
    }
    private func exportBallSheet(path: String) {
        let image = NSImage(size: CGSize(width: 800, height: 350), flipped: false) { _ in
            NSColor(calibratedWhite: 0.08, alpha: 1).setFill(); NSBezierPath(rect: CGRect(x:0,y:0,width:800,height:350)).fill()
            for (index, kind) in PokeballKind.allCases.enumerated() {
                let x = CGFloat(index % 5) * 160, y = CGFloat(1 - index / 5) * 175
                BallArtwork.image(kind).draw(in: CGRect(x: x + 24, y: y + 36, width: 112, height: 112))
                (kind.name as NSString).draw(at: CGPoint(x: x + 28, y: y + 13),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white])
            }
            return true
        }
        writeImage(image, path: path)
    }
    @objc private func showAll() {
        if userPaused { togglePause() }
        scene.parade()
    }
    @objc private func previewPokemon(_ sender: NSMenuItem) {
        if userPaused { togglePause() }
        scene.preview(Species.allCases[sender.tag])
    }
    @objc private func toggleWaves() { settings.wavesEnabled.toggle() }
    @objc private func sendWave() {
        if userPaused { togglePause() }
        scene.sendWave()
    }
    @objc private func setWaveCadence(_ sender: NSMenuItem) { settings.waveCadence = WaveCadence.allCases[sender.tag] }
    @objc private func setWaveSize(_ sender: NSMenuItem) { settings.waveSize = WaveSize.allCases[sender.tag] }
    @objc private func setActivity(_ sender: NSMenuItem) { settings.activity = Activity.allCases[sender.tag] }
    @objc private func setHeight(_ sender: NSMenuItem) { settings.offset = Double(sender.tag); refreshLayout() }
    @objc private func toggleSpecies(_ sender: NSMenuItem) {
        let species = Species.allCases[sender.tag]
        if settings.enabled.contains(species) { settings.enabled.remove(species) }
        else { settings.enabled.insert(species) }
        scene.removeDisabled()
    }
    @objc private func toggleEconomy() {
        settings.economy.toggle(); view.preferredFramesPerSecond = settings.economy ? 30 : 60
    }
    @objc private func enableTracking() { dock.requestPermission(); refreshLayout() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func showGuide() {
        let alert = NSAlert(); alert.messageText = "Testing Poke Show"
        alert.informativeText = """
        • Choose Show All Five to see every Pokémon together.
        • Magikarp makes short hops; Gyarados jumps much higher.
        • Try Activity → Busy for more overlapping jumps.
        • Preview One Pokémon isolates an animation. Gyarados's body and tail follow its head through one arc.
        • Waves → Send Wave Left → Right Now sends a rolling breaker. Automatic Waves has its own timer.
        • Pause freezes both the water and the Pokémon. Resume continues them.
        • Click an airborne Pokémon to catch it. Click its floating Poké Ball to release it.
        • Empty areas pass clicks through to your apps and Dock. Captured Pokémon are remembered after quitting.
        • Adjust Water Above Dock and test hiding or resizing the Dock.
        • Economy Mode lowers animation to 30 fps.

        Accessibility is optional; it improves tracking of a moving or hidden Dock. Everything runs offline.
        """
        alert.addButton(withTitle: "Done"); NSApp.activate(ignoringOtherApps: true); alert.runModal()
    }
    private func configureSmoke(seconds: Double) {
        settings.activity = .busy
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self else { return }
            self.smokeTimeBeforePause = self.scene.time
            if let menu = self.statusItem.menu { menu.performActionForItem(at: menu.index(of: self.pauseItem)) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self else { return }
            self.smokePausePassed = abs(self.scene.time - self.smokeTimeBeforePause) < 0.001
            if let menu = self.statusItem.menu { menu.performActionForItem(at: menu.index(of: self.pauseItem)) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { [weak self] in self?.wake() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self else { return }
            self.smokeResumePassed = self.scene.time > self.smokeTimeBeforePause + 0.1
            self.toggleEconomy()
            let economyPassed = self.settings.economy && self.view.preferredFramesPerSecond == 30
            self.toggleEconomy()
            let previousBaseline = self.scene.targetBaseline
            self.setHeight(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(40))
            let heightPassed = self.settings.offset == 40 && abs(self.scene.targetBaseline - previousBaseline - 20) < 0.5
            self.setHeight(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(20))
            self.toggleSpecies(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(0))
            let disablePassed = !self.settings.enabled.contains(.magikarp)
                && !self.scene.jumps.contains(where: { $0.species == .magikarp })
            self.toggleSpecies(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(0))
            self.smokeControlsPassed = economyPassed && heightPassed && disablePassed
                && self.settings.enabled.contains(.magikarp)
            self.toggleWaves()
            let waveStopped = !self.settings.wavesEnabled && self.scene.nextWaveIn == nil
            self.toggleWaves()
            self.setWaveCadence(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(0))
            let intervalPassed = self.settings.waveCadence == .frequent
            self.setWaveCadence(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(1))
            self.setWaveSize(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(2))
            let sizePassed = self.settings.waveSize == .surging
            self.setWaveSize(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(1))
            self.sendWave()
            self.smokeControlsPassed = self.smokeControlsPassed && waveStopped && intervalPassed && sizePassed
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            var report = self.scene.report()
            report["clickThrough"] = !self.input.route(at: CGPoint(x: 5, y: self.scene.size.height - 10)) && self.window.ignoresMouseEvents
            self.input.refresh()
            report["nonactivating"] = !self.window.canBecomeKey
            report["transparent"] = !self.window.isOpaque && self.view.allowsTransparency
            report["pausePassed"] = self.smokePausePassed
            report["resumePassed"] = self.smokeResumePassed
            let waterRendered = self.waterRenderProbe()
            report["waterRendered"] = waterRendered
            report["menuControlsPassed"] = self.smokeControlsPassed
            let passed = self.scene.art.textures.count == 5 && self.scene.peakActive >= 5 && self.scene.peakActive <= 6
                && self.scene.counts.count == 5 && self.scene.frames > 60
                && self.scene.peakParticles <= 240 && self.smokePausePassed && self.smokeResumePassed
                && waterRendered && self.smokeControlsPassed
                && self.scene.waveCount > 0 && self.scene.completedSerpentCycles > 0 && self.scene.tailOrderingPassed
                && self.scene.renderedModels.count == 3
                && self.scene.maximumSerpentJointError < 0.05 && self.scene.maximumSerpentPathError < 0.05
                && self.scene.maximumSerpentScaleDistortion < 0.001
            report["passed"] = passed
            do {
                let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
                print(String(decoding: data, as: UTF8.self))
                if let path = self.options.reportPath { try data.write(to: URL(fileURLWithPath: path), options: .atomic) }
            } catch { self.fail(error.localizedDescription) }
            if !passed { exit(2) }
            NSApp.terminate(nil)
        }
    }
    private func configureInteractionTest(seconds: Double) {
        settings.enabled = []; scene.showcase = false; scene.parade(golden: options.golden)
        var captureIDs: Set<UUID> = [], captureClicks = 0, releaseClicks = 0
        var routingPassed = true, floatingPassed = false, driftPassed = false, persistencePassed = false
        var pausePassed = false, pausePositions: [UUID: CGPoint] = [:]
        var goldenIDs: Set<UUID> = [], goldenArtworkPassed = !options.golden
        var normalPalettePassed = true, paletteChecks: [String: Bool] = [:]
        var legacyRecordsPassed = false
        var ballKindsPassed = false, goldenBallMigrationPassed = false, infoWhilePausedPassed = false, releaseAllUsed = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self else { return }
            for species in Species.allCases {
                guard let pokemon = self.scene.jumps.first(where: { $0.species == species }),
                      let point = pokemon.visibleHitPoint(art: self.scene.art, surface: self.scene.surface, sceneSize: self.scene.size) else { continue }
                captureIDs.insert(pokemon.id)
                if pokemon.variant == .golden { goldenIDs.insert(pokemon.id) }
                if self.options.golden && species.canBeGolden {
                    let renderedGold = self.goldColorProbe(pokemon.renderedTexture)
                    paletteChecks["golden-\(species.rawValue)"] = renderedGold
                    goldenArtworkPassed = species == .magikarp ? renderedGold : goldenArtworkPassed && renderedGold
                    let normal = PokemonJump(species: species, trajectory: pokemon.trajectory,
                                             born: pokemon.born, size: pokemon.scale, phase: pokemon.phase,
                                             art: self.scene.art)
                    _ = normal.update(time: self.scene.time, baseline: self.scene.baseline, art: self.scene.art)
                    let normalPreserved = !self.goldColorProbe(normal.renderedTexture)
                    paletteChecks["normal-\(species.rawValue)"] = normalPreserved
                    normalPalettePassed = normalPalettePassed && normalPreserved
                }
                routingPassed = routingPassed && self.input.route(at: point) && !self.window.ignoresMouseEvents
                if self.view.performClick(at: point) { captureClicks += 1 }
            }
            let empty = CGPoint(x: self.scene.size.width / 2, y: self.scene.size.height - 20)
            routingPassed = routingPassed && !self.input.route(at: empty) && self.window.ignoresMouseEvents
                && !self.view.performClick(at: empty)
            self.input.refresh()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) { [weak self] in
            guard let self else { return }
            floatingPassed = self.scene.captures.floatingCount == 5 && self.scene.captures.landings == 5
            pausePositions = Dictionary(uniqueKeysWithValues: self.scene.captures.encounters.map { ($0.record.id, $0.ball.position) })
            let records = self.settings.capturedBalls
            ballKindsPassed = self.scene.captures.encounters.allSatisfy {
                $0.ball.kind == $0.record.ballKind && ($0.record.variant == .golden
                    ? $0.record.ballKind == .golden : $0.record.ballKind.percent(for: $0.record.species) > 0)
            }
            if let encoded = try? JSONEncoder().encode(records), let decoded = try? JSONDecoder().decode([CapturedPokemon].self, from: encoded) {
                persistencePassed = Set(decoded.map(\.id)) == captureIDs && records == decoded && decoded.count == 5
                    && Set(decoded.filter { $0.variant == .golden }.map(\.id)) == goldenIDs
                // Version 1.3 collections have no variant field. They must still load as normal.
                if var legacy = (try? JSONSerialization.jsonObject(with: encoded)) as? [[String: Any]] {
                    for index in legacy.indices { legacy[index].removeValue(forKey: "ballKind") }
                    if let v14Data = try? JSONSerialization.data(withJSONObject: legacy),
                       let v14Records = try? JSONDecoder().decode([CapturedPokemon].self, from: v14Data) {
                        goldenBallMigrationPassed = v14Records.allSatisfy { $0.ballKind == ($0.variant == .golden ? .golden : .poke) }
                    }
                    for index in legacy.indices { legacy[index].removeValue(forKey: "variant") }
                    if let oldData = try? JSONSerialization.data(withJSONObject: legacy),
                       let oldRecords = try? JSONDecoder().decode([CapturedPokemon].self, from: oldData) {
                        legacyRecordsPassed = oldRecords.count == 5 && oldRecords.allSatisfy { $0.variant == .normal && $0.ballKind == .poke }
                            && Set(oldRecords.map(\.id)) == captureIDs
                    }
                }
            }
            self.togglePause()
            infoWhilePausedPassed = self.input.route(at: self.scene.infoCenter) && self.scene.interactiveHit(at: self.scene.infoCenter)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.8) { [weak self] in
            guard let self else { return }
            pausePassed = self.scene.captures.encounters.allSatisfy { pausePositions[$0.record.id] == $0.ball.position }
            self.togglePause()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
            guard let self else { return }
            driftPassed = self.scene.captures.encounters.contains {
                abs($0.ball.position.x - (pausePositions[$0.record.id]?.x ?? $0.ball.position.x)) > 0.5
            }
            if self.options.releaseAllTest {
                self.togglePause()
                self.performDashboardAction(.releaseAll)
                releaseAllUsed = self.scene.captures.queuedCount == 5 && !self.scene.isPaused && !self.userPaused
            } else { for ball in self.scene.captures.encounters {
                let point = CGPoint(x: ball.ball.position.x, y: ball.ball.position.y + 5)
                routingPassed = routingPassed && self.input.route(at: point) && !self.window.ignoresMouseEvents
                if self.view.performClick(at: point) { releaseClicks += 1 }
            } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            var report = self.scene.report()
            let identityPassed = captureIDs.count == 5 && self.scene.captures.releasedIDs == captureIDs
                && self.scene.releasedCompletions == captureIDs
            report["captureClicks"] = captureClicks; report["releaseClicks"] = releaseClicks
            report["selectiveRoutingPassed"] = routingPassed; report["floatingPassed"] = floatingPassed
            report["driftPassed"] = driftPassed; report["capturePersistencePassed"] = persistencePassed
            report["capturePausePassed"] = pausePassed; report["samePokemonReturned"] = identityPassed
            let variantsPassed = self.scene.releasedGoldenIDs == goldenIDs
                && goldenIDs.count == (self.options.golden ? 2 : 0)
            report["goldenArtworkPassed"] = goldenArtworkPassed
            report["normalPalettePreserved"] = normalPalettePassed
            report["paletteChecks"] = paletteChecks
            report["goldenIdentityPassed"] = variantsPassed
            report["legacyCaptureRecordsPassed"] = legacyRecordsPassed
            report["ballKindsPassed"] = ballKindsPassed
            report["goldenBallMigrationPassed"] = goldenBallMigrationPassed
            report["infoButtonWhilePausedPassed"] = infoWhilePausedPassed
            report["releaseAllPassed"] = !self.options.releaseAllTest || releaseAllUsed
            let statsPassed = self.settings.statistics.totalCaptures == 5 && self.settings.statistics.totalReleases == 5
                && self.settings.statistics.ballsUsed.values.reduce(0, +) == 5
                && self.settings.statistics.goldenCaptures == goldenIDs.count
            report["statisticsPassed"] = statsPassed
            report["ballArtworkPassed"] = Set(PokeballKind.allCases.compactMap { BallArtwork.image($0).tiffRepresentation }).count == 10
            let passed = captureClicks == 5 && (self.options.releaseAllTest ? releaseAllUsed : releaseClicks == 5) && identityPassed && floatingPassed
                && driftPassed && routingPassed && pausePassed && persistencePassed
                && variantsPassed && goldenArtworkPassed && normalPalettePassed && legacyRecordsPassed
                && ballKindsPassed && goldenBallMigrationPassed && infoWhilePausedPassed && statsPassed
                && report["ballArtworkPassed"] as? Bool == true
                && self.settings.capturedBalls.isEmpty && self.scene.captures.encounters.isEmpty
                && !self.window.canBecomeKey && self.scene.tailOrderingPassed
            report["passed"] = passed
            do {
                let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
                print(String(decoding: data, as: UTF8.self))
                if let path = self.options.reportPath { try data.write(to: URL(fileURLWithPath: path), options: .atomic) }
            } catch { self.fail(error.localizedDescription) }
            if !passed { exit(2) }
            NSApp.terminate(nil)
        }
    }
    private func waterRenderProbe() -> Bool {
        guard let texture = view.texture(from: scene.water.body) else { return false }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.draw(texture.cgImage(), in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixel[3] > 60 && Int(pixel[1]) > Int(pixel[0]) + 15 && Int(pixel[2]) > Int(pixel[0]) + 15
    }
    private func goldColorProbe(_ texture: SKTexture?) -> Bool {
        guard let texture else { return false }
        let image = texture.cgImage(), width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        var golden = 0, blue = 0, opaque = 0
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            for offset in stride(from: 0, to: bytes.count, by: 4) where bytes[offset + 3] > 200 {
                opaque += 1
                let r = Double(bytes[offset]), g = Double(bytes[offset + 1]), b = Double(bytes[offset + 2])
                // Gold includes the pale yellow of official shiny Magikarp as well
                // as shaded gold on the lit mesh; reject the regular blue palette.
                if r > 80 && g / r > 0.65 && g / r < 0.96 && b / max(1, g) < 0.8 { golden += 1 }
                if b > r * 1.2 && g > r * 1.15 && g > 50 { blue += 1 }
            }
        }
        return golden > 20 && Double(golden) / Double(max(1, opaque)) > 0.35
            && Double(blue) / Double(max(1, opaque)) < 0.04
    }
    private func configurePreview(path: String) {
        scene.showcase = false; settings.wavesEnabled = false
        if let species = options.previewSpecies {
            scene.preview(species, variant: options.golden ? .golden : .normal)
        } else { scene.parade(golden: options.golden) }
        if options.previewWave { scene.sendWave() }
        userPaused = false; scene.previewFrozen = true; view.isPaused = false
        for _ in 0..<Int(options.previewTime * 60) { scene.step(dt: 1.0 / 60) }
        if let stage = options.interactionStage, let jump = scene.jumps.first,
           let point = jump.visibleHitPoint(art: scene.art, surface: scene.surface, sceneSize: scene.size) {
            scene.handleClick(at: point)
            let duration = stage == "capture" ? 0.65 : 3.6
            for _ in 0..<Int(duration * 60) { scene.step(dt: 1.0 / 60) }
            if stage == "release", let ball = scene.captures.encounters.first(where: \.clickable) {
                scene.captures.release(ball)
                for _ in 0..<36 { scene.step(dt: 1.0 / 60) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { exit(3) }
            let cg: CGImage
            if self.options.previewNative, let rig = self.scene.jumps.first?.modelRig {
                let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
                renderer.scene = rig.scene; renderer.pointOfView = rig.camera
                let frame = renderer.snapshot(atTime: self.options.previewTime, with: rig.viewportSize, antialiasingMode: .multisampling4X)
                guard let image = frame.cgImage(forProposedRect: nil, context: nil, hints: nil) else { exit(3) }
                cg = image
                print("Native bounds", rig.character.boundingBox, "head", rig.bones["Head"]?.simdWorldPosition as Any,
                      "camera", rig.camera.simdWorldPosition)
            } else {
                guard let texture = self.view.texture(from: self.scene) else { exit(3) }
                cg = texture.cgImage()
            }
            let bitmap = NSBitmapImageRep(cgImage: cg)
            guard let data = bitmap.representation(using: .png, properties: [:]) else { exit(3) }
            do { try data.write(to: URL(fileURLWithPath: path), options: .atomic) }
            catch { self.fail(error.localizedDescription) }
            print("Preview saved: \(path)")
            if self.options.previewHold { print("Interactive preview window: \(self.window.windowNumber), visible: \(self.window.isVisible)"); fflush(stdout) }
            if !self.options.previewHold { NSApp.terminate(nil) }
        }
    }
}

private extension NSMenuItem {
    func withTag(_ value: Int) -> NSMenuItem { tag = value; return self }
}
