import Foundation
import CoreGraphics

/// Arc-length sampling keeps body sections at fixed spacing as they follow the head.
public struct BreachSpine {
    public let trajectory: JumpTrajectory
    public let length: Double
    public let bodyLength: Double
    public var lifetime: Double { trajectory.duration + (bodyLength + 65) / terminalSpeed }
    private let distances: [Double]
    private let initialPoint: CGPoint
    private let terminalPoint: CGPoint
    private let initialUnit: CGVector
    private let terminalUnit: CGVector
    private let initialSpeed: Double
    private let terminalSpeed: Double
    public init(trajectory: JumpTrajectory) {
        self.trajectory = trajectory
        distances = (0...256).map { Self.arcLength(at: trajectory.duration * Double($0) / 256, trajectory: trajectory) }
        length = distances.last!
        initialPoint = trajectory.position(at: 0)
        terminalPoint = trajectory.position(at: trajectory.duration)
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
        return Self.arcLength(at: age, trajectory: trajectory)
    }
    public func position(at distance: Double) -> CGPoint {
        if distance <= 0 {
            return CGPoint(x: initialPoint.x + initialUnit.dx * distance, y: initialPoint.y + initialUnit.dy * distance)
        }
        if distance >= length {
            let d = distance - length
            return CGPoint(x: terminalPoint.x + terminalUnit.dx * d, y: terminalPoint.y + terminalUnit.dy * d)
        }
        return trajectory.position(at: time(at: distance))
    }
    private func time(at distance: Double) -> Double {
        var lo = 0, hi = distances.count - 1
        while hi - lo > 1 {
            let middle = (lo + hi) / 2
            if distances[middle] < distance { lo = middle } else { hi = middle }
        }
        let start = trajectory.duration * Double(lo) / 256
        let end = trajectory.duration * Double(hi) / 256
        let u = (distance - distances[lo]) / max(0.0001, distances[hi] - distances[lo])
        var t = start + (end - start) * u
        for _ in 0..<4 {
            let velocity = trajectory.velocity(at: t)
            let error = Self.arcLength(at: t, trajectory: trajectory) - distance
            t = min(end, max(start, t - error / max(0.0001, hypot(velocity.dx, velocity.dy))))
        }
        return t
    }
    public func tangent(at distance: Double) -> CGVector {
        if distance <= 0 { return initialUnit }
        if distance >= length { return terminalUnit }
        let velocity = trajectory.velocity(at: time(at: distance))
        let speed = max(0.0001, hypot(velocity.dx, velocity.dy))
        return CGVector(dx: velocity.dx / speed, dy: velocity.dy / speed)
    }
    /// Place the next joint one rigid segment behind the previous pivot.
    /// Arc spacing alone shortens the chord and pulls apart a skinned joint.
    public func followingJoint(behind distance: Double, point: CGPoint, separation: Double) -> (distance: Double, position: CGPoint) {
        guard separation > 0.000001 else { return (distance, point) }
        func gap(_ s: Double) -> Double {
            let p = position(at: s)
            return hypot(p.x - point.x, p.y - point.y)
        }
        if gap(distance) >= separation {
            // A rigid head can extend outside a tightly curved path. Continue
            // from its attachment rather than detaching it to force a curve fit.
            let t = tangent(at: distance)
            return (distance - separation, CGPoint(x: point.x - t.dx * separation, y: point.y - t.dy * separation))
        }
        var near = distance, far = distance - separation
        while gap(far) < separation { far = distance - (distance - far) * 1.5 }
        for _ in 0..<28 {
            let middle = (near + far) / 2
            if gap(middle) < separation { near = middle } else { far = middle }
        }
        let s = (near + far) / 2
        return (s, position(at: s))
    }
    private static func arcLength(at time: Double, trajectory: JumpTrajectory) -> Double {
        let horizontal = abs(trajectory.distance / trajectory.duration)
        func primitive(_ vertical: Double) -> Double {
            if horizontal < 0.00000001 { return 0.5 * vertical * abs(vertical) }
            return 0.5 * (vertical * hypot(horizontal, vertical)
                          + horizontal * horizontal * asinh(vertical / horizontal))
        }
        return (primitive(trajectory.speedY) - primitive(trajectory.speedY - trajectory.gravity * time)) / trajectory.gravity
    }
}
