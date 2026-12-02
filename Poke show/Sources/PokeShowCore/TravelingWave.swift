import Foundation

public enum WaveCadence: String, CaseIterable, Sendable {
    case frequent, natural, relaxed
    public var title: String {
        switch self { case .frequent: return "Frequent · 8–14 s"
        case .natural: return "Natural · 15–25 s"; case .relaxed: return "Relaxed · 30–50 s" }
    }
    public var interval: ClosedRange<Double> {
        switch self { case .frequent: return 8...14; case .natural: return 15...25; case .relaxed: return 30...50 }
    }
}

public enum WaveSize: String, CaseIterable, Sendable {
    case gentle, rolling, surging
    public var title: String { rawValue.capitalized }
    public var amplitude: Double { self == .gentle ? 14 : (self == .rolling ? 28 : 44) }
}

public struct TravelingWave: Sendable {
    public let born: Double
    public let amplitude: Double
    public let width: Double
    public let speed: Double
    public init(born: Double, amplitude: Double, width: Double = 85, speed: Double = 205) {
        self.born = born; self.amplitude = amplitude; self.width = width; self.speed = speed
    }
    public func center(at time: Double) -> Double { -width * 3 + max(0, time - born) * speed }
    public func displacement(x: Double, time: Double) -> Double {
        guard time >= born else { return 0 }
        let dx = x - center(at: time)
        let slope = dx > 0 ? 1.7 : 0.7
        let crest = exp(-pow(dx * slope / width, 2))
        let trough = exp(-pow((dx - width * 1.3) / (width * 0.9), 2))
        return amplitude * (crest - 0.22 * trough)
    }
    public func finished(at time: Double, displayWidth: Double) -> Bool { center(at: time) > displayWidth + width * 4 }
}

public struct WaveTimer {
    public private(set) var nextTime: Double?
    private var random: SeededRandom
    private var previousCadence = WaveCadence.natural
    public init(seed: UInt64) {
        random = SeededRandom(seed: seed ^ 0xD0C0CEAB)
        nextTime = random.value(4...8)
    }
    public mutating func due(at time: Double, enabled: Bool, cadence: WaveCadence) -> Bool {
        guard enabled else { nextTime = nil; return false }
        if nextTime == nil { nextTime = time + random.value(3...6) }
        if previousCadence != cadence {
            previousCadence = cadence; nextTime = time + random.value(cadence.interval)
        }
        guard let deadline = nextTime, time >= deadline else { return false }
        nextTime = time + random.value(cadence.interval)
        return true
    }
    public mutating func sentManually(at time: Double, cadence: WaveCadence) {
        previousCadence = cadence
        nextTime = time + random.value(cadence.interval)
    }
}
