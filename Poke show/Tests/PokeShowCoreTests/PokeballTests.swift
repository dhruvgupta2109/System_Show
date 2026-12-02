import Testing
@testable import PokeShowCore

@Suite struct PokeballTests {
    @Test func poolsSumToOneHundredAndKeepTheApprovedSpeciesRestrictions() {
        for species in Species.allCases {
            let pool = PokeballKind.pool(for: species)
            #expect(pool.map(\.weight).reduce(0, +) == 100)
            #expect(Set(pool.map(\.kind)).count == pool.count)
            #expect(pool.allSatisfy { $0.weight > 0 && $0.kind != .golden })
            #expect((PokeballKind.heavy.percent(for: species) > 0) == [.gyarados, .lapras, .mantine].contains(species))
            #expect((PokeballKind.ultra.percent(for: species) > 0) == [.gyarados, .lapras, .mantine].contains(species))
            #expect((PokeballKind.lure.percent(for: species) > 0) == [.magikarp, .gyarados].contains(species))
        }
    }
    @Test func goldenCapturesAlwaysGetGoldWithoutRollingTheNormalPool() {
        for species in Species.goldenSpecies {
            var random = SeededRandom(seed: 99), untouched = SeededRandom(seed: 99)
            for _ in 0..<1000 { #expect(PokeballKind.choose(for: species, variant: .golden, using: &random) == .golden) }
            #expect(random.next() == untouched.next())
        }
    }
    @Test func seededSelectionsMatchTheirPublishedProbabilities() {
        for species in Species.allCases {
            var random = SeededRandom(seed: 730)
            var counts: [PokeballKind: Int] = [:]
            for _ in 0..<20_000 { counts[PokeballKind.choose(for: species, variant: .normal, using: &random), default: 0] += 1 }
            for kind in PokeballKind.allCases {
                let expected = Double(kind.percent(for: species)) / 100
                let actual = Double(counts[kind, default: 0]) / 20_000
                #expect(abs(expected - actual) < 0.015)
                if expected == 0 { #expect(counts[kind, default: 0] == 0) }
            }
        }
    }
    @Test func oddsAndStatisticsSeparateGoldenFromNormal() {
        #expect(PokeballKind.luxury.odds(for: .finizen) == "1% · ≈1 in 100")
        #expect(PokeballKind.heavy.odds(for: .magikarp) == "—")
        #expect(PokeballKind.golden.odds(for: .gyarados, variant: .golden) == "100% · always")
        var stats = ShowStatistics()
        stats.saw(.magikarp, variant: .normal); stats.saw(.magikarp, variant: .golden)
        #expect(stats.totalAppearances == 2)
        #expect(stats.appearances[ShowStatistics.key(.magikarp, .golden)] == 1)
    }
}
