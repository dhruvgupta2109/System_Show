import Cocoa
import SwiftUI
import PokeShowCore

enum DashboardAction {
    case pause, releaseAll, release(UUID), wave, showAll, preview(Species)
    case activity(Activity), offset(Double), waves(Bool), cadence(WaveCadence), waveSize(WaveSize)
    case economy(Bool), species(Species, Bool), tracking, quit
}

@MainActor enum GuideArtwork {
    private static var cache: [String: NSImage] = [:]
    static func pokemon(_ species: Species, variant: PokemonVariant = .normal) -> NSImage {
        let key = variant == .golden ? (species == .gyarados ? "gyarados-golden-guide" : "magikarp-golden") : species.rawValue
        if let image = cache[key] { return image }
        let image = Resources.bundle.url(forResource: key, withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(systemSymbolName: "fish", accessibilityDescription: species.name)!
        cache[key] = image; return image
    }
}

@MainActor final class DashboardModel: ObservableObject {
    enum Tab: String, CaseIterable { case stats = "Stats", collection = "Collection", info = "Info", options = "Options" }
    unowned let app: AppDelegate
    @Published var tab: Tab = .stats
    @Published var session = false
    @Published private var revision = 0
    private var timer: Timer?
    private var lastTime = ProcessInfo.processInfo.systemUptime
    private var lastFrames = 0
    private(set) var fps = 0.0
    init(app: AppDelegate) { self.app = app }
    var stats: ShowStatistics { session ? app.scene.sessionStatistics : app.settings.statistics }
    func start() {
        refresh(); timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }
    func stop() { timer?.invalidate(); timer = nil }
    func refresh() {
        let now = ProcessInfo.processInfo.systemUptime
        fps = Double(app.scene.frames - lastFrames) / max(0.01, now - lastTime)
        lastTime = now; lastFrames = app.scene.frames; revision += 1
    }
    func perform(_ action: DashboardAction) { app.performDashboardAction(action); refresh() }
}

@MainActor final class OceanDashboardController: NSWindowController, NSWindowDelegate {
    let model: DashboardModel
    private var previousApp: NSRunningApplication?
    init(app: AppDelegate) {
        model = DashboardModel(app: app)
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 920, height: 680),
                            styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        panel.title = "Poke Show — Stats & Field Guide"
        panel.minSize = CGSize(width: 850, height: 540)
        panel.level = .floating; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: OceanDashboardView(model: model).preferredColorScheme(.dark))
        super.init(window: panel); panel.delegate = self
        panel.center()
    }
    required init?(coder: NSCoder) { fatalError("Use init(app:)") }
    func open() {
        if window?.isVisible != true {
            previousApp = NSWorkspace.shared.frontmostApplication
            if previousApp?.processIdentifier == ProcessInfo.processInfo.processIdentifier { previousApp = nil }
        }
        model.start(); showWindow(nil); window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func windowWillClose(_ notification: Notification) {
        model.stop(); previousApp?.activate(options: .activateIgnoringOtherApps); previousApp = nil
    }
}

@MainActor struct OceanDashboardView: View {
    @ObservedObject var model: DashboardModel
    private var app: AppDelegate { model.app }
    private var scene: OceanScene { app.scene }
    private var held: [CaptureEncounter] { scene.captures.encounters.filter(\.holding) }
    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("Section", selection: $model.tab) {
                ForEach(DashboardModel.Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 24).padding(.bottom, 16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch model.tab {
                    case .stats: statistics
                    case .collection: collection
                    case .info: fieldGuide
                    case .options: options
                    }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }.id(model.tab)
            Divider()
            HStack {
                Image(systemName: "water.waves").foregroundStyle(.cyan)
                Text(app.dashboardPaused ? "Ocean paused" : "Ocean running").font(.caption)
                Spacer()
                Text("\(held.count) / 64 occupied balls  ·  \(scene.captures.queuedCount) releases queued").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 24).padding(.vertical, 12)
        }.background(Color(red: 0.045, green: 0.075, blue: 0.10)).tint(.cyan)
    }
    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "water.waves").font(.system(size: 30)).foregroundStyle(.cyan)
            VStack(alignment: .leading, spacing: 3) {
                Text("Poke Show").font(.system(size: 25, weight: .semibold))
                if model.tab != .info {
                    Text(app.settings.temporarySession ? "Preview session · collection and stats are temporary" : "Your ocean, collection and field guide")
                        .foregroundStyle(.secondary).font(.callout)
                }
            }
            Spacer()
            Button(app.dashboardPaused ? "Resume Ocean" : "Pause Ocean") { model.perform(.pause) }
            Button("Release All (\(held.count))") { model.perform(.releaseAll) }
                .buttonStyle(.borderedProminent).disabled(held.isEmpty)
                .help("Release every occupied ball, including captures still landing. Animations are staggered.")
        }.padding(24)
    }
    private func title(_ text: String, subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(text).font(.title3.weight(.semibold))
            if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func metric(_ name: String, _ value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol).foregroundStyle(.cyan)
            Text(value).font(.system(size: 25, weight: .medium, design: .rounded)).monospacedDigit()
            Text(name).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }
    private func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return total >= 3600 ? "\(total / 3600)h \(total / 60 % 60)m" : "\(total / 60)m \(total % 60)s"
    }
    private var statistics: some View {
        Group {
            HStack {
                title("Ocean statistics", subtitle: "Live counts update every second. Totals include menu previews.")
                Spacer()
                Picker("Period", selection: $model.session) { Text("All Time").tag(false); Text("This Session").tag(true) }
                    .pickerStyle(.segmented).frame(width: 230)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                metric("Pokémon seen", "\(model.stats.totalAppearances)", symbol: "eye")
                metric("Captured", "\(model.stats.totalCaptures)", symbol: "circle.inset.filled")
                metric("Golden captures", "\(model.stats.goldenCaptures)", symbol: "sparkles")
                metric("Released", "\(model.stats.totalReleases)", symbol: "arrow.up.forward")
                metric("Floating now", "\(scene.captures.floatingCount)", symbol: "water.waves")
                metric("Airborne now", "\(scene.jumps.filter(\.active).count)", symbol: "fish")
                metric("Waves sent", "\(model.stats.totalWaves)", symbol: "wind")
                metric("Active ocean time", duration(model.stats.activeSeconds), symbol: "clock")
            }
            title("By Pokémon", subtitle: "Seen / captured / released are tracked separately for normal and golden variants.")
            HStack { Text("Pokémon").frame(maxWidth: .infinity, alignment: .leading); statCell("Seen"); statCell("Caught"); statCell("Released"); statCell("Held now") }.foregroundStyle(.secondary)
            ForEach(Species.allCases, id: \.self) { species in
                speciesStatRow(species, variant: .normal)
                if species.canBeGolden { speciesStatRow(species, variant: .golden) }
            }
            title("Ball collection")
            ForEach(PokeballKind.allCases, id: \.self) { kind in
                HStack {
                    Image(nsImage: BallArtwork.image(kind)).resizable().frame(width: 30, height: 30)
                    Text(kind.name); Spacer()
                    Text("\(model.stats.ballsUsed[kind.rawValue, default: 0]) used  ·  \(held.filter { $0.record.ballKind == kind }.count) held now")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
            }
            title("Ocean activity")
            detail("Automatic / manual waves", "\(model.stats.automaticWaves) / \(model.stats.manualWaves)")
            detail("Splashes · peak airborne · peak collection", "\(model.stats.splashes) · \(model.stats.peakAirborne) · \(model.stats.peakHeld)")
            detail("Capture animations / balls falling / releases playing", "\(stageCount(.throwing) + stageCount(.absorbing)) / \(stageCount(.falling)) / \(stageCount(.releasing))")
            detail("Next wave", app.settings.wavesEnabled ? duration(scene.nextWaveIn ?? 0) : "Automatic waves off")
            ForEach(Species.goldenSpecies, id: \.self) { species in
                detail("Next Golden \(species.name)", app.settings.enabled.contains(species) ? duration(scene.nextGoldens[species] ?? 0) : "Species disabled")
            }
            DisclosureGroup("Performance") {
                detail("Rendering", app.dashboardPaused ? "Paused" : String(format: "%.0f fps · target %d fps", model.fps, app.view.preferredFramesPerSecond))
                detail("Particles · peak particles · frames", "\(scene.effects.particleCount) · \(scene.peakParticles) · \(scene.frames)")
            }
            Text("All-time totals started \(Date(timeIntervalSince1970: app.settings.statistics.startedAt).formatted(date: .abbreviated, time: .shortened)). Older saved Pokémon are included in Held now. Pausing and sleep stop active-time counters.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func stageCount(_ stage: CaptureEncounter.Stage) -> Int { scene.captures.encounters.filter { $0.stage == stage }.count }
    private func statCell(_ text: String) -> some View { Text(text).monospacedDigit().frame(width: 85, alignment: .trailing) }
    private func speciesStatRow(_ species: Species, variant: PokemonVariant) -> some View {
        let key = ShowStatistics.key(species, variant)
        return HStack(spacing: 10) {
            Image(nsImage: GuideArtwork.pokemon(species, variant: variant)).resizable().scaledToFit().frame(width: 38, height: 38)
            Text(variant.name(for: species)).foregroundStyle(variant == .golden ? Color.yellow : Color.primary).frame(maxWidth: .infinity, alignment: .leading)
            statCell("\(model.stats.appearances[key, default: 0])")
            statCell("\(model.stats.captures[key, default: 0])")
            statCell("\(model.stats.releases[key, default: 0])")
            statCell("\(held.filter { $0.record.species == species && $0.record.variant == variant }.count)")
        }.padding(.vertical, 2)
    }
    private func detail(_ name: String, _ value: String) -> some View {
        HStack { Text(name).foregroundStyle(.secondary); Spacer(); Text(value).monospacedDigit() }.font(.callout)
    }
    private var collection: some View {
        Group {
            title("On your ocean", subtitle: "Occupied balls are saved automatically. Release All queues every capture and lets each Pokémon emerge and dive back in.")
            if held.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "fish").font(.system(size: 40)).foregroundStyle(.cyan)
                    Text("Your next catch is out there.").font(.headline)
                    Text("Click a Pokémon while it is above the water.").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(.vertical, 70)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(held, id: \.record.id) { actor in
                        HStack(spacing: 12) {
                            Image(nsImage: GuideArtwork.pokemon(actor.record.species, variant: actor.record.variant))
                                .resizable().scaledToFit().frame(width: 64, height: 64)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(actor.record.name).font(.headline)
                                HStack {
                                    Image(nsImage: BallArtwork.image(actor.record.ballKind)).resizable().frame(width: 24, height: 24)
                                    Text(actor.record.ballKind.name).font(.caption)
                                }
                                Text(stageName(actor)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Release") { model.perform(.release(actor.record.id)) }.disabled(actor.stage == .releasing)
                        }.padding(14).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }
    private func stageName(_ actor: CaptureEncounter) -> String {
        switch actor.stage {
        case .throwing, .absorbing: return "Being captured"
        case .falling: return "Landing on the water"
        case .floating: return "Floating"
        case .releasing: return "Returning to the ocean"
        }
    }
    private var guideEntries: [(species: Species, variant: PokemonVariant)] {
        Species.allCases.flatMap { species in
            species.canBeGolden ? [(species, .normal), (species, .golden)] : [(species, .normal)]
        }
    }
    private var guideLine: Color { .white.opacity(0.16) }
    private func guideCell<Content: View>(width: CGFloat? = nil, height: CGFloat = 64,
                                         last: Bool = false, alignment: Alignment = .center,
                                         @ViewBuilder content: () -> Content) -> some View {
        content().padding(.horizontal, 12)
            .frame(width: width, height: height, alignment: alignment)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
            .overlay(alignment: .trailing) {
                if !last { Rectangle().fill(guideLine).frame(width: 1) }
            }
    }
    private func guideRow<Content: View>(header: Bool = false, alternate: Bool = false,
                                         @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 0, content: content)
            .background(.white.opacity(header ? 0.065 : (alternate ? 0.025 : 0)))
            .overlay(alignment: .bottom) { Rectangle().fill(guideLine).frame(height: 1) }
    }
    private var fieldGuide: some View {
        Group {
            title("Pokémon")
            VStack(spacing: 0) {
                guideRow(header: true) {
                    guideCell(width: 250, height: 42, alignment: .leading) { Text("Pokémon") }
                    guideCell(width: 120, height: 42) { Text("Type") }
                    guideCell(height: 42) { Text("Interval") }
                        .help("Normal waits at Lively activity, after landing. Golden intervals count active ocean time.")
                    guideCell(width: 120, height: 42, last: true) { Text("Jump height") }
                }.font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(guideEntries.indices, id: \.self) { index in
                    let entry = guideEntries[index]
                    guideRow(alternate: index % 2 == 1) {
                        guideCell(width: 250, alignment: .leading) {
                            HStack(spacing: 12) {
                                Image(nsImage: GuideArtwork.pokemon(entry.species, variant: entry.variant))
                                    .resizable().scaledToFit().frame(width: 44, height: 44)
                                Text(entry.variant.name(for: entry.species)).font(.callout.weight(.medium))
                                    .foregroundStyle(entry.variant == .golden ? Color.yellow : Color.primary)
                            }
                        }
                        guideCell(width: 120) { Text(types(entry.species)).font(.callout) }
                        guideCell {
                            Text(entry.variant == .golden ? "1 per 10 min" : "\(Int(entry.species.wait.lowerBound))–\(Int(entry.species.wait.upperBound)) s")
                                .font(.callout).monospacedDigit()
                        }
                        guideCell(width: 120, last: true) {
                            Text("\(Int(entry.species.height.lowerBound))–\(Int(entry.species.height.upperBound)) pt")
                                .font(.callout).monospacedDigit()
                        }
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(guideLine, lineWidth: 1))
            title("Poké Balls")
            VStack(spacing: 0) {
                guideRow(header: true) {
                    guideCell(width: 180, height: 42, alignment: .leading) { Text("Ball") }
                    ForEach(Species.allCases, id: \.self) { species in
                        guideCell(height: 42, last: species == Species.allCases.last) { Text(species.name) }
                    }
                }.font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(PokeballKind.allCases.indices, id: \.self) { index in
                    let kind = PokeballKind.allCases[index]
                    guideRow(alternate: index % 2 == 1) {
                        guideCell(width: 180, alignment: .leading) {
                            HStack(spacing: 10) {
                                Image(nsImage: BallArtwork.image(kind)).resizable().frame(width: 34, height: 34)
                                Text(kind.name).font(.callout.weight(.medium))
                            }.help(kind.detail)
                        }
                        ForEach(Species.allCases, id: \.self) { species in
                            guideCell(last: species == Species.allCases.last) { ballChance(kind, species: species) }
                        }
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(guideLine, lineWidth: 1))
        }
    }
    @ViewBuilder private func ballChance(_ kind: PokeballKind, species: Species) -> some View {
        let variant: PokemonVariant = kind == .golden ? .golden : .normal
        let chance = kind.percent(for: species, variant: variant)
        if chance == 0 {
            Text("—").foregroundStyle(.tertiary)
        } else {
            VStack(spacing: 4) {
                Text("\(chance)%").font(.callout.weight(.medium))
                Text(kind == .golden ? "golden only" : String(kind.odds(for: species).split(separator: "·").last ?? "").trimmingCharacters(in: .whitespaces))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.monospacedDigit()
        }
    }
    private func types(_ species: Species) -> String {
        switch species { case .magikarp, .finizen: return "Water"; case .gyarados, .mantine: return "Water / Flying"; case .lapras: return "Water / Ice" }
    }
    private var options: some View {
        Group {
            title("Ocean controls", subtitle: "Settings are shared with the wave menu and saved automatically.")
            HStack {
                Button("Send Wave Left → Right") { model.perform(.wave) }
                Button("Show All Five") { model.perform(.showAll) }
            }
            GroupBox("Activity & water") {
                VStack(spacing: 16) {
                    Picker("Activity", selection: Binding(get: { app.settings.activity }, set: { model.perform(.activity($0)) })) {
                        ForEach(Activity.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Water above Dock", selection: Binding(get: { app.settings.offset }, set: { model.perform(.offset($0)) })) {
                        ForEach([0,10,20,30,40], id: \.self) { Text("\($0) pt").tag(Double($0)) }
                    }
                    Toggle("Economy Mode · target 30 fps", isOn: Binding(get: { app.settings.economy }, set: { model.perform(.economy($0)) }))
                }.padding(12)
            }
            GroupBox("Travelling waves") {
                VStack(spacing: 16) {
                    Toggle("Automatic waves", isOn: Binding(get: { app.settings.wavesEnabled }, set: { model.perform(.waves($0)) }))
                    Picker("Wave timer", selection: Binding(get: { app.settings.waveCadence }, set: { model.perform(.cadence($0)) })) {
                        ForEach(WaveCadence.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Wave size", selection: Binding(get: { app.settings.waveSize }, set: { model.perform(.waveSize($0)) })) {
                        ForEach(WaveSize.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }.padding(12)
            }
            GroupBox("Pokémon appearances") {
                VStack(spacing: 12) {
                    ForEach(Species.allCases, id: \.self) { species in
                        Toggle(species.name, isOn: Binding(get: { app.settings.enabled.contains(species) }, set: { model.perform(.species(species, $0)) }))
                    }
                    Text("Disabling Magikarp or Gyarados also disables that species’ golden encounters. Occupied balls can still be released.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(12)
            }
            Button("Enable Precise Dock Tracking…") { model.perform(.tracking) }
            Button("Quit Poke Show") { model.perform(.quit) }
        }
    }
}
