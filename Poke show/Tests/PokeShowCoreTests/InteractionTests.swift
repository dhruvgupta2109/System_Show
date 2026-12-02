import Testing
import CoreGraphics
import CoreFoundation
@testable import PokeShowCore

@Suite struct InteractionTests {
    @Test func ballFallsLandsAndFloatsWithTheMovingWater() {
        var ball = FloatingBallMotion(position: CGPoint(x: 200, y: 240), velocity: CGVector(dx: 24, dy: 40), variation: 1.8)
        var landings = 0, floatingFrames = 0, maximumError = 0.0
        for frame in 1...3600 {
            let time = Double(frame) / 120
            let surface: (Double) -> Double = { x in 90 + sin(time * 0.8 + x * 0.02) * 5 }
            if ball.step(dt: 1.0 / 120, time: time, width: 800, surface: surface) { landings += 1 }
            if ball.phase == .floating {
                floatingFrames += 1
                if floatingFrames > 120 { maximumError = max(maximumError, abs(ball.position.y - surface(ball.position.x) - ball.radius * 0.45)) }
            }
            #expect(ball.position.x >= 18 && ball.position.x <= 782)
        }
        #expect(landings == 1)
        #expect(ball.phase == .floating && floatingFrames > 3000)
        #expect(maximumError < 4)
        #expect(abs(ball.position.x - 200) > 5)
        let paused = ball.position
        ball.step(dt: 0, time: 1000, width: 800, surface: { _ in 500 })
        #expect(ball.position == paused)
        ball.resize(width: 90)
        #expect(ball.position.x <= 72)
    }
    @Test func alphaHitTestingRejectsTransparentBackgroundAndFlipsImageRows() {
        var pixels = [UInt8](repeating: 0, count: 40 * 40 * 4)
        for y in 0..<20 { for x in 0..<20 { pixels[(y * 40 + x) * 4] = 255; pixels[(y * 40 + x) * 4 + 3] = 255 } }
        let data = CFDataCreate(nil, pixels, pixels.count)!
        let provider = CGDataProvider(data: data)!
        let image = CGImage(width: 40, height: 40, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 160,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let mask = AlphaHitMask(image: image)!
        #expect(mask.contains(CGPoint(x: -10, y: 10), size: CGSize(width: 40, height: 40)))
        #expect(!mask.contains(CGPoint(x: 10, y: 10), size: CGSize(width: 40, height: 40)))
        #expect(!mask.contains(CGPoint(x: -10, y: -10), size: CGSize(width: 40, height: 40)))
        #expect(!mask.contains(CGPoint(x: 100, y: 100), size: CGSize(width: 40, height: 40)))
        #expect(mask.opaquePoints(size: CGSize(width: 40, height: 40)).allSatisfy { $0.x < 0 && $0.y > 0 })
    }
}
