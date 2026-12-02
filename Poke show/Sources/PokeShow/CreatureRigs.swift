import Cocoa
import SpriteKit
import SceneKit
import Metal
import simd
import PokeShowCore

@MainActor protocol CreatureRig: AnyObject {
    var root: SKNode { get }
    var contact: SKNode { get }
    var tailContact: SKNode? { get }
    func animate(age: Double, phase: Double)
}

private func rotation(_ m: simd_float4x4) -> simd_float3x3 {
    simd_float3x3(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                  SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                  SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))
}
private func matrix(_ r: simd_float3x3, position p: SIMD3<Float>) -> simd_float4x4 {
    simd_float4x4(SIMD4(r.columns.0, 0), SIMD4(r.columns.1, 0), SIMD4(r.columns.2, 0), SIMD4(p, 1))
}

/// Real textured, skinned Pokémon meshes rendered with SceneKit into the existing water mask.
@MainActor class ModelRig: CreatureRig {
    let root = SKNode()
    let contact = SKNode()
    var tailContact: SKNode? { nil }
    let scene = SCNScene()
    let character = SCNNode()
    let camera = SCNNode()
    let viewport: SKSpriteNode
    let renderer: SCNRenderer
    private var lastRenderedAge = -100.0
    private(set) var renderedFrames = 0
    private(set) var renderedVisiblePixels = false
    private(set) var hitMask: AlphaHitMask?
    var bones: [String: SCNNode] = [:]
    var restLocal: [String: simd_float4x4] = [:]
    var restWorld: [String: simd_float4x4] = [:]
    let viewportSize: CGSize

    init(source: SCNSceneSource, viewportSize: CGSize) {
        self.viewportSize = viewportSize
        viewport = SKSpriteNode(color: .clear, size: viewportSize)
        renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        root.addChild(viewport); root.addChild(contact)
        // SceneKit's USDZ importer is stateful: create a new source for each instance.
        // Reusing a source after moving its scene nodes can fail on the next appearance.
        let instance = SCNSceneSource(url: source.url!, options: nil)!
        let imported = try! instance.scene(options: nil) // Resource and skeleton are validated at startup.
        let asset = SCNNode(); asset.simdTransform = imported.rootNode.simdTransform
        for child in imported.rootNode.childNodes { asset.addChildNode(child) }
        character.addChildNode(asset); scene.rootNode.addChildNode(character)
        character.enumerateChildNodes { node, _ in
            if let skin = node.skinner {
                for bone in skin.bones { if let name = bone.name { self.bones[name] = bone } }
            }
            for material in node.geometry?.materials ?? [] {
                material.lightingModel = .physicallyBased
                material.roughness.contents = 0.62
                material.metalness.contents = 0.0
                material.isDoubleSided = true
            }
        }
        for (name, bone) in bones { restLocal[name] = bone.simdTransform; restWorld[name] = bone.simdWorldTransform }
        for (alias, original) in [("LArm","L_Arm"),("RArm","R_Arm"),("LForeArm","L_ForeArm"),
                                  ("RForeArm","R_ForeArm"),("LThigh","L_UpLeg"),("RThigh","R_UpLeg"),
                                  ("LLeg","L_Leg"),("RLeg","R_Leg")] where bones[alias] == nil {
            bones[alias] = bones[original]; restLocal[alias] = restLocal[original]; restWorld[alias] = restWorld[original]
        }
        scene.background.contents = NSColor.clear
        camera.camera = SCNCamera()
        camera.camera!.usesOrthographicProjection = true
        camera.camera!.orthographicScale = viewportSize.height / 2
        camera.camera!.zNear = 1; camera.camera!.zFar = 5000
        camera.simdPosition = SIMD3(0, 0, 2000)
        scene.rootNode.addChildNode(camera)
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light!.type = .ambient
        ambient.light!.intensity = 500; ambient.light!.color = NSColor.white
        scene.rootNode.addChildNode(ambient)
        let key = SCNNode(); key.light = SCNLight(); key.light!.type = .directional
        key.light!.intensity = 1100; key.eulerAngles = SCNVector3(-0.5, -0.6, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode(); fill.light = SCNLight(); fill.light!.type = .directional
        fill.light!.intensity = 260; fill.eulerAngles = SCNVector3(0.2, 1.8, 0)
        scene.rootNode.addChildNode(fill)
        renderer.scene = scene; renderer.pointOfView = camera
        renderer.autoenablesDefaultLighting = false
    }
    func animate(age: Double, phase: Double) {}
    func applyGoldenPalette() {
        // Recolor only the original blue/cyan pigment, retaining the painted shading,
        // cream belly, white fins, red eyes, transparency, and unmodified skinned mesh.
        let palette = """
        #pragma body
        vec3 pigment = _surface.diffuse.rgb;
        float blue = smoothstep(0.025, 0.14, min(pigment.g, pigment.b) - pigment.r);
        float lightness = dot(pigment, vec3(0.2126, 0.7152, 0.0722));
        vec3 gold = vec3(1.0, 0.66, 0.085) * clamp(lightness * 1.75, 0.04, 1.08);
        _surface.diffuse.rgb = mix(pigment, gold, blue);
        """
        character.enumerateChildNodes { node, _ in
            guard let geometry = node.geometry else { return }
            geometry.materials = geometry.materials.map { original in
                let material = original.copy() as! SCNMaterial
                material.shaderModifiers = [.surface: palette]
                return material
            }
        }
    }
    func beginPose() { SCNTransaction.begin(); SCNTransaction.disableActions = true; SCNTransaction.animationDuration = 0 }
    func endPose(_ age: Double) {
        SCNTransaction.commit()
        guard age - lastRenderedAge >= 1.0 / 30 - 0.001 else { return }
        lastRenderedAge = age
        // SK3DNode is not composited by the transparent crop pass on this macOS version.
        // Render the real skinned mesh through Metal, then let SpriteKit apply the shared water mask.
        autoreleasepool {
            let image = renderer.snapshot(atTime: age,
                with: CGSize(width: viewportSize.width * 1.25, height: viewportSize.height * 1.25),
                antialiasingMode: .multisampling2X)
            if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                hitMask = AlphaHitMask(image: cg)
                viewport.texture = SKTexture(cgImage: cg)
                viewport.texture?.filteringMode = .linear
                renderedFrames += 1
                if !renderedVisiblePixels {
                    var pixel = [UInt8](repeating: 0, count: 4)
                    pixel.withUnsafeMutableBytes { bytes in
                        guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1,
                            bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                        context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                    }
                    renderedVisiblePixels = pixel[3] > 1
                }
            }
        }
    }
    func bend(_ name: String, angle: Double, axis: SIMD3<Float>) {
        guard let bone = bones[name], let local = restLocal[name], let world = restWorld[name] else { return }
        let localAxis = simd_normalize(simd_inverse(rotation(world)) * axis)
        bone.simdTransform = local * simd_float4x4(simd_quatf(angle: Float(angle), axis: localAxis))
    }
    func point(_ bone: String) -> CGPoint {
        guard let position = bones[bone]?.simdWorldPosition else { return .zero }
        return CGPoint(x: Double(position.x), y: Double(position.y))
    }
}

@MainActor final class GyaradosRig: ModelRig {
    let spine: BreachSpine
    let lifetime: Double
    let bodyLength: Double
    private let tailMarker = SKNode()
    override var tailContact: SKNode? { tailMarker }
    private var chain: [SCNNode] = []
    private var linkLengths: [Double] = []
    private var originalForward: [String: SIMD3<Float>] = [:]
    private var ordered: [SCNNode] = []
    private var modelScale: Float = 1
    private var side = SIMD3<Float>(1, 0, 0)
    private let frameCenter: CGPoint
    private(set) var jointConnectionError = 0.0
    private(set) var scaleDistortion = 0.0

    init(spine: BreachSpine, source: SCNSceneSource, bodyLength: Double? = nil) {
        self.spine = spine
        self.bodyLength = bodyLength ?? spine.bodyLength
        // Keep the original model proportions; only joint rotations shape the breach.
        let speed = spine.trajectory.velocity(at: spine.trajectory.duration)
        lifetime = spine.trajectory.duration + ((bodyLength ?? spine.bodyLength) + 120) / hypot(speed.dx, speed.dy)
        frameCenter = CGPoint(x: spine.trajectory.startX + spine.trajectory.distance / 2,
                              y: spine.trajectory.startY + spine.trajectory.rise / 2)
        super.init(source: source, viewportSize: CGSize(width: abs(spine.trajectory.distance) + 420,
                                                       height: spine.trajectory.rise + 420))
        root.addChild(tailMarker)
        let names = ["Head", "Neck", "Spine5", "Spine4", "Spine3", "Spine2", "Spine1", "Hips"]
            + (1...9).map { "Tail\($0)" }
        chain = names.compactMap { bones[$0] }
        precondition(chain.count == names.count, "Gyarados skeleton is incomplete")
        let snout = bones["UpperBeak"]!.simdWorldPosition
        var lengths = [Double(simd_distance(snout, chain[0].simdWorldPosition))]
        for i in 1..<chain.count {
            lengths.append(Double(simd_distance(chain[i].simdWorldPosition, chain[i - 1].simdWorldPosition)))
        }
        modelScale = Float(self.bodyLength / lengths.reduce(0, +))
        linkLengths = lengths.map { $0 * Double(modelScale) }
        for (i, bone) in chain.enumerated() {
            // Use the actual outgoing joint axis, not a central tangent that changes
            // the child's attachment point when a curved rest skeleton is straightened.
            let forward: SIMD3<Float>
            if i == 0 { forward = snout - bone.simdWorldPosition }
            else if i < 7 { forward = chain[i - 1].simdWorldPosition - bone.simdWorldPosition }
            else if i < chain.count - 1 { forward = chain[i + 1].simdWorldPosition - bone.simdWorldPosition }
            else { forward = bone.simdWorldPosition - chain[i - 1].simdWorldPosition }
            originalForward[bone.name!] = simd_normalize(forward)
        }
        character.simdScale = SIMD3(repeating: modelScale)
        if let left = restWorld["LEar"], let right = restWorld["REar"] {
            side = simd_normalize(SIMD3(left.columns.3.x - right.columns.3.x,
                                       left.columns.3.y - right.columns.3.y, left.columns.3.z - right.columns.3.z))
        }
        func depth(_ node: SCNNode) -> Int { var result = 0; var p = node.parent; while p != nil { result += 1; p = p?.parent }; return result }
        ordered = chain.sorted { depth($0) < depth($1) }
    }
    override func animate(age: Double, phase: Double) {
        beginPose()
        let distance = spine.headDistance(at: age), origin = spine.position(at: distance)
        let tangent = spine.tangent(at: distance)
        let head = CGPoint(x: origin.x - tangent.dx * linkLengths[0], y: origin.y - tangent.dy * linkLengths[0])
        var positions = [head]
        var sampleDistance = distance - linkLengths[0]
        for i in 1..<chain.count {
            let next = spine.followingJoint(behind: sampleDistance, point: positions.last!, separation: linkLengths[i])
            positions.append(next.position); sampleDistance = next.distance
        }
        let direction: Float = spine.trajectory.distance >= 0 ? 1 : -1
        var desired: [String: simd_float4x4] = [:]
        for (i, bone) in chain.enumerated() {
            let name = bone.name!, p = positions[i]
            let towards: CGPoint
            if i == 0 { towards = origin }
            else if i < 7 { towards = positions[i - 1] }
            else if i < chain.count - 1 { towards = positions[i + 1] }
            else { towards = CGPoint(x: p.x + p.x - positions[i - 1].x, y: p.y + p.y - positions[i - 1].y) }
            let forward = simd_normalize(SIMD3<Float>(Float(towards.x - p.x), Float(towards.y - p.y), 0))
            let hint = SIMD3<Float>(0.18 * direction, 0, -direction)
            let newSide = simd_normalize(hint - forward * simd_dot(hint, forward))
            let oldForward = originalForward[name]!
            let oldSide = simd_normalize(side - oldForward * simd_dot(side, oldForward))
            let oldBasis = simd_float3x3(oldSide, simd_cross(oldForward, oldSide), oldForward)
            let newBasis = simd_float3x3(newSide, simd_cross(forward, newSide), forward)
            let r = newBasis * oldBasis.transpose * rotation(restWorld[name]!)
            let position = SIMD3<Float>(Float(p.x - origin.x) / modelScale, Float(p.y - origin.y) / modelScale, 0)
            desired[name] = matrix(r, position: position)
        }
        for bone in ordered { bone.simdWorldTransform = character.simdWorldTransform * desired[bone.name!]! }
        for bone in chain {
            let basis = rotation(bone.simdWorldTransform)
            for axis in [basis.columns.0, basis.columns.1, basis.columns.2] {
                scaleDistortion = max(scaleDistortion, abs(Double(simd_length(axis) / modelScale) - 1))
            }
        }
        // Child pivots must stay at their bind-pose attachment, including during the apex turn.
        for bone in chain where chain.contains(where: { $0 === bone.parent }) {
            let rest = restLocal[bone.name!]!.columns.3
            let expected = SIMD3(rest.x, rest.y, rest.z)
            jointConnectionError = max(jointConnectionError, Double(simd_distance(bone.simdPosition, expected) * modelScale))
        }
        bend("LowerBeak", angle: sin(age * 4 + phase) * 0.06, axis: SIMD3(1, 0, 0))
        for name in bones.keys where name.contains("FeelerA") {
            bend(name, angle: sin(age * 4 + Double(name.last?.wholeNumberValue ?? 0)) * 0.035, axis: SIMD3(0, 1, 0))
        }
        contact.position = point("UpperBeak")
        tailMarker.position = point("Tail9")
        let center = CGPoint(x: frameCenter.x - origin.x, y: frameCenter.y - origin.y)
        viewport.position = center
        camera.simdPosition = SIMD3(Float(center.x), Float(center.y), 2000)
        endPose(age)
    }
}

@MainActor class SwimmingModelRig: ModelRig {
    let trajectory: JumpTrajectory
    var forwardAxis = SIMD3<Float>(0, 0, 1)
    var sideAxis = SIMD3<Float>(1, 0, 0)
    let facing = SCNNode()
    init(trajectory: JumpTrajectory, size: Double, source: SCNSceneSource) {
        self.trajectory = trajectory
        super.init(source: source, viewportSize: CGSize(width: size * 2.4, height: size * 2.4))
        let box = character.boundingBox
        let maximum = max(box.max.x - box.min.x, box.max.y - box.min.y, box.max.z - box.min.z)
        let center = SIMD3<Float>(Float((box.min.x + box.max.x) / 2), Float((box.min.y + box.max.y) / 2), Float((box.min.z + box.max.z) / 2))
        for child in character.childNodes { child.simdPosition -= center }
        character.simdScale = SIMD3(repeating: Float(size / maximum))
        if let head = restWorld["Head"], let tail = restWorld["Tail1"],
           let left = restWorld["LArm"], let right = restWorld["RArm"] {
            func p(_ m: simd_float4x4) -> SIMD3<Float> { SIMD3(m.columns.3.x,m.columns.3.y,m.columns.3.z) }
            let front = restWorld["Neck1"] ?? head
            forwardAxis = simd_normalize(p(front) - p(tail))
            sideAxis = simd_normalize(p(left) - p(right))
            var up = simd_normalize(simd_cross(forwardAxis, sideAxis))
            let reference = restWorld["Neck1"].map { p(head) - p($0) } ?? SIMD3(0,1,0)
            if simd_dot(up, reference) < 0 { sideAxis = -sideAxis; up = -up }
            forwardAxis = simd_normalize(simd_cross(sideAxis, up))
            let basis = simd_float3x3(sideAxis, up, forwardAxis)
            character.simdOrientation = simd_quatf(basis.transpose)
        }
        character.removeFromParentNode(); facing.addChildNode(character); scene.rootNode.addChildNode(facing)
    }
    func orient(age: Double, yaw: Double, pitch: Double) {
        let direction: Float = trajectory.distance >= 0 ? 1 : -1
        let tilt = simd_quatf(angle: Float(pitch) * direction, axis: SIMD3(0, 0, 1))
        facing.simdOrientation = tilt * simd_quatf(angle: Float(yaw) * direction, axis: SIMD3(0, 1, 0))
    }
}

@MainActor final class LaprasRig: SwimmingModelRig {
    override func animate(age: Double, phase: Double) {
        beginPose()
        let u = min(1, age / trajectory.duration), dive = pow(max(0, (u - 0.45) / 0.55), 1.3)
        orient(age: age, yaw: 1.05, pitch: 0.12 * sin(u * .pi * 2) - 0.16 * dive)
        for (name, sign) in [("LArm",1.0),("RArm",-1.0),("LThigh",1.0),("RThigh",-1.0)] {
            bend(name, angle: sin(age * 7 + phase + (name.contains("Thigh") ? 1.4 : 0)) * 0.43 * sign,
                 axis: forwardAxis)
        }
        for name in ["LForeArm","RForeArm","LLeg","RLeg"] {
            bend(name, angle: sin(age * 7 + phase + 0.8) * 0.18, axis: forwardAxis)
        }
        for (i, name) in ["Neck1","Neck2","Neck3"].enumerated() {
            bend(name, angle: -dive * (0.20 + Double(i) * 0.05) + sin(age * 2 + phase) * 0.025,
                 axis: sideAxis)
        }
        bend("Head", angle: -dive * 0.12, axis: sideAxis)
        bend("Tail1", angle: sin(age * 5 + phase) * 0.12, axis: SIMD3(0, 1, 0))
        contact.position = point("Head")
        endPose(age)
    }
}

@MainActor final class MantineRig: SwimmingModelRig {
    override func animate(age: Double, phase: Double) {
        beginPose()
        let u = min(1, age / trajectory.duration)
        let motor = age * 4 + 5 * min(age, trajectory.duration * 0.22) + 5 * max(0, age - trajectory.duration * 0.8)
        let flap = sin(motor + phase)
        orient(age: age, yaw: 0.5, pitch: 0.13 * sin(u * .pi * 2))
        for (side, sign) in [("L",1.0),("R",-1.0)] {
            bend(side + "Shoulder", angle: flap * 0.25 * sign, axis: SIMD3(0, 0, 1))
            bend(side + "Arm", angle: flap * 0.28 * sign, axis: SIMD3(0, 0, 1))
            bend(side + "ForeArm", angle: sin(motor + phase - 0.6) * 0.22 * sign, axis: SIMD3(0, 0, 1))
            bend(side + "Hand", angle: sin(motor + phase - 1) * 0.16 * sign, axis: SIMD3(0, 0, 1))
        }
        for i in 1...8 { bend("Tail\(i)", angle: sin(age * 6 + phase - Double(i) * 0.5) * 0.065, axis: SIMD3(0, 1, 0)) }
        for side in ["L","R"] { bend(side + "Feeler1", angle: sin(age * 4 + phase) * 0.08, axis: SIMD3(1, 0, 0)) }
        contact.position = point("Head")
        endPose(age)
    }
}
