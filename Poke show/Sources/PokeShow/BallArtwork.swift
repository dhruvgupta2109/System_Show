import Cocoa
import SpriteKit
import PokeShowCore

@MainActor enum BallArtwork {
    private static var shells: [PokeballKind: SKTexture] = [:]
    private static var closed: [PokeballKind: SKTexture] = [:]
    private static var images: [PokeballKind: NSImage] = [:]
    static func seam(_ kind: PokeballKind) -> NSColor {
        kind == .premier || kind == .luxury ? color(0.72, 0.07, 0.12) : color(0.07, 0.09, 0.12)
    }
    static func energy(_ kind: PokeballKind) -> NSColor { kind == .golden ? color(1, 0.74, 0.17) : .systemRed }
    static func image(_ kind: PokeballKind) -> NSImage {
        if let image = images[kind] { return image }
        let image = draw(kind, closed: true); images[kind] = image; return image
    }
    static func texture(_ kind: PokeballKind, closed full: Bool = false) -> SKTexture {
        if let texture = full ? closed[kind] : shells[kind] { return texture }
        let texture = SKTexture(image: full ? image(kind) : draw(kind, closed: false))
        texture.filteringMode = .linear
        if full { closed[kind] = texture } else { shells[kind] = texture }
        return texture
    }
    private static func color(_ r: Double, _ g: Double, _ b: Double) -> NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
    }
    private static func draw(_ kind: PokeballKind, closed: Bool) -> NSImage {
        NSImage(size: CGSize(width: 128, height: 128), flipped: false) { _ in
            let circle = NSBezierPath(ovalIn: CGRect(x: 4, y: 4, width: 120, height: 120))
            NSGraphicsContext.saveGraphicsState(); circle.addClip()
            let lower = kind == .luxury ? [color(0.26,0.27,0.29), color(0.055,0.065,0.08)]
                : [color(1,1,1), color(0.64,0.69,0.73)]
            NSGradient(colors: lower)!.draw(in: circle, angle: -55)
            let upper = NSBezierPath(rect: CGRect(x: 0, y: 64, width: 128, height: 64))
            let colors: [NSColor]
            switch kind {
            case .poke: colors = [color(1,0.38,0.33),color(0.86,0.04,0.09),color(0.40,0.02,0.07)]
            case .great, .lure: colors = [color(0.26,0.67,0.96),color(0.03,0.29,0.61),color(0.015,0.10,0.25)]
            case .ultra, .luxury: colors = [color(0.31,0.34,0.38),color(0.06,0.08,0.11),color(0.015,0.02,0.03)]
            case .net: colors = [color(0.27,0.75,0.72),color(0.025,0.46,0.48),color(0.01,0.17,0.22)]
            case .dive: colors = [color(0.23,0.77,1),color(0.035,0.40,0.82),color(0.01,0.16,0.40)]
            case .heavy: colors = [color(0.74,0.79,0.84),color(0.40,0.46,0.53),color(0.16,0.20,0.27)]
            case .premier: colors = [color(1,1,1),color(0.92,0.94,0.96),color(0.62,0.68,0.72)]
            case .golden: colors = [color(1,0.94,0.60),color(0.97,0.68,0.12),color(0.48,0.26,0.025)]
            }
            NSGradient(colors: colors)!.draw(in: upper, angle: -55)
            NSGraphicsContext.saveGraphicsState(); upper.addClip()
            func stroke(_ points: [CGPoint], _ shade: NSColor, _ width: CGFloat) {
                let path = NSBezierPath(); path.move(to: points[0]); points.dropFirst().forEach { path.line(to: $0) }
                path.lineWidth = width; path.lineCapStyle = .round; path.lineJoinStyle = .round
                shade.setStroke(); path.stroke()
            }
            let gold = color(1,0.79,0.22), red = color(0.92,0.09,0.16)
            switch kind {
            case .great:
                stroke([CGPoint(x:22,y:67),CGPoint(x:27,y:99),CGPoint(x:39,y:115)],red,17)
                stroke([CGPoint(x:106,y:67),CGPoint(x:101,y:99),CGPoint(x:89,y:115)],red,17)
            case .ultra:
                for x in [34.0,94.0] { stroke([CGPoint(x:x,y:63),CGPoint(x:x,y:106)],gold,15) }
                stroke([CGPoint(x:34,y:104),CGPoint(x:94,y:104)],gold,13)
            case .net:
                for x in stride(from: -100.0, through: 180, by: 19) {
                    stroke([CGPoint(x:x,y:60),CGPoint(x:x+70,y:130)],color(0.015,0.12,0.16),4)
                    stroke([CGPoint(x:x,y:60),CGPoint(x:x-70,y:130)],color(0.015,0.12,0.16),4)
                }
            case .dive:
                let wave = NSBezierPath(); wave.move(to: CGPoint(x:0,y:76))
                wave.curve(to:CGPoint(x:128,y:84),controlPoint1:CGPoint(x:55,y:128),controlPoint2:CGPoint(x:68,y:46))
                wave.lineWidth = 15; color(0.62,0.94,1).setStroke(); wave.stroke()
                let crest = NSBezierPath(); crest.move(to:CGPoint(x:22,y:106))
                crest.curve(to:CGPoint(x:90,y:117),controlPoint1:CGPoint(x:35,y:88),controlPoint2:CGPoint(x:69,y:136))
                crest.lineWidth = 8; crest.stroke()
            case .lure:
                stroke([CGPoint(x:20,y:118),CGPoint(x:64,y:84),CGPoint(x:108,y:118)],red,15)
                gold.setFill()
                for x in [21.0,92.0] { NSBezierPath(roundedRect:CGRect(x:x,y:72,width:15,height:20),xRadius:5,yRadius:5).fill() }
            case .heavy:
                for p in [CGPoint(x:21,y:82),CGPoint(x:107,y:82),CGPoint(x:43,y:109),CGPoint(x:85,y:109)] {
                    let stud = NSBezierPath(ovalIn:CGRect(x:p.x-9,y:p.y-7,width:18,height:14))
                    NSGradient(starting:color(0.30,0.65,0.92),ending:color(0.04,0.16,0.35))!.draw(in:stud,angle:-70)
                    color(0.10,0.18,0.27).setStroke(); stud.lineWidth = 2; stud.stroke()
                }
            case .luxury:
                stroke([CGPoint(x:0,y:88),CGPoint(x:128,y:88)],gold,5)
                stroke([CGPoint(x:0,y:113),CGPoint(x:128,y:113)],gold,3)
            default: break
            }
            NSGraphicsContext.restoreGraphicsState()
            if kind == .luxury {
                gold.setFill(); NSBezierPath(rect:CGRect(x:0,y:38,width:128,height:4)).fill()
            }
            NSColor.white.withAlphaComponent(kind == .golden ? 0.55 : 0.26).setFill()
            NSBezierPath(ovalIn:CGRect(x:25,y:89,width:33,height:15)).fill()
            NSGraphicsContext.restoreGraphicsState()
            color(0.075,0.09,0.12).setStroke(); circle.lineWidth = 3; circle.stroke()
            if closed {
                seam(kind).setFill(); NSBezierPath(rect:CGRect(x:5,y:57,width:118,height:13)).fill()
                let button = NSBezierPath(ovalIn:CGRect(x:44,y:44,width:40,height:40))
                color(0.94,0.96,0.98).setFill(); button.fill()
                seam(kind).setStroke(); button.lineWidth = 7; button.stroke()
                let inset = NSBezierPath(ovalIn:CGRect(x:54,y:54,width:20,height:20))
                color(0.65,0.70,0.73).setStroke(); inset.lineWidth = 2; inset.stroke()
            }
            return true
        }
    }
}
