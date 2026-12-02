import Testing
import CoreGraphics
@testable import PokeShowCore

@Suite struct AnimationTests {
    @Test func serpentHeadAndTailUseOnePathInBothDirections() {
        for direction in [-1.0, 1.0] {
            let trajectory = JumpTrajectory(startX: 700, startY: -75, distance: direction * 420, rise: 490)
            let spine = BreachSpine(trajectory: trajectory)
            var headWasAbove = false, headEntered: Double?, tailExited: Double?
            for time in stride(from: 0.0, through: spine.lifetime, by: 0.01) {
                let distance = spine.headDistance(at: time)
                let head = spine.position(at: distance), tail = spine.position(at: distance - spine.bodyLength)
                if head.y > 90 { headWasAbove = true }
                if headWasAbove && head.y < 90 && headEntered == nil { headEntered = time }
                if tail.y > 90 && tailExited == nil {
                    tailExited = time
                    #expect(headEntered != nil)
                    #expect(head.y < 60)
                }
            }
            #expect(headEntered != nil && tailExited != nil)
            #expect(tailExited! > headEntered!)
            let end = spine.position(at: spine.headDistance(at: spine.lifetime) - spine.bodyLength)
            #expect(end.y < trajectory.startY)
        }
    }
    @Test func spineMaintainsSpacingAndMatchesHeadTrajectory() {
        let jump = JumpTrajectory(startX: 100, startY: -80, distance: 420, rise: 500)
        let spine = BreachSpine(trajectory: jump)
        for t in stride(from: 0.0, through: jump.duration, by: 0.01) {
            let distance = spine.headDistance(at: t), point = spine.position(at: distance)
            let expected = jump.position(at: t)
            #expect(hypot(point.x - expected.x, point.y - expected.y) < 0.0000001)
            let behind = spine.position(at: distance - 20)
            #expect(hypot(point.x - behind.x, point.y - behind.y) <= 20.01)
            #expect(hypot(point.x - behind.x, point.y - behind.y) > 19.5)
            let tangent = spine.tangent(at: distance)
            #expect(abs(hypot(tangent.dx, tangent.dy) - 1) < 0.0001)
        }
        #expect(spine.bodyLength > spine.length)
    }
    @Test func serpentArcIsSymmetricWithAHorizontalApex() {
        for direction in [-1.0, 1.0] {
            let jump = JumpTrajectory(startX: 600, startY: -40, distance: direction * 450, rise: 330)
            let spine = BreachSpine(trajectory: jump)
            let peakDistance = spine.headDistance(at: jump.apexTime)
            let peak = spine.position(at: peakDistance), tangent = spine.tangent(at: peakDistance)
            #expect(abs(peak.x - (jump.startX + jump.distance / 2)) < 0.0000001)
            #expect(abs(peak.y - (jump.startY + jump.rise)) < 0.0000001)
            #expect(abs(tangent.dy) < 0.0000001)
            #expect(abs(tangent.dx - direction) < 0.0000001)
            for fraction in stride(from: 0.05, through: 0.45, by: 0.05) {
                let a = spine.position(at: spine.headDistance(at: jump.duration * fraction))
                let b = spine.position(at: spine.headDistance(at: jump.duration * (1 - fraction)))
                #expect(abs(a.y - b.y) < 0.0000001)
                #expect(abs((a.x + b.x) / 2 - peak.x) < 0.0000001)
                let u = (a.x - jump.startX) / jump.distance
                #expect(abs(a.y - (jump.startY + 4 * jump.rise * u * (1 - u))) < 0.0000001)
            }
        }
    }
    @Test func connectedJointsKeepTheirLengthThroughTheApexTurn() {
        for direction in [-1.0, 1.0] {
            let jump = JumpTrajectory(startX: 600, startY: -40, distance: direction * 390, rise: 400)
            let spine = BreachSpine(trajectory: jump)
            for age in stride(from: jump.apexTime - 0.6, through: jump.apexTime + 0.6, by: 0.04) {
                let distance = spine.headDistance(at: age), nose = spine.position(at: distance)
                let tangent = spine.tangent(at: distance)
                var point = CGPoint(x: nose.x - tangent.dx * 45, y: nose.y - tangent.dy * 45)
                var sample = distance - 45
                for length in [24.0, 42, 36, 45, 48, 50, 0, 42, 38, 35, 32] {
                    let next = spine.followingJoint(behind: sample, point: point, separation: length)
                    #expect(abs(hypot(next.position.x - point.x, next.position.y - point.y) - length) < 0.00001)
                    #expect(next.distance <= sample)
                    sample = next.distance; point = next.position
                }
            }
        }
    }
    @Test func speciesHaveIndependentRandomStreamsAndStaggeredStartup() {
        var a = JumpScheduler(seed: 42), b = JumpScheduler(seed: 42)
        #expect(a.next[.gyarados]! > a.next[.magikarp]! + 4)
        for time in 0..<50 { a.finished(.lapras, at: Double(time), activity: .lively) }
        a.finished(.magikarp, at: 100, activity: .lively)
        b.finished(.magikarp, at: 100, activity: .lively)
        #expect(a.next[.magikarp] == b.next[.magikarp])
        a.finished(.finizen, at: 100, activity: .lively)
        b.finished(.finizen, at: 100, activity: .lively)
        #expect(a.next[.finizen] == b.next[.finizen])
    }
    @Test func livelyScheduleOverlapsWithoutBatchLaunching() {
        var scheduler = JumpScheduler(seed: 91)
        var finishing: [Species: Double] = [:], appearances: [Species: Int] = [:]
        var previousLaunch = -100.0, peak = 0
        for time in stride(from: 0.0, through: 240, by: 0.05) {
            for species in Species.allCases where (finishing[species] ?? .infinity) <= time {
                finishing.removeValue(forKey: species)
                scheduler.finished(species, at: time, activity: .lively)
            }
            let due = scheduler.due(at: time, enabled: Set(Species.allCases), active: Array(finishing.keys), activity: .lively)
            #expect(due.count <= 1)
            if let species = due.first {
                #expect(time - previousLaunch >= 0.349)
                previousLaunch = time
                finishing[species] = time + (species == .gyarados ? 5.5 : 2.3)
                appearances[species, default: 0] += 1
            }
            peak = max(peak, finishing.count)
        }
        #expect(peak >= 2)
        #expect(appearances.count == 5)
        #expect(appearances[.magikarp]! > appearances[.gyarados]!)
    }
    @Test func waveTravelsLeftToRightAndChangesTheActualSurface() {
        let wave = TravelingWave(born: 0, amplitude: 28)
        #expect(wave.center(at: 3) > wave.center(at: 2))
        let center = wave.center(at: 4)
        #expect(wave.displacement(x: center, time: 4) > 26)
        #expect(wave.displacement(x: center - 50, time: 4) > wave.displacement(x: center + 50, time: 4))
        let base = OceanSurface.height(x: center, time: 4, baseline: 90)
        let raised = OceanSurface.height(x: center, time: 4, baseline: 90, waves: [wave])
        #expect(abs(raised - base - wave.displacement(x: center, time: 4)) < 0.0001)
        #expect(wave.finished(at: 20, displayWidth: 1470))
        #expect(!wave.finished(at: 4, displayWidth: 1470))
    }
    @Test func waveTimerCanStopRestartAndChangeItsOwnInterval() {
        var timer = WaveTimer(seed: 100)
        #expect(timer.nextTime! >= 4 && timer.nextTime! <= 8)
        let stopped = timer.due(at: 3, enabled: false, cadence: .natural)
        #expect(!stopped)
        #expect(timer.nextTime == nil)
        let restarted = timer.due(at: 100, enabled: true, cadence: .natural)
        #expect(!restarted)
        #expect(timer.nextTime! >= 103 && timer.nextTime! <= 106)
        let sent = timer.due(at: 107, enabled: true, cadence: .natural)
        #expect(sent)
        #expect(timer.nextTime! >= 122 && timer.nextTime! <= 132)
        let changed = timer.due(at: 108, enabled: true, cadence: .frequent)
        #expect(!changed)
        #expect(timer.nextTime! >= 116 && timer.nextTime! <= 122)
        timer.sentManually(at: 200, cadence: .relaxed)
        #expect(timer.nextTime! >= 230 && timer.nextTime! <= 250)
    }
}
