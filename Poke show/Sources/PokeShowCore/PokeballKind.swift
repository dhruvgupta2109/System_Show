import Foundation

public enum PokeballKind: String, CaseIterable, Codable, Sendable {
    case poke, great, ultra, net, dive, lure, heavy, premier, luxury, golden
    public var name: String {
        switch self {
        case .poke: return "Poké Ball"
        case .great: return "Great Ball"
        case .ultra: return "Ultra Ball"
        case .net: return "Net Ball"
        case .dive: return "Dive Ball"
        case .lure: return "Lure Ball"
        case .heavy: return "Heavy Ball"
        case .premier: return "Premier Ball"
        case .luxury: return "Luxury Ball"
        case .golden: return "Golden Ball"
        }
    }
    public var detail: String {
        switch self {
        case .poke: return "The classic red and white, general-purpose ball."
        case .great: return "A blue shell with red panels; a general-purpose upgrade."
        case .ultra: return "Black and yellow; reserved here for the larger species."
        case .net: return "A teal net-patterned ball suited to Water types."
        case .dive: return "Blue wave markings, suited to Pokémon encountered in water."
        case .lure: return "A fishing-themed ball for Magikarp and Gyarados."
        case .heavy: return "Metal grey with blue studs, for Gyarados (235 kg), Lapras and Mantine (220 kg each)."
        case .premier: return "A rare, white commemorative ball with a red seam."
        case .luxury: return "A rare black ball with gold trim and a red seam."
        case .golden: return "Custom gold upper shell and white bottom. Guaranteed for every golden capture."
        }
    }
    /// Percentages per normal capture. Every species' eligible pool totals exactly 100.
    public static func pool(for species: Species) -> [(kind: PokeballKind, weight: Int)] {
        switch species {
        case .magikarp: return [(.poke,60),(.great,12),(.net,10),(.dive,8),(.lure,7),(.premier,2),(.luxury,1)]
        case .gyarados: return [(.poke,60),(.great,10),(.ultra,6),(.net,8),(.dive,7),(.lure,3),(.heavy,3),(.premier,2),(.luxury,1)]
        case .lapras, .mantine: return [(.poke,60),(.great,10),(.ultra,7),(.net,9),(.dive,8),(.heavy,3),(.premier,2),(.luxury,1)]
        case .finizen: return [(.poke,60),(.great,15),(.net,12),(.dive,10),(.premier,2),(.luxury,1)]
        }
    }
    public func percent(for species: Species, variant: PokemonVariant = .normal) -> Int {
        if variant == .golden && species.canBeGolden { return self == .golden ? 100 : 0 }
        return Self.pool(for: species).first { $0.kind == self }?.weight ?? 0
    }
    public func odds(for species: Species, variant: PokemonVariant = .normal) -> String {
        let percent = percent(for: species, variant: variant)
        guard percent > 0 else { return "—" }
        if percent == 100 { return "100% · always" }
        let inverse = 100.0 / Double(percent)
        let denominator = inverse == inverse.rounded() ? String(Int(inverse)) : String(format: "%.1f", inverse)
        return "\(percent)% · ≈1 in \(denominator)"
    }
    public static func choose(for species: Species, variant: PokemonVariant, using random: inout SeededRandom) -> PokeballKind {
        if variant == .golden && species.canBeGolden { return .golden }
        var roll = Int.random(in: 1...100, using: &random)
        for choice in pool(for: species) {
            roll -= choice.weight
            if roll <= 0 { return choice.kind }
        }
        return .poke
    }
}

public struct ShowStatistics: Codable, Equatable {
    public var startedAt = Date().timeIntervalSince1970
    public var activeSeconds = 0.0
    public var appearances: [String: Int] = [:]
    public var captures: [String: Int] = [:]
    public var releases: [String: Int] = [:]
    public var ballsUsed: [String: Int] = [:]
    public var manualWaves = 0
    public var automaticWaves = 0
    public var splashes = 0
    public var peakAirborne = 0
    public var peakHeld = 0
    public init() {}
    public static func key(_ species: Species, _ variant: PokemonVariant) -> String { "\(variant.rawValue).\(species.rawValue)" }
    public var totalAppearances: Int { appearances.values.reduce(0, +) }
    public var totalCaptures: Int { captures.values.reduce(0, +) }
    public var totalReleases: Int { releases.values.reduce(0, +) }
    public var goldenCaptures: Int { captures.filter { $0.key.hasPrefix("golden.") }.values.reduce(0, +) }
    public var totalWaves: Int { manualWaves + automaticWaves }
    public mutating func saw(_ species: Species, variant: PokemonVariant) { appearances[Self.key(species, variant), default: 0] += 1 }
    public mutating func caught(_ record: CapturedPokemon) {
        captures[Self.key(record.species, record.variant), default: 0] += 1
        ballsUsed[record.ballKind.rawValue, default: 0] += 1
    }
    public mutating func released(_ record: CapturedPokemon) { releases[Self.key(record.species, record.variant), default: 0] += 1 }
}
