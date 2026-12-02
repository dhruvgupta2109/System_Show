import Foundation
import CoreGraphics

/// Arc-length sampling keeps body sections at fixed spacing as they follow the head.
public struct BreachSpine {
    public let trajectory: JumpTrajectory
    public let length: Double
    public let bodyLength: Double
    public var lifetime: Double { trajectory.duration + (bodyLength + 65) / terminalSpeed }
    private let points: [CGPoint]
    private let distances: [Double]
    private let initialUnit: CGVector
    private let terminalUnit: CGVector
    private let initialSpeed: Double
    private let terminalSpeed: Double
    public init(trajectory: JumpTrajectory) {
        self.trajectory = trajectory
        var pts: [CGPoint] = [], lengths = [0.0]
        for i in 0...256 {
            let p = trajectory.position(at: trajectory.duration * Double(i) / 256)
            if let previous = pts.last { lengths.append(lengths.last! + hypot(p.x - previous.x, p.y - previous.y)) }
            pts.append(p)
        }
        points = pts; distances = lengths; length = lengths.last!
        // Longer than the entire airborne arc: the tail cannot breach before the head returns.
        bodyLength = length * 1.06
        let a = trajectory.velocity(at: 0), b = trajectory.velocity(at: trajectory.duration)
        initialSpeed = hypot(a.dx, a.dy); terminalSpeed = hypot(b.dx, b.dy)
        initialUnit = CGVector(dx: a.dx / initialSpeed, dy: a.dy / initialSpeed)
        terminalUnit = CGVector(dx: b.dx / terminalSpeed, dy: b.dy / terminalSpeed)
    }
    public func headDistance(at age: Double) -> Double {
        if age < 0 { return age * initialSpeed }
        if age >= trajectory.duration { return length + (age - trajectory.duration) * terminalSpeed }
        let index = age / trajectory.duration * 256
        let lo = min(255, Int(index)), fraction = index - Double(lo)
        return distances[lo] + (distances[lo + 1] - distances[lo]) * fraction
    }
    public func position(at distance: Double) -> CGPoint {
        if distance <= 0 {
            return CGPoint(x: points[0].x + initialUnit.dx * distance, y: points[0].y + initialUnit.dy * distance)
        }
        if distance >= length {
            let d = distance - length
            return CGPoint(x: points.last!.x + terminalUnit.dx * d, y: points.last!.y + terminalUnit.dy * d)
        }
        var lo = 0, hi = distances.count - 1
        while hi - lo > 1 {
            let middle = (lo + hi) / 2
            if distances[middle] < distance { lo = middle } else { hi = middle }
        }
        let u = (distance - distances[lo]) / max(0.0001, distances[hi] - distances[lo])
        return CGPoint(x: points[lo].x + (points[hi].x - points[lo].x) * u,
                       y: points[lo].y + (points[hi].y - points[lo].y) * u)
    }
    public func tangent(at distance: Double) -> CGVector {
        let a = position(at: distance - 0.5), b = position(at: distance + 0.5)
        let magnitude = max(0.0001, hypot(b.x - a.x, b.y - a.y))
        return CGVector(dx: (b.x - a.x) / magnitude, dy: (b.y - a.y) / magnitude)
    }
}
