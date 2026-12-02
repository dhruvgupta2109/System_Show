import Testing
@testable import PokeShowCore

@Suite struct GoldenEncounterTests {
    @Test func eachSpeciesHasExactlyOneAppointmentPerTenMinuteWindow() {
        var timer = GoldenEncounterTimer(seed: 42)
        var windows: [Species: [Int: Int]] = [:]
        for time in stride(from: 0.0, to: 60_000, by: 0.5) {
            if let species = timer.due(at: time, enabled: Set(Species.allCases), active: [], activity: .lively) {
                windows[species, default: [:]][Int(time / 600), default: 0] += 1
                timer.appeared(species, at: time)
            }
        }
        for species in Species.goldenSpecies {
            #expect(windows[species]?.count == 100)
            #expect(windows[species]?.values.allSatisfy { $0 == 1 } == true)
        }
        #expect(windows.count == 2)
    }
    @Test func timersAreIndependentDeterministicAndUnaffectedByNormalJumps() {
        var a = GoldenEncounterTimer(seed: 101), b = GoldenEncounterTimer(seed: 101)
        var normal = JumpScheduler(seed: 101)
        #expect(a.next == b.next)
        #expect(a.next[.magikarp] != a.next[.gyarados])
        let gyaradosDate = b.next[.gyarados]
        a.appeared(.magikarp, at: a.next[.magikarp]!)
        #expect(a.next[.gyarados] == gyaradosDate)
        for time in stride(from: 0.0, to: 1000, by: 0.25) {
            for species in normal.due(at: time, enabled: Set(Species.allCases), active: [], activity: .busy) {
                normal.finished(species, at: time, activity: .busy)
            }
        }
        #expect(b.next == GoldenEncounterTimer(seed: 101).next)
        b.appeared(.magikarp, at: b.next[.magikarp]!)
        #expect(a.next == b.next)
    }
    @Test func disabledSpeciesAndFullScenesDoNotConsumePendingEncounter() {
        var timer = GoldenEncounterTimer(seed: 18)
        let time = timer.next.values.max()! + 1
        let pending = timer.next
        #expect(timer.due(at: time, enabled: Set(Species.allCases),
                          active: [.lapras, .mantine, .finizen], activity: .calm) == nil)
        #expect(timer.next == pending)
        #expect(timer.due(at: time, enabled: [.magikarp], active: [.magikarp], activity: .lively) == nil)
        #expect(timer.next[.gyarados]! >= 630)
        #expect(timer.due(at: time, enabled: [.magikarp], active: [], activity: .lively) == .magikarp)
        #expect(timer.next[.magikarp] == pending[.magikarp])
    }
    @Test func failedSpawnsCanRetryAndMissedWindowsNeverProduceABurst() {
        var timer = GoldenEncounterTimer(seed: 25)
        let time = timer.next.values.max()! + 1
        let species = timer.due(at: time, enabled: Set(Species.allCases), active: [], activity: .busy)!
        #expect(timer.due(at: time + 0.1, enabled: Set(Species.allCases), active: [], activity: .busy) == species)
        timer.appeared(species, at: time)
        #expect(timer.due(at: time + 0.1, enabled: Set(Species.allCases), active: [], activity: .busy) == nil)
        #expect(timer.due(at: 60_000, enabled: Set(Species.allCases), active: [], activity: .busy) == nil)
        #expect(timer.next.values.allSatisfy { $0 > 60_000 && $0 < 60_600 })
    }
}
