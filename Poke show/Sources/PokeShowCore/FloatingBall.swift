import Foundation
import CoreGraphics

public struct FloatingBallMotion {
    public enum Phase { case falling, floating }
    public private(set) var phase: Phase
    public private(set) var position: CGPoint
    public private(set) var velocity: CGVector
    public private(set) var rotation = 0.0
    public let radius: Double
    public let variation: Double
    private var landedAt: Double?
    public init(position: CGPoint, velocity: CGVector = .zero, radius: Double = 15,
                variation: Double, floating: Bool = false) {
        self.position = position; self.velocity = velocity; self.radius = radius
        self.variation = variation; phase = floating ? .floating : .falling
    }
    public mutating func nudge(_ impulse: Double) { velocity.dx += impulse }
    public mutating func resize(width: Double) {
        position.x = min(max(position.x, radius + 3), max(radius + 3, width - radius - 3))
    }
    @discardableResult public mutating func step(dt: Double, time: Double, width: Double,
                                                 surface: (Double) -> Double) -> Bool {
        guard dt > 0 else { return false }
        var landed = false
        if phase == .falling {
            velocity.dy -= 460 * dt
            position.x += velocity.dx * dt; position.y += velocity.dy * dt
            rotation += (variation > .pi ? 4 : -4) * dt
            if velocity.dy < 0 && position.y - radius <= surface(position.x) {
                phase = .floating; landedAt = time; landed = true
                position.y = surface(position.x) + radius * 0.45
                velocity.dy = min(42, abs(velocity.dy) * 0.12)
            }
        } else {
            let current = 10 * sin(time * 0.21 + variation) + 5 * sin(time * 0.57 + variation * 2)
            velocity.dx += (current - velocity.dx) * min(1, dt * 0.7)
            position.x += velocity.dx * dt
            let targetY = surface(position.x) + radius * 0.45 + sin(time * 2.2 + variation) * 1.1
            velocity.dy += ((targetY - position.y) * 65 - velocity.dy * 13) * dt
            position.y += velocity.dy * dt
            let slope = (surface(position.x + 5) - surface(position.x - 5)) / 10
            let settle = landedAt.map { exp(-max(0, time - $0) * 2.5) * sin((time - $0) * 16) * 0.2 } ?? 0
            let targetAngle = atan(slope) * 0.6 + sin(time * 1.7 + variation) * 0.09 + settle
            let delta = atan2(sin(targetAngle - rotation), cos(targetAngle - rotation))
            rotation += delta * min(1, dt * 8)
        }
        if position.x < radius + 3 { position.x = radius + 3; velocity.dx = abs(velocity.dx) * 0.5 + 3 }
        if position.x > width - radius - 3 { position.x = max(radius + 3, width - radius - 3); velocity.dx = -abs(velocity.dx) * 0.5 - 3 }
        return landed
    }
}
