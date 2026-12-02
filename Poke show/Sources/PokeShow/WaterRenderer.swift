import Cocoa
import SpriteKit
import PokeShowCore

@MainActor final class WaterRenderer {
    let body = SKSpriteNode(color: .white, size: .zero)
    let crest = SKShapeNode()
    let foam = SKShapeNode()
    let airMask = SKShapeNode()
    private let shader: SKShader
    private let clockUniform = SKUniform(name: "u_clock", float: 0)
    private let widthUniform = SKUniform(name: "u_width", float: 1)
    private let depthUniform = SKUniform(name: "u_depth", float: 1)
    private let baselineUniform = SKUniform(name: "u_baseline", float: 90)
    private let impactUniforms = (0..<6).map { SKUniform(name: "u_hit\($0)", vectorFloat4: SIMD4<Float>(0, -100, 0, 0)) }
    private let swellUniforms = (0..<2).map { SKUniform(name: "u_swell\($0)", vectorFloat4: .zero) }
    private let curls = [SKShapeNode(), SKShapeNode()]
    private let breakers = [SKShapeNode(), SKShapeNode()]
    init(parent: SKNode) {
        let impacts = (0..<6).map { "wave += impact(x, u_hit\($0), u_clock);" }.joined(separator: "\n")
        shader = SKShader(source: """
        float impact(float x, vec4 hit, float clock) {
            float age = clock - hit.y;
            if (age < 0.0 || age > 4.0) return 0.0;
            float dx = abs(x-hit.x);
            return hit.z * 2.5 * exp(-age*1.8-dx/100.0) * cos(dx*0.08-age*9.0);
        }
        float swell(float x, vec4 p) {
            float dx = x-p.x;
            float w = max(p.z,1.0);
            float slope = dx > 0.0 ? 1.7 : 0.7;
            float a = dx*slope/w;
            float b = (dx-w*1.3)/(w*0.9);
            return p.y*(exp(-a*a)-0.22*exp(-b*b))*p.w;
        }
        void main() {
            float x = v_tex_coord.x * u_width;
            float y = v_tex_coord.y * u_depth;
            float wave = u_baseline + 3.2*sin(x*0.012+u_clock*0.85)
                +1.9*sin(x*0.027-u_clock*1.25+1.4)+0.9*sin(x*0.061+u_clock*1.8+0.3);
            \(impacts)
            wave += swell(x,u_swell0) + swell(x,u_swell1);
            float edge = 1.0-smoothstep(wave-0.8,wave+0.8,y);
            float h = clamp(y/max(wave,1.0),0.0,1.0);
            vec3 color = mix(vec3(0.015,0.15,0.30),vec3(0.10,0.64,0.72),pow(h,1.4));
            float flow = sin(x*0.035+y*0.17+u_clock*1.1)
                * sin(x*0.021-y*0.23-u_clock*0.8);
            float caustic = pow(max(flow,0.0),8.0);
            color += caustic*vec3(0.06,0.17,0.15)*h;
            float shimmer = pow(max(sin(x*0.065+u_clock*0.6+y*0.4),0.0),18.0);
            color += shimmer*vec3(0.02,0.07,0.08)*h;
            color += exp(-abs(y-wave+2.0)*0.9)*vec3(0.08,0.22,0.22);
            float alpha = edge * mix(0.93,0.72,h);
            gl_FragColor = vec4(color*alpha,alpha);
        }
        """)
        shader.uniforms = [clockUniform, widthUniform, depthUniform, baselineUniform] + impactUniforms + swellUniforms
        body.shader = shader
        body.anchorPoint = .zero
        body.zPosition = 1
        parent.addChild(body)
        crest.strokeColor = NSColor(calibratedRed: 0.53, green: 0.95, blue: 0.97, alpha: 0.65)
        crest.lineWidth = 1.4; crest.zPosition = 20
        foam.strokeColor = NSColor(calibratedRed: 0.88, green: 1, blue: 1, alpha: 0.8)
        foam.lineWidth = 1.8; foam.zPosition = 21
        parent.addChild(crest); parent.addChild(foam)
        for i in 0..<2 {
            curls[i].fillColor = NSColor(calibratedRed: 0.12, green: 0.69, blue: 0.76, alpha: 0.9)
            curls[i].strokeColor = .clear; curls[i].zPosition = 22; parent.addChild(curls[i])
            breakers[i].fillColor = .clear
            breakers[i].strokeColor = NSColor(calibratedRed: 0.88, green: 1, blue: 1, alpha: 0.93)
            breakers[i].lineWidth = 2.2; breakers[i].zPosition = 23; parent.addChild(breakers[i])
        }
        airMask.fillColor = .white; airMask.strokeColor = .white; airMask.lineWidth = 0
    }
    func update(size: CGSize, baseline: Double, time: Double, impacts: [Impact], waves: [TravelingWave]) {
        let depth = baseline + 100
        body.size = CGSize(width: size.width, height: depth)
        clockUniform.floatValue = Float(time)
        widthUniform.floatValue = Float(size.width)
        depthUniform.floatValue = Float(depth)
        baselineUniform.floatValue = Float(baseline)
        for i in 0..<2 {
            guard i < waves.count else {
                swellUniforms[i].vectorFloat4Value = .zero
                curls[i].path = nil; breakers[i].path = nil; continue
            }
            let wave = waves[i], x = wave.center(at: time)
            swellUniforms[i].vectorFloat4Value = SIMD4(Float(x), Float(wave.amplitude), Float(wave.width), 1)
            let y = OceanSurface.height(x: x, time: time, baseline: baseline, impacts: impacts, waves: waves)
            let roll = 0.75 + 0.25 * sin((time - wave.born) * 3.4)
            let h = wave.amplitude * 0.43
            let curl = CGMutablePath()
            curl.move(to: CGPoint(x: x - 33, y: y - 3))
            curl.addCurve(to: CGPoint(x: x + 26, y: y - 5),
                          control1: CGPoint(x: x - 10, y: y + h * roll),
                          control2: CGPoint(x: x + 28, y: y + h * roll + 3))
            curl.addCurve(to: CGPoint(x: x + 6, y: y - 2),
                          control1: CGPoint(x: x + 29, y: y - 15),
                          control2: CGPoint(x: x + 8, y: y - 16))
            curl.addQuadCurve(to: CGPoint(x: x - 33, y: y - 3), control: CGPoint(x: x + 7, y: y + 7))
            curl.closeSubpath(); curls[i].path = curl
            let cap = CGMutablePath()
            cap.move(to: CGPoint(x: x - 35, y: y - 2))
            cap.addCurve(to: CGPoint(x: x + 25, y: y - 5),
                         control1: CGPoint(x: x - 10, y: y + h * roll),
                         control2: CGPoint(x: x + 28, y: y + h * roll + 3))
            cap.addQuadCurve(to: CGPoint(x: x + 9, y: y - 8), control: CGPoint(x: x + 25, y: y - 17))
            for j in 0..<8 {
                let dx = Double(j) * 7 - 36
                let py = y - 2 - Double(j % 3) * 2 + sin(time * 8 + Double(j)) * 1.3
                cap.move(to: CGPoint(x: x + dx, y: py))
                cap.addLine(to: CGPoint(x: x + dx + 3, y: py + 1))
            }
            breakers[i].path = cap
        }
        for i in 0..<6 {
            impactUniforms[i].vectorFloat4Value = i < impacts.count
                ? SIMD4(Float(impacts[i].x), Float(impacts[i].born), Float(impacts[i].power), 1)
                : SIMD4(0, -100, 0, 0)
        }
        let line = CGMutablePath(), bits = CGMutablePath(), mask = CGMutablePath()
        var first = true, foamPen = false
        for x in stride(from: 0.0, through: Double(size.width) + 6, by: 6) {
            let px = min(x, size.width)
            let y = OceanSurface.height(x: px, time: time, baseline: baseline, impacts: impacts, waves: waves)
            let p = CGPoint(x: px, y: y)
            if first { line.move(to: p); mask.move(to: p); first = false }
            else { line.addLine(to: p); mask.addLine(to: p) }
            if sin(px * 0.041 + time * 0.6) + sin(px * 0.017 - time * 0.3) > 1.1 {
                if foamPen { bits.addLine(to: p) } else { bits.move(to: p) }
                foamPen = true
            } else { foamPen = false }
        }
        mask.addLine(to: CGPoint(x: size.width, y: size.height))
        mask.addLine(to: CGPoint(x: 0, y: size.height)); mask.closeSubpath()
        crest.path = line; foam.path = bits; airMask.path = mask
    }
}
