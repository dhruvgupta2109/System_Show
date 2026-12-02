import CoreGraphics

/// A compact alpha map, indexed in CGImage row order; SpriteKit points have a bottom-left origin.
public struct AlphaHitMask {
    public let width: Int
    public let height: Int
    private let alpha: [UInt8]
    public init?(image: CGImage, maximumDimension: Int = 256) {
        let scale = min(1, Double(maximumDimension) / Double(max(image.width, image.height)))
        let w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        width = w; height = h
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        var valid = false
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h)); valid = true
        }
        guard valid else { return nil }
        alpha = stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }
    public func contains(_ point: CGPoint, size: CGSize, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> Bool {
        guard size.width > 0 && size.height > 0 else { return false }
        let u = point.x / size.width + anchor.x, v = point.y / size.height + anchor.y
        guard u >= 0 && u < 1 && v >= 0 && v < 1 else { return false }
        let x = min(width - 1, Int(u * Double(width)))
        let y = min(height - 1, Int((1 - v) * Double(height)))
        return alpha[y * width + x] > 70
    }
    public func opaquePoints(size: CGSize, stride step: Int = 5) -> [CGPoint] {
        var points: [CGPoint] = []
        for y in Swift.stride(from: 0, to: height, by: step) {
            for x in Swift.stride(from: 0, to: width, by: step) where alpha[y * width + x] > 150 {
                points.append(CGPoint(x: (Double(x) + 0.5) / Double(width) * size.width - size.width / 2,
                                      y: (1 - (Double(y) + 0.5) / Double(height)) * size.height - size.height / 2))
            }
        }
        return points
    }
}
