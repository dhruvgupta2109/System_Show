import Foundation

public enum PokemonVariant: String, Codable, Sendable {
    case normal, golden
    public func name(for species: Species) -> String {
        self == .golden ? "Golden \(species.name)" : species.name
    }
}

public extension Species {
    static var goldenSpecies: [Species] { [.magikarp, .gyarados] }
    var canBeGolden: Bool { Self.goldenSpecies.contains(self) }
}

/// Each species has its own random appointment in every ten-minute simulation window.
/// A busy scene delays an appointment until a slot is available, without queuing missed windows.
public struct GoldenEncounterTimer {
    public static let interval = 600.0
    public private(set) var next: [Species: Double] = [:]
    private var streams: [Species: SeededRandom] = [:]
    private var nextLaunch = 0.0

    public init(seed: UInt64) {
        for (index, species) in Species.goldenSpecies.enumerated() {
            streams[species] = SeededRandom(seed: seed ^ (0x601DE01234567890 &+ UInt64(index) &* 0x9E3779B97F4A7C15))
            next[species] = appointment(species, window: 0)
        }
    }
    private mutating func appointment(_ species: Species, window: Double) -> Double {
        var stream = streams[species]!
        // Leave room at each window boundary for an existing jump to finish.
        let offset = stream.value(30...570)
        streams[species] = stream
        return window + offset
    }
    public mutating func due(at time: Double, enabled: Set<Species>, active: [Species], activity: Activity) -> Species? {
        let window = floor(time / Self.interval) * Self.interval
        for species in Species.goldenSpecies {
            if next[species, default: .infinity] < window {
                next[species] = appointment(species, window: window)
            }
            if !enabled.contains(species), time >= next[species, default: .infinity] {
                next[species] = appointment(species, window: window + Self.interval)
            }
        }
        guard time >= nextLaunch, active.count < activity.limit else { return nil }
        return Species.goldenSpecies.filter {
            enabled.contains($0) && !active.contains($0) && time >= next[$0, default: .infinity]
        }.min { next[$0]! < next[$1]! }
    }
    /// Only consume an appointment after the scene successfully creates the golden Pokémon.
    public mutating func appeared(_ species: Species, at time: Double) {
        guard species.canBeGolden else { return }
        let followingWindow = (floor(time / Self.interval) + 1) * Self.interval
        next[species] = appointment(species, window: followingWindow)
        nextLaunch = time + 2
    }
}

public struct CapturedPokemon: Codable, Equatable {
    public let id: UUID
    public let species: Species
    public let variant: PokemonVariant
    public let ballKind: PokeballKind
    public let size: Double
    public let phase: Double
    public let direction: Double
    public let bodyLength: Double?
    public var fraction: Double
    public var name: String { variant.name(for: species) }

    public init(id: UUID, species: Species, variant: PokemonVariant = .normal, size: Double,
                phase: Double, direction: Double, bodyLength: Double?, fraction: Double, ballKind: PokeballKind = .poke) {
        self.id = id; self.species = species
        self.variant = species.canBeGolden ? variant : .normal
        self.ballKind = self.variant == .golden ? .golden
            : (ballKind.percent(for: species) > 0 ? ballKind : .poke)
        self.size = size; self.phase = phase; self.direction = direction
        self.bodyLength = bodyLength; self.fraction = fraction
    }
    private enum CodingKeys: String, CodingKey {
        case id, species, variant, ballKind, size, phase, direction, bodyLength, fraction
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(UUID.self, forKey: .id),
                  species: try values.decode(Species.self, forKey: .species),
                  variant: try values.decodeIfPresent(PokemonVariant.self, forKey: .variant) ?? .normal,
                  size: try values.decode(Double.self, forKey: .size),
                  phase: try values.decode(Double.self, forKey: .phase),
                  direction: try values.decode(Double.self, forKey: .direction),
                  bodyLength: try values.decodeIfPresent(Double.self, forKey: .bodyLength),
                  fraction: try values.decode(Double.self, forKey: .fraction),
                  ballKind: try values.decodeIfPresent(PokeballKind.self, forKey: .ballKind) ?? .poke)
    }
}
