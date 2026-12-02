import Testing
import CoreGraphics
@testable import PokeShowCore

@Suite struct OceanTests {
    @Test func testBallisticApexAndReturn() {
        let jump = JumpTrajectory(startX: 100, startY: 45, distance: -120, rise: 300)
        #expect(abs(jump.position(at: 0).y - 45) < 0.0001)
        #expect(abs(jump.position(at: jump.apexTime).y - 345) < 0.0001)
        #expect(abs(jump.velocity(at: jump.apexTime).dy) < 0.0001)
        #expect(abs(jump.position(at: jump.duration).y - 45) < 0.0001)
        #expect(abs(jump.position(at: jump.duration).x + 20) < 0.0001)
    }
    @Test func testEntryAgainstMovingSurface() {
        let jump = JumpTrajectory(startX: 150, startY: 0, distance: 200, rise: 100)
        var crossings = 0
        var previous = 0.0
        for step in 1...300 {
            let t = Double(step) / 100
            if jump.crossedSurface(previousTime: previous, time: t, surface: { x, t in
                OceanSurface.height(x: x, time: t, baseline: 20)
            }) { crossings += 1 }
            previous = t
        }
        #expect(crossings == 1)
    }
    @Test func testSurfaceIsContinuousAndImpactDecays() {
        let impact = Impact(x: 100, born: 0, power: 2)
        #expect(abs(impact.displacement(x: 100, time: 3)) < abs(impact.displacement(x: 100, time: 0)))
        #expect(impact.displacement(x: 100, time: 4) == 0)
        for x in stride(from: 0.0, through: 1440, by: 5) {
            let a = OceanSurface.height(x: x, time: 0, baseline: 90)
            let b = OceanSurface.height(x: x, time: 1.0 / 60, baseline: 90)
            #expect(abs(a - 90) < 6.01)
            #expect(abs(a - b) < 0.15)
        }
    }
    @Test func testPauseAndWakeClockNeverCatchesUp() {
        var clock = SimulationClock()
        #expect(clock.tick(timestamp: 10) == 0)
        #expect(abs(clock.tick(timestamp: 10.016) - 0.016) < 0.0001)
        #expect(clock.tick(timestamp: 100, paused: true) == 0)
        clock.resetFrame()
        #expect(clock.tick(timestamp: 200) == 0)
        #expect(abs(clock.tick(timestamp: 200.016) - 0.016) < 0.0001)
        #expect(abs(clock.elapsed - 0.032) < 0.0001)
        #expect(clock.tick(timestamp: 1000) <= 0.05)
    }
    @Test func testCoordinatesOnMonitorAboveAndLeftOfPrimary() {
        let secondary = CGRect(x: -1440, y: 900, width: 1440, height: 900)
        let ax = CGRect(x: -1300, y: -880, width: 800, height: 70)
        let global = ScreenGeometry.cocoaRect(fromAX: ax, primaryTop: 900)
        let local = ScreenGeometry.localRect(global, screen: secondary)
        #expect(local.minX == 140)
        #expect(local.minY == 810)
    }
    @Test func testDockFallbackAndOffset() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        #expect(ScreenGeometry.waterBaseline(screen: screen, visible: screen, offset: 20) == 90)
        let visible = CGRect(x: 0, y: 72, width: 1440, height: 800)
        #expect(ScreenGeometry.waterBaseline(screen: screen, visible: visible, offset: 20) == 92)
        #expect(ScreenGeometry.waterBaseline(screen: screen, visible: screen, offset: 20, previous: 92) == 92)
    }
    @Test func testSchedulerDeterminismLimitAndDisabledSpecies() {
        var a = JumpScheduler(seed: 42), b = JumpScheduler(seed: 42)
        let enabled: Set<Species> = [.magikarp, .gyarados]
        for t in stride(from: 0.0, through: 600, by: 0.25) {
            let left = a.due(at: t, enabled: enabled, active: [.lapras, .mantine], activity: .calm)
            let right = b.due(at: t, enabled: enabled, active: [.lapras, .mantine], activity: .calm)
            #expect(left == right)
            #expect(left.count <= 1)
            #expect(Set(left).isSubset(of: enabled))
            for species in left { a.finished(species, at: t, activity: .calm); b.finished(species, at: t, activity: .calm) }
        }
    }
    @Test func testSchedulerNeverDuplicatesGyaradosAndNoBacklogAfterPause() {
        var scheduler = JumpScheduler(seed: 17)
        for t in stride(from: 0.0, through: 100, by: 0.1) {
            let due = scheduler.due(at: t, enabled: Set(Species.allCases), active: [.gyarados], activity: .busy)
            #expect(!due.contains(.gyarados))
            for species in due { scheduler.finished(species, at: t, activity: .busy) }
        }
        scheduler.postponeAll(until: 200)
        #expect(scheduler.due(at: 200, enabled: Set(Species.allCases), active: [], activity: .busy).isEmpty)
    }
    @Test func testGyaradosHeightAlwaysExceedsMagikarp() {
        #expect(Species.gyarados.height.lowerBound > Species.magikarp.height.upperBound)
    }
}
