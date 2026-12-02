import Cocoa

let size = CGSize(width: 1024, height: 1024)
let image = NSImage(size: size, flipped: false) { _ in
    let tile = NSBezierPath(roundedRect: CGRect(origin: .zero, size: size), xRadius: 220, yRadius: 220)
    NSGradient(starting: NSColor(calibratedRed: 0.02, green: 0.18, blue: 0.32, alpha: 1),
               ending: NSColor(calibratedRed: 0.07, green: 0.64, blue: 0.68, alpha: 1))!.draw(in: tile, angle: 70)
    NSGraphicsContext.saveGraphicsState()
    let ball = NSBezierPath(ovalIn: CGRect(x: 232, y: 300, width: 560, height: 560))
    ball.addClip()
    NSColor(calibratedRed: 1, green: 0.98, blue: 0.91, alpha: 1).setFill()
    ball.fill()
    NSColor(calibratedRed: 0.98, green: 0.32, blue: 0.29, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: 220, y: 580, width: 600, height: 300)).fill()
    NSColor(calibratedRed: 0.08, green: 0.16, blue: 0.23, alpha: 1).setFill()
    NSBezierPath(rect: CGRect(x: 210, y: 550, width: 620, height: 55)).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor(calibratedRed: 0.08, green: 0.16, blue: 0.23, alpha: 1).setFill()
    NSBezierPath(ovalIn: CGRect(x: 435, y: 500, width: 154, height: 154)).fill()
    NSColor.white.setFill()
    NSBezierPath(ovalIn: CGRect(x: 462, y: 527, width: 100, height: 100)).fill()
    for row in 0..<3 {
        let wave = NSBezierPath()
        for x in stride(from: 100.0, through: 924, by: 4) {
            let p = CGPoint(x: x, y: 180 + Double(row) * 65 + 20 * sin(x * 0.018 + Double(row)))
            if x == 100 { wave.move(to: p) } else { wave.line(to: p) }
        }
        NSColor(calibratedRed: 0.6, green: 0.98, blue: 0.98, alpha: 0.95).setStroke()
        wave.lineWidth = 17; wave.lineCapStyle = .round; wave.stroke()
    }
    return true
}
guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(1) }
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
