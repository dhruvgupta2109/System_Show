import Cocoa
import PokeShowCore

@MainActor final class Settings {
    static let shared = Settings()
    private let store = UserDefaults.standard
    private let testing: Bool
    var temporarySession: Bool { testing }
    var statistics: ShowStatistics
    func saveStatistics() {
        if !testing, let data = try? JSONEncoder().encode(statistics) { store.set(data, forKey: "statistics") }
    }
    var capturedBalls: [CapturedPokemon] {
        didSet { if !testing, let data = try? JSONEncoder().encode(capturedBalls) { store.set(data, forKey: "capturedBalls") } }
    }
    var activity: Activity { didSet { if !testing { store.set(activity.rawValue, forKey: "activity") } } }
    var offset: Double { didSet { if !testing { store.set(offset, forKey: "waterOffset") } } }
    var economy: Bool { didSet { if !testing { store.set(economy, forKey: "economy") } } }
    var enabled: Set<Species> { didSet { if !testing { store.set(enabled.map(\.rawValue), forKey: "enabledPokemon") } } }
    var wavesEnabled: Bool { didSet { if !testing { store.set(wavesEnabled, forKey: "wavesEnabled") } } }
    var waveCadence: WaveCadence { didSet { if !testing { store.set(waveCadence.rawValue, forKey: "waveCadence") } } }
    var waveSize: WaveSize { didSet { if !testing { store.set(waveSize.rawValue, forKey: "waveSize") } } }
    init(testing: Bool = false) {
        self.testing = testing
        statistics = testing ? ShowStatistics() : (store.data(forKey: "statistics").flatMap {
            try? JSONDecoder().decode(ShowStatistics.self, from: $0)
        } ?? ShowStatistics())
        capturedBalls = testing ? [] : (store.data(forKey: "capturedBalls").flatMap { try? JSONDecoder().decode([CapturedPokemon].self, from: $0) } ?? [])
        if testing {
            activity = .lively; offset = 20; economy = false; enabled = Set(Species.allCases)
            wavesEnabled = true; waveCadence = .natural; waveSize = .rolling
            return
        }
        activity = Activity(rawValue: store.string(forKey: "activity") ?? "lively") ?? .lively
        offset = store.object(forKey: "waterOffset") == nil ? 20 : store.double(forKey: "waterOffset")
        economy = store.bool(forKey: "economy")
        wavesEnabled = store.object(forKey: "wavesEnabled") == nil ? true : store.bool(forKey: "wavesEnabled")
        waveCadence = WaveCadence(rawValue: store.string(forKey: "waveCadence") ?? "natural") ?? .natural
        waveSize = WaveSize(rawValue: store.string(forKey: "waveSize") ?? "rolling") ?? .rolling
        if let saved = store.stringArray(forKey: "enabledPokemon") {
            enabled = Set(saved.compactMap(Species.init(rawValue:)))
        } else { enabled = Set(Species.allCases) }
    }
}
