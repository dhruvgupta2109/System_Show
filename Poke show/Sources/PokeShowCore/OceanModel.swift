import Foundation
import CoreGraphics

public enum Species: String, CaseIterable, Codable, Sendable {
    case magikarp, gyarados, lapras, mantine, finizen
    public var name: String { rawValue.capitalized }
    public var size: Double {
        switch self { case .magikarp: return 65; case .gyarados: return 235
        case .lapras: return 125; case .mantine: return 110; case .finizen: return 90 }
    }
    public var height: ClosedRange<Double> {
        switch self { case .magikarp: return 35...75; case .gyarados: return 240...400
        case .lapras: return 65...120; case .mantine: return 110...190; case .finizen: return 100...180 }
    }
    public var wait: ClosedRange<Double> {
        switch self { case .magikarp: return 4...10; case .gyarados: return 18...35
        case .lapras: return 12...24; case .mantine: return 8...18; case .finizen: return 5...12 }
    }
    public var splash: Double {
        switch self { case .magikarp: return 0.6; case .gyarados: return 2.0
        case .lapras: return 1.35; case .mantine: return 0.85; case .finizen: return 0.8 }
    }
}

public enum Activity: String, CaseIterable, Sendable {
    case calm, lively, busy
    public var title: String { rawValue.capitalized }
    public var waitMultiplier: Double { self == .calm ? 1.7 : (self == .busy ? 0.48 : 1) }
    public var limit: Int { self == .calm ? 3 : (self == .busy ? 6 : 5) }
}

public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var n = state
        n = (n ^ (n >> 30)) &* 0xBF58476D1CE4E5B9
        n = (n ^ (n >> 27)) &* 0x94D049BB133111EB
        return n ^ (n >> 31)
    }
    public mutating func value(_ range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &self)
    }
}

public struct SimulationClock {
    public private(set) var elapsed: Double = 0
    private var last: Double?
    public init() {}
    public mutating func resetFrame() { last = nil }
    public mutating func tick(timestamp: Double, paused: Bool = false) -> Double {
        defer { last = timestamp }
        guard !paused, let previous = last else { return 0 }
        let dt = min(max(timestamp - previous, 0), 0.05)
        elapsed += dt
        return dt
    }
}

public struct Impact: Sendable {
    public let x: Double
    public let born: Double
    public let power: Double
    public init(x: Double, born: Double, power: Double) {
        self.x = x; self.born = born; self.power = power
    }
    public func displacement(x px: Double, time: Double) -> Double {
        let age = time - born
        guard age >= 0 && age < 4 else { return 0 }
        let dx = abs(px - x)
        return power * 2.5 * exp(-age * 1.8 - dx / 100) * cos(dx * 0.08 - age * 9)
    }
}

public enum OceanSurface {
    public static func height(x: Double, time: Double, baseline: Double, impacts: [Impact] = [], waves: [TravelingWave] = []) -> Double {
        baseline + 3.2 * sin(x * 0.012 + time * 0.85)
        + 1.9 * sin(x * 0.027 - time * 1.25 + 1.4)
        + 0.9 * sin(x * 0.061 + time * 1.8 + 0.3)
        + impacts.reduce(0) { $0 + $1.displacement(x: x, time: time) }
        + waves.reduce(0) { $0 + $1.displacement(x: x, time: time) }
    }
}

public struct JumpTrajectory: Sendable {
    public let startX: Double
    public let startY: Double
    public let distance: Double
    public let rise: Double
    public let gravity: Double
    public var speedY: Double { sqrt(2 * gravity * rise) }
    public var duration: Double { 2 * speedY / gravity }
    public var apexTime: Double { duration / 2 }
    public init(startX: Double, startY: Double, distance: Double, rise: Double, gravity: Double = 380) {
        self.startX = startX; self.startY = startY; self.distance = distance
        self.rise = max(1, rise); self.gravity = max(1, gravity)
    }
    public func position(at time: Double) -> CGPoint {
        CGPoint(x: startX + distance * time / duration,
                y: startY + speedY * time - 0.5 * gravity * time * time)
    }
    public func velocity(at time: Double) -> CGVector {
        CGVector(dx: distance / duration, dy: speedY - gravity * time)
    }
    public func crossedSurface(previousTime: Double, time: Double,
                               surface: (Double, Double) -> Double) -> Bool {
        guard time > apexTime else { return false }
        let a = position(at: previousTime), b = position(at: time)
        return a.y > surface(a.x, previousTime) && b.y <= surface(b.x, time)
    }
}

public enum ScreenGeometry {
    /// AX uses a top-left origin relative to the primary screen. Cocoa uses global bottom-left coordinates.
    public static func cocoaRect(fromAX rect: CGRect, primaryTop: Double) -> CGRect {
        CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
    }
    public static func localRect(_ global: CGRect, screen: CGRect) -> CGRect {
        global.offsetBy(dx: -screen.minX, dy: -screen.minY)
    }
    public static func waterBaseline(screen: CGRect, visible: CGRect, offset: Double,
                                     previous: Double? = nil) -> Double {
        let reserved = Double(visible.minY - screen.minY)
        let dockTop: Double = reserved > 8 && reserved < 220 ? reserved : (previous.map { $0 - offset } ?? 70)
        return min(max(dockTop + offset, 30), Double(screen.height) * 0.3)
    }
}

public struct JumpScheduler {
    public private(set) var next: [Species: Double] = [:]
    private var streams: [Species: SeededRandom] = [:]
    private var spacing: SeededRandom
    private var nextLaunch = 0.0
    public init(seed: UInt64) {
        spacing = SeededRandom(seed: seed ^ 0xA71C9B5D)
        for (index, species) in Species.allCases.enumerated() {
            streams[species] = SeededRandom(seed: seed &+ UInt64(index + 1) &* 0x9E3779B97F4A7C15)
        }
        postponeAll(until: 0)
    }
    private mutating func draw(_ species: Species, _ range: ClosedRange<Double>) -> Double {
        var stream = streams[species]!
        let value = stream.value(range)
        streams[species] = stream
        return value
    }
    public mutating func due(at time: Double, enabled: Set<Species>, active: [Species], activity: Activity) -> [Species] {
        guard time >= nextLaunch else { return [] }
        let ready = Species.allCases.filter { enabled.contains($0) && time >= (next[$0] ?? .infinity) }
            .sorted { next[$0]! < next[$1]! }
        for species in ready {
            guard active.count < activity.limit, !active.contains(species) else {
                next[species] = time + draw(species, 0.8...2.5)
                continue
            }
            next[species] = .infinity
            // Independent deadlines may overlap, but they never produce a batch on one frame.
            nextLaunch = time + spacing.value(activity == .busy ? 0.18...0.5 : 0.35...0.9)
            return [species]
        }
        return []
    }
    public mutating func finished(_ species: Species, at time: Double, activity: Activity) {
        next[species] = time + draw(species, species.wait) * activity.waitMultiplier
    }
    public mutating func retry(_ species: Species, at time: Double) {
        next[species] = time + draw(species, 0.5...1.7)
    }
    public mutating func postponeAll(until time: Double) {
        for species in Species.allCases {
            let initial: ClosedRange<Double>
            switch species {
            case .magikarp: initial = 0.8...3.0
            case .finizen: initial = 2.8...6.5
            case .mantine: initial = 4.0...9.0
            case .lapras: initial = 5.5...12.5
            case .gyarados: initial = 8.0...17.0
            }
            next[species] = time + draw(species, initial)
        }
        nextLaunch = time
    }
}
