import SceneKit
import UIKit

// MARK: - Archetypes & Muscle Zones

enum Exercise3DArchetype: String, CaseIterable, Sendable {
    case benchPress, inclinePress, squat, deadlift, barbellRow
    case overheadPress, pullUp, curl, pushUp, plank
    case lunge, lateralRaise, cablePushdown

    private static let matchRules: [(keywords: [String], archetype: Exercise3DArchetype)] = [
        (["incline press", "incline dumbbell", "incline bench", "incline fly"], .inclinePress),
        (["bench", "chest", "fly", "crossover"], .benchPress),
        (["push up", "pushup", "dip"], .pushUp),
        (["plank", "crunch", "dead bug", "bird dog", "pallof", "wood chop"], .plank),
        (["pull up", "pullup", "chin up", "chinup", "pulldown", "hanging"], .pullUp),
        (["tricep", "pushdown", "skullcrusher"], .cablePushdown),
        (["lateral raise", "side raise", "front raise"], .lateralRaise),
        (["overhead", "military", "shoulder press", "front press", "thruster", "clean and press"], .overheadPress),
        (["row", "face pull", "rear delt", "pull apart", "pullapart"], .barbellRow),
        (["deadlift", "rdl", "hip thrust", "glute bridge", "swing", "leg curl"], .deadlift),
        (["lunge", "split squat", "step up", "farmer", "running"], .lunge),
        (["curl"], .curl),
        (["squat", "leg press", "leg extension", "calf"], .squat)
    ]

    static func from(exerciseName: String) -> Exercise3DArchetype {
        let name = exerciseName
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
        if name.contains("incline") && (name.contains("press") || name.contains("fly")) {
            return .inclinePress
        }
        for rule in matchRules where rule.keywords.contains(where: { name.contains($0) }) {
            return rule.archetype
        }
        return .squat
    }

    var activeMuscles: Set<Exercise3DMuscleZone> {
        switch self {
        case .benchPress: return [.chest, .triceps, .shoulders]
        case .inclinePress: return [.chest, .shoulders, .triceps]
        case .squat, .lunge: return [.quads, .glutes, .hamstrings]
        case .deadlift: return [.hamstrings, .glutes, .back]
        case .barbellRow, .pullUp: return [.back, .biceps]
        case .overheadPress: return [.shoulders, .triceps]
        case .curl: return [.biceps]
        case .pushUp: return [.chest, .triceps, .core]
        case .plank: return [.core, .shoulders]
        case .lateralRaise: return [.shoulders]
        case .cablePushdown: return [.triceps]
        }
    }

    var cycleDuration: Double {
        switch self {
        case .deadlift, .squat: return 3.0
        case .benchPress, .inclinePress, .pullUp, .lunge: return 2.8
        case .barbellRow, .overheadPress, .pushUp: return 2.6
        case .curl, .lateralRaise, .cablePushdown: return 2.4
        case .plank: return 3.2
        }
    }

    var staticPosePhase: Float {
        switch self {
        case .benchPress, .inclinePress, .pushUp: return 0.72
        case .squat, .lunge: return 0.85
        case .deadlift: return 0.45
        case .plank: return 0.50
        default: return 0.90
        }
    }

    var cameraFraming: Exercise3DCameraFraming {
        switch self {
        case .benchPress:
            return Exercise3DCameraFraming(position: vec(1.88, 1.38, 1.54), target: vec(0, 0.70, -0.06))
        case .inclinePress:
            return Exercise3DCameraFraming(position: vec(2.05, 1.42, 1.72), target: vec(0, 0.80, -0.02))
        case .pullUp:
            return Exercise3DCameraFraming(position: vec(2.15, 1.56, 2.50), target: vec(0, 1.44, 0))
        case .pushUp, .plank:
            return Exercise3DCameraFraming(position: vec(1.88, 0.82, 1.42), target: vec(0, 0.34, 0))
        case .cablePushdown:
            return Exercise3DCameraFraming(position: vec(2.05, 1.36, 2.15), target: vec(0, 1.06, 0.22))
        default:
            return Exercise3DCameraFraming(position: vec(1.92, 1.34, 2.38), target: vec(0, 0.94, 0))
        }
    }

    func equipmentStyle(for exerciseName: String) -> Exercise3DEquipmentStyle {
        let lower = exerciseName.lowercased()
        let wantsDB = ["dumbbell", "hammer", "goblet", "kettlebell", "farmer"].contains { lower.contains($0) }
        let wantsBW = ["bodyweight", "air squat", "running", "calf"].contains { lower.contains($0) }

        switch self {
        case .benchPress: return (wantsDB || lower.contains("fly")) ? .dumbbellFlatBench : .barbellFlatBench
        case .inclinePress: return lower.contains("barbell") ? .barbellInclineBench : .dumbbellInclineBench
        case .squat: return wantsBW ? .bodyweight : (wantsDB ? .dumbbells : .barbell)
        case .deadlift, .barbellRow, .overheadPress, .curl: return wantsDB ? .dumbbells : .barbell
        case .pullUp: return .pullUpBar
        case .pushUp, .plank: return .bodyweight
        case .lunge: return wantsDB ? .dumbbells : .bodyweight
        case .lateralRaise: return .dumbbells
        case .cablePushdown: return wantsDB ? .dumbbells : .cableStack
        }
    }
}

enum Exercise3DMuscleZone: Hashable, Sendable {
    case chest, shoulders, back, biceps, triceps, core, quads, hamstrings, glutes, calves
}

enum Exercise3DEquipmentStyle: Equatable, Sendable {
    case barbell, dumbbells, barbellFlatBench, dumbbellFlatBench
    case barbellInclineBench, dumbbellInclineBench, pullUpBar, cableStack, bodyweight
}

struct Exercise3DCameraFraming {
    let position, target: SCNVector3
}

struct Exercise3DSceneRig {
    let scene: SCNScene
    let rig: Exercise3DRigNodes
    let archetype: Exercise3DArchetype
    let equipment: Exercise3DEquipmentStyle
}

struct Exercise3DStudioLights {
    let key, rim, ambient: SCNNode
}

// MARK: - Anatomical Rig Container

struct Exercise3DLimbSide {
    let shoulder, upperArm, elbow, forearm, hand: SCNNode
    let hip, thigh, knee, shin, foot: SCNNode
}

private struct Exercise3DLegNodes {
    let hip, thigh, knee, shin, foot: SCNNode
}

final class Exercise3DRigNodes {
    let rigRoot = SCNNode(), pelvis = SCNNode(), spineLower = SCNNode()
    let spineUpper = SCNNode(), neck = SCNNode(), head = SCNNode()
    let left: Exercise3DLimbSide, right: Exercise3DLimbSide
    let equipmentRoot = SCNNode()
    var barbellNode: SCNNode?, cableLineNode: SCNNode?, cableHandleNode: SCNNode?, cableStackWeightNode: SCNNode?
    var pullUpBarY: Float = 2.34
    let activeMuscleMaterial: SCNMaterial, stageFloorMaterial: SCNMaterial
    let lights: Exercise3DStudioLights, cameraNode: SCNNode

    init(
        left: Exercise3DLimbSide,
        right: Exercise3DLimbSide,
        activeMuscleMaterial: SCNMaterial,
        stageFloorMaterial: SCNMaterial,
        lights: Exercise3DStudioLights,
        cameraNode: SCNNode
    ) {
        self.left = left
        self.right = right
        self.activeMuscleMaterial = activeMuscleMaterial
        self.stageFloorMaterial = stageFloorMaterial
        self.lights = lights
        self.cameraNode = cameraNode
    }
}

// MARK: - PBR Materials & Geometry Helpers

private func vec(_ xPos: Float, _ yPos: Float, _ zPos: Float) -> SCNVector3 { SCNVector3(xPos, yPos, zPos) }
private func lerp3D(_ start: Float, _ end: Float, _ progress: Float) -> Float { start + (end - start) * progress }
private func box(_ width: CGFloat, _ height: CGFloat, _ length: CGFloat, _ radius: CGFloat) -> SCNBox {
    SCNBox(width: width, height: height, length: length, chamferRadius: radius)
}
private func cap(_ radius: CGFloat, _ height: CGFloat) -> SCNCapsule { SCNCapsule(capRadius: radius, height: height) }
private func cyl(_ radius: CGFloat, _ height: CGFloat) -> SCNCylinder { SCNCylinder(radius: radius, height: height) }

private extension SCNNode {
    @discardableResult
    func addMesh(
        _ geometry: SCNGeometry,
        _ material: SCNMaterial,
        at position: SCNVector3 = SCNVector3Zero,
        euler: SCNVector3 = SCNVector3Zero,
        scale: SCNVector3 = SCNVector3(1, 1, 1)
    ) -> SCNNode {
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.position = position
        node.eulerAngles = euler
        node.scale = scale
        addChildNode(node)
        return node
    }
}

private func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
    UIColor(red: red, green: green, blue: blue, alpha: 1.0)
}

enum Exercise3DMaterials {
    static let brandYellow = rgb(1.0, 0.839, 0.039)

    static func pbr(_ color: UIColor, _ roughness: Double, _ metalness: Double, glow: UIColor? = nil) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = color
        mat.roughness.contents = NSNumber(value: roughness)
        mat.metalness.contents = NSNumber(value: metalness)
        if let glow { mat.emission.contents = glow }
        return mat
    }

    static func athleteBody() -> SCNMaterial { pbr(rgb(0.145, 0.155, 0.180), 0.68, 0.02) }
    static func athleteTrim() -> SCNMaterial { pbr(rgb(0.085, 0.090, 0.105), 0.56, 0.06) }
    static func activeMuscle() -> SCNMaterial {
        pbr(brandYellow, 0.46, 0.04, glow: brandYellow.withAlphaComponent(0.16))
    }
    static func chrome() -> SCNMaterial { pbr(rgb(0.76, 0.79, 0.84), 0.20, 0.90) }
    static func matteSteel() -> SCNMaterial { pbr(rgb(0.10, 0.11, 0.13), 0.38, 0.68) }
    static func bumperRubber() -> SCNMaterial { pbr(rgb(0.075, 0.080, 0.095), 0.82, 0.03) }
    static func benchLeather() -> SCNMaterial { pbr(rgb(0.11, 0.12, 0.14), 0.68, 0.04) }
    static func yellowAccent() -> SCNMaterial {
        pbr(brandYellow, 0.38, 0.20, glow: brandYellow.withAlphaComponent(0.10))
    }
    static func studioFloor(isDark: Bool) -> SCNMaterial { pbr(floorColor(isDark: isDark), 0.94, 0.02) }
    static func floorColor(isDark: Bool) -> UIColor { isDark ? rgb(0.022, 0.024, 0.030) : rgb(0.915, 0.908, 0.890) }
    static func stageBackgroundColor(isDark: Bool) -> UIColor {
        isDark ? rgb(0.032, 0.034, 0.040) : rgb(0.952, 0.946, 0.928)
    }
}

// MARK: - Studio Lighting & Stage Builder

private enum Exercise3DStudioBuilder {
    static func buildLights(isDark: Bool) -> Exercise3DStudioLights {
        let key = SCNLight()
        key.type = .spot
        key.color = UIColor(red: 1.0, green: 0.985, blue: 0.96, alpha: 1.0)
        key.intensity = isDark ? 820 : 940
        key.spotInnerAngle = 28
        key.spotOuterAngle = 68
        key.castsShadow = true
        key.shadowRadius = 4.0
        key.shadowSampleCount = 8
        key.shadowColor = UIColor.black.withAlphaComponent(0.42)
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = vec(2.4, 3.8, 2.8)
        keyNode.look(at: vec(0, 0.85, 0))

        let rim = SCNLight()
        rim.type = .directional
        rim.color = UIColor(red: 0.78, green: 0.86, blue: 1.0, alpha: 1.0)
        rim.intensity = isDark ? 480 : 380
        let rimNode = SCNNode()
        rimNode.light = rim
        rimNode.position = vec(-2.4, 2.6, -2.8)
        rimNode.look(at: vec(0, 1.0, 0))

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor.white
        ambient.intensity = isDark ? 165 : 440
        let ambientNode = SCNNode()
        ambientNode.light = ambient

        return Exercise3DStudioLights(key: keyNode, rim: rimNode, ambient: ambientNode)
    }

    static func buildCamera(framing: Exercise3DCameraFraming) -> SCNNode {
        let camera = SCNCamera()
        camera.fieldOfView = 38
        camera.zNear = 0.08
        camera.zFar = 35
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = framing.position
        cameraNode.look(at: framing.target)
        return cameraNode
    }

    static func buildStage(in scene: SCNScene, floorMaterial: SCNMaterial, isDark: Bool) {
        let floor = SCNFloor()
        floor.reflectivity = isDark ? 0.025 : 0.015
        floor.materials = [floorMaterial]
        scene.rootNode.addChildNode(SCNNode(geometry: floor))
        scene.fogStartDistance = 3.2
        scene.fogEndDistance = 6.8
        scene.fogColor = Exercise3DMaterials.stageBackgroundColor(isDark: isDark)
        let ring = scene.rootNode.addMesh(
            SCNTorus(ringRadius: 0.92, pipeRadius: 0.005),
            Exercise3DMaterials.yellowAccent(),
            at: vec(0, 0.004, 0)
        )
        ring.opacity = isDark ? 0.28 : 0.42
    }
}

// MARK: - Scene & Athlete Builder

enum Exercise3DRigBuilder {
    static let footHeight: Float = 0.082, shinLength: Float = 0.415, thighLength: Float = 0.430
    static let hipOffsetX: Float = 0.106, hipOffsetY: Float = -0.020
    static let spineLowerLength: Float = 0.205, spineUpperLength: Float = 0.305
    static let shoulderOffsetX: Float = 0.212, shoulderOffsetY: Float = 0.255
    static let upperArmLength: Float = 0.285, forearmLength: Float = 0.260

    static func makeScene(exerciseName: String, isDark: Bool) -> Exercise3DSceneRig {
        let archetype = Exercise3DArchetype.from(exerciseName: exerciseName)
        let equipment = archetype.equipmentStyle(for: exerciseName)
        let activeZones = archetype.activeMuscles

        let scene = SCNScene()
        scene.background.contents = Exercise3DMaterials.stageBackgroundColor(isDark: isDark)

        let bodyMat = Exercise3DMaterials.athleteBody()
        let trimMat = Exercise3DMaterials.athleteTrim()
        let activeMat = Exercise3DMaterials.activeMuscle()
        let yellowMat = Exercise3DMaterials.yellowAccent()
        let floorMat = Exercise3DMaterials.studioFloor(isDark: isDark)

        let matFor: (Exercise3DMuscleZone) -> SCNMaterial = { activeZones.contains($0) ? activeMat : bodyMat }
        let leftSide = buildLimbSide(side: 1, body: bodyMat, trim: trimMat, yellow: yellowMat, matFor: matFor)
        let rightSide = buildLimbSide(side: -1, body: bodyMat, trim: trimMat, yellow: yellowMat, matFor: matFor)
        let lights = Exercise3DStudioBuilder.buildLights(isDark: isDark)
        let cameraNode = Exercise3DStudioBuilder.buildCamera(framing: archetype.cameraFraming)

        let rig = Exercise3DRigNodes(
            left: leftSide, right: rightSide, activeMuscleMaterial: activeMat,
            stageFloorMaterial: floorMat, lights: lights, cameraNode: cameraNode
        )

        assembleHierarchy(rig: rig, body: bodyMat, trim: trimMat, matFor: matFor)
        Exercise3DStudioBuilder.buildStage(in: scene, floorMaterial: floorMat, isDark: isDark)
        Exercise3DEquipmentBuilder.build(style: equipment, rig: rig)

        for node in [rig.rigRoot, rig.equipmentRoot, lights.key, lights.rim, lights.ambient, cameraNode] {
            scene.rootNode.addChildNode(node)
        }
        return Exercise3DSceneRig(scene: scene, rig: rig, archetype: archetype, equipment: equipment)
    }

    static func updateLighting(for rig: Exercise3DRigNodes, scene: SCNScene, isDark: Bool) {
        let background = Exercise3DMaterials.stageBackgroundColor(isDark: isDark)
        scene.background.contents = background
        scene.fogColor = background
        rig.stageFloorMaterial.diffuse.contents = Exercise3DMaterials.floorColor(isDark: isDark)
        rig.lights.ambient.light?.intensity = isDark ? 165 : 440
        rig.lights.key.light?.intensity = isDark ? 820 : 940
        rig.lights.rim.light?.intensity = isDark ? 480 : 380
    }

    private static func assembleHierarchy(
        rig: Exercise3DRigNodes,
        body: SCNMaterial,
        trim: SCNMaterial,
        matFor: (Exercise3DMuscleZone) -> SCNMaterial
    ) {
        rig.rigRoot.addChildNode(rig.pelvis)
        buildTorsoBase(rig: rig, body: body, trim: trim, matFor: matFor)
        buildTorsoMuscles(rig: rig, matFor: matFor)

        rig.neck.position = vec(0, spineUpperLength, 0)
        rig.spineUpper.addChildNode(rig.neck)
        rig.neck.addMesh(SCNCylinder(radius: 0.052, height: 0.095), body, at: vec(0, 0.045, 0))

        rig.head.position = vec(0, 0.085, 0)
        rig.neck.addChildNode(rig.head)
        rig.head.addMesh(SCNSphere(radius: 0.098), body, at: vec(0, 0.098, 0.006), scale: vec(0.86, 1.08, 0.98))
        rig.head.addMesh(SCNSphere(radius: 0.072), body, at: vec(0, 0.042, 0.028), scale: vec(0.92, 0.72, 0.96))

        rig.left.shoulder.position = vec(shoulderOffsetX, shoulderOffsetY, 0)
        rig.right.shoulder.position = vec(-shoulderOffsetX, shoulderOffsetY, 0)
        rig.spineUpper.addChildNode(rig.left.shoulder)
        rig.spineUpper.addChildNode(rig.right.shoulder)

        rig.left.hip.position = vec(hipOffsetX, hipOffsetY, 0)
        rig.right.hip.position = vec(-hipOffsetX, hipOffsetY, 0)
        rig.pelvis.addChildNode(rig.left.hip)
        rig.pelvis.addChildNode(rig.right.hip)
    }

    private static func buildTorsoBase(
        rig: Exercise3DRigNodes,
        body: SCNMaterial,
        trim: SCNMaterial,
        matFor: (Exercise3DMuscleZone) -> SCNMaterial
    ) {
        rig.pelvis.addMesh(box(0.275, 0.135, 0.185, 0.062), trim)
        rig.pelvis.addMesh(cyl(0.125, 0.032), body, at: vec(0, 0.060, 0), scale: vec(1.12, 1, 0.78))
        rig.spineLower.position = vec(0, 0.065, 0)
        rig.pelvis.addChildNode(rig.spineLower)
        rig.spineLower.addMesh(
            cyl(0.122, CGFloat(spineLowerLength + 0.03)), body,
            at: vec(0, spineLowerLength * 0.5, 0), scale: vec(1.08, 1, 0.76)
        )
        let abPos = vec(0, spineLowerLength * 0.52, 0.072)
        rig.spineLower.addMesh(box(0.155, 0.165, 0.055, 0.024), matFor(.core), at: abPos)

        rig.spineUpper.position = vec(0, spineLowerLength, 0)
        rig.spineLower.addChildNode(rig.spineUpper)
        rig.spineUpper.addMesh(
            box(0.345, CGFloat(spineUpperLength), 0.205, 0.078), body, at: vec(0, spineUpperLength * 0.52, 0)
        )
        rig.spineUpper.addMesh(cap(0.064, 0.275), matFor(.back), at: vec(0, 0.268, -0.048), euler: vec(0, 0, .pi / 2))
    }

    private static func buildTorsoMuscles(rig: Exercise3DRigNodes, matFor: (Exercise3DMuscleZone) -> SCNMaterial) {
        for side: Float in [-1, 1] {
            rig.pelvis.addMesh(
                SCNSphere(radius: 0.088), matFor(.glutes),
                at: vec(side * 0.072, -0.024, -0.056), scale: vec(0.95, 1.04, 0.86)
            )
            rig.spineLower.addMesh(
                cap(0.038, 0.16), matFor(.core),
                at: vec(side * 0.105, spineLowerLength * 0.50, 0.032), euler: vec(0, 0, -side * 0.10)
            )
            rig.spineUpper.addMesh(
                box(0.145, 0.118, 0.068, 0.032), matFor(.chest),
                at: vec(side * 0.082, 0.200, 0.084), euler: vec(0, side * 0.14, 0)
            )
            rig.spineUpper.addMesh(
                cap(0.056, 0.220), matFor(.back),
                at: vec(side * 0.128, 0.155, -0.058), euler: vec(0, 0, -side * 0.24), scale: vec(1.12, 1, 0.72)
            )
        }
    }

    private static func buildLimbSide(
        side: Float,
        body: SCNMaterial,
        trim: SCNMaterial,
        yellow: SCNMaterial,
        matFor: (Exercise3DMuscleZone) -> SCNMaterial
    ) -> Exercise3DLimbSide {
        let shoulder = SCNNode()
        shoulder.addMesh(
            SCNSphere(radius: 0.068), matFor(.shoulders), at: vec(side * 0.012, -0.010, 0), scale: vec(1.04, 1.12, 1)
        )
        let upperArm = SCNNode()
        shoulder.addChildNode(upperArm)
        upperArm.addMesh(cap(0.047, CGFloat(upperArmLength)), body, at: vec(0, -upperArmLength * 0.5, 0))
        upperArm.addMesh(cap(0.036, 0.175), matFor(.biceps), at: vec(0, -upperArmLength * 0.50, 0.025))
        upperArm.addMesh(cap(0.035, 0.175), matFor(.triceps), at: vec(0, -upperArmLength * 0.46, -0.024))

        let elbow = SCNNode()
        elbow.position = vec(0, -upperArmLength, 0)
        upperArm.addChildNode(elbow)
        elbow.addMesh(SCNSphere(radius: 0.042), trim)

        let forearm = SCNNode()
        elbow.addChildNode(forearm)
        forearm.addMesh(cap(0.040, CGFloat(forearmLength)), body, at: vec(0, -forearmLength * 0.5, 0))

        let hand = SCNNode()
        hand.position = vec(0, -forearmLength, 0)
        forearm.addChildNode(hand)
        hand.addMesh(box(0.068, 0.082, 0.066, 0.026), trim, at: vec(0, -0.022, 0.008))

        let leg = buildLegNodes(body: body, trim: trim, yellow: yellow, matFor: matFor)
        return Exercise3DLimbSide(
            shoulder: shoulder, upperArm: upperArm, elbow: elbow, forearm: forearm, hand: hand,
            hip: leg.hip, thigh: leg.thigh, knee: leg.knee, shin: leg.shin, foot: leg.foot
        )
    }

    private static func buildLegNodes(
        body: SCNMaterial,
        trim: SCNMaterial,
        yellow: SCNMaterial,
        matFor: (Exercise3DMuscleZone) -> SCNMaterial
    ) -> Exercise3DLegNodes {
        let hip = SCNNode()
        let thigh = SCNNode()
        hip.addChildNode(thigh)
        thigh.addMesh(cap(0.072, CGFloat(thighLength + 0.02)), body, at: vec(0, -thighLength * 0.5, 0))
        thigh.addMesh(cap(0.056, 0.270), matFor(.quads), at: vec(0, -thighLength * 0.48, 0.034))
        thigh.addMesh(cap(0.050, 0.255), matFor(.hamstrings), at: vec(0, -thighLength * 0.48, -0.032))

        let knee = SCNNode()
        knee.position = vec(0, -thighLength, 0)
        thigh.addChildNode(knee)
        knee.addMesh(SCNSphere(radius: 0.056), trim)

        let shin = SCNNode()
        knee.addChildNode(shin)
        shin.addMesh(cap(0.048, CGFloat(shinLength)), body, at: vec(0, -shinLength * 0.5, 0))
        shin.addMesh(
            SCNSphere(radius: 0.056), matFor(.calves),
            at: vec(0, -shinLength * 0.34, -0.028), scale: vec(0.92, 1.85, 0.88)
        )

        let foot = SCNNode()
        foot.position = vec(0, -shinLength, 0)
        shin.addChildNode(foot)
        foot.addMesh(box(0.098, 0.068, 0.235, 0.026), trim, at: vec(0, -0.042, 0.055))
        foot.addMesh(box(0.104, 0.016, 0.244, 0.006), yellow, at: vec(0, -0.074, 0.056))
        return Exercise3DLegNodes(hip: hip, thigh: thigh, knee: knee, shin: shin, foot: foot)
    }
}

// MARK: - Procedural 3D Gym Equipment

private struct BumperPlateSpec {
    let offset: Float
    let radius, width: CGFloat
}

enum Exercise3DEquipmentBuilder {
    static func build(style: Exercise3DEquipmentStyle, rig: Exercise3DRigNodes) {
        switch style {
        case .barbell: attachBarbell(plateRadius: 0.215, to: rig)
        case .dumbbells: attachDumbbells(to: rig)
        case .barbellFlatBench:
            rig.equipmentRoot.addChildNode(makeBench(incline: false))
            attachBarbell(plateRadius: 0.205, to: rig)
        case .dumbbellFlatBench:
            rig.equipmentRoot.addChildNode(makeBench(incline: false))
            attachDumbbells(to: rig)
        case .barbellInclineBench:
            rig.equipmentRoot.addChildNode(makeBench(incline: true))
            attachBarbell(plateRadius: 0.190, to: rig)
        case .dumbbellInclineBench:
            rig.equipmentRoot.addChildNode(makeBench(incline: true))
            attachDumbbells(to: rig)
        case .pullUpBar: rig.equipmentRoot.addChildNode(makePullUpRig(barHeight: rig.pullUpBarY))
        case .cableStack: buildCableStackRig(rig: rig)
        case .bodyweight: break
        }
    }

    private static func attachBarbell(plateRadius: CGFloat, to rig: Exercise3DRigNodes) {
        let bar = makeBarbell(plateRadius: plateRadius)
        rig.equipmentRoot.addChildNode(bar)
        rig.barbellNode = bar
    }

    private static func makeBarbell(plateRadius: CGFloat) -> SCNNode {
        let root = SCNNode()
        let chrome = Exercise3DMaterials.chrome()
        let rubber = Exercise3DMaterials.bumperRubber()
        let yellow = Exercise3DMaterials.yellowAccent()
        let knurl = Exercise3DMaterials.matteSteel()
        let horiz = vec(0, 0, .pi / 2)

        root.addMesh(SCNCylinder(radius: 0.015, height: 1.98), chrome, euler: horiz)
        let specs = [
            BumperPlateSpec(offset: 0.71, radius: plateRadius, width: 0.056),
            BumperPlateSpec(offset: 0.79, radius: plateRadius * 0.84, width: 0.042)
        ]
        for side: Float in [-1, 1] {
            root.addMesh(SCNCylinder(radius: 0.0165, height: 0.28), knurl, at: vec(side * 0.36, 0, 0), euler: horiz)
            for spec in specs {
                root.addMesh(
                    SCNCylinder(radius: spec.radius, height: spec.width), rubber,
                    at: vec(side * spec.offset, 0, 0), euler: horiz
                )
                root.addMesh(
                    SCNTorus(ringRadius: spec.radius - 0.012, pipeRadius: 0.008), yellow,
                    at: vec(side * (spec.offset + Float(spec.width) * 0.5), 0, 0), euler: horiz
                )
            }
            root.addMesh(SCNCylinder(radius: 0.032, height: 0.036), chrome, at: vec(side * 0.85, 0, 0), euler: horiz)
        }
        return root
    }

    private static func attachDumbbells(to rig: Exercise3DRigNodes) {
        for hand in [rig.left.hand, rig.right.hand] {
            let dumbbell = makeDumbbell()
            dumbbell.position = vec(0, -0.032, 0.012)
            hand.addChildNode(dumbbell)
        }
    }

    private static func makeDumbbell() -> SCNNode {
        let node = SCNNode()
        let horiz = vec(0, 0, .pi / 2)
        node.addMesh(SCNCylinder(radius: 0.016, height: 0.145), Exercise3DMaterials.chrome(), euler: horiz)
        for side: Float in [-1, 1] {
            node.addMesh(
                SCNCylinder(radius: 0.068, height: 0.056), Exercise3DMaterials.bumperRubber(),
                at: vec(side * 0.095, 0, 0), euler: horiz
            )
            node.addMesh(
                SCNTorus(ringRadius: 0.056, pipeRadius: 0.005), Exercise3DMaterials.yellowAccent(),
                at: vec(side * 0.122, 0, 0), euler: horiz
            )
        }
        return node
    }

    private static func makeBench(incline: Bool) -> SCNNode {
        let bench = SCNNode()
        let steel = Exercise3DMaterials.matteSteel()
        let leather = Exercise3DMaterials.benchLeather()
        let yellow = Exercise3DMaterials.yellowAccent()

        bench.addMesh(box(0.075, 0.065, 1.12, 0.012), steel, at: vec(0, 0.34, -0.08))
        for zPos: Float in [-0.56, 0.42] {
            bench.addMesh(box(0.065, 0.34, 0.065, 0.010), steel, at: vec(0, 0.17, zPos))
            bench.addMesh(box(0.46, 0.042, 0.068, 0.010), steel, at: vec(0, 0.021, zPos))
        }
        if incline {
            bench.addMesh(box(0.30, 0.065, 0.36, 0.020), leather, at: vec(0, 0.405, 0.14), euler: vec(0.16, 0, 0))
            bench.addMesh(box(0.30, 0.068, 0.80, 0.020), leather, at: vec(0, 0.68, -0.26), euler: vec(0.72, 0, 0))
        } else {
            bench.addMesh(box(0.31, 0.072, 1.18, 0.022), leather, at: vec(0, 0.405, -0.10))
            bench.addMesh(box(0.318, 0.012, 1.14, 0.004), yellow, at: vec(0, 0.368, -0.10))
        }
        return bench
    }

    private static func makePullUpRig(barHeight: Float) -> SCNNode {
        let frame = SCNNode()
        let steel = Exercise3DMaterials.matteSteel()
        for side: Float in [-1, 1] {
            frame.addMesh(
                box(0.068, CGFloat(barHeight + 0.08), 0.068, 0.008), steel,
                at: vec(side * 0.64, (barHeight + 0.08) * 0.5, -0.04)
            )
            frame.addMesh(box(0.14, 0.04, 0.78, 0.008), steel, at: vec(side * 0.64, 0.02, -0.04))
        }
        frame.addMesh(
            SCNCylinder(radius: 0.018, height: 1.32), Exercise3DMaterials.chrome(),
            at: vec(0, barHeight, 0.02), euler: vec(0, 0, .pi / 2)
        )
        frame.addMesh(
            box(1.24, 0.022, 0.022, 0.005), Exercise3DMaterials.yellowAccent(), at: vec(0, barHeight + 0.07, -0.04)
        )
        return frame
    }

    private static func buildCableStackRig(rig: Exercise3DRigNodes) {
        let tower = SCNNode()
        let steel = Exercise3DMaterials.matteSteel()
        let chrome = Exercise3DMaterials.chrome()
        let towerZ: Float = 0.76

        for side: Float in [-1, 1] {
            tower.addMesh(SCNCylinder(radius: 0.014, height: 2.18), chrome, at: vec(side * 0.18, 1.09, towerZ))
        }
        tower.addMesh(box(0.48, 0.08, 0.56, 0.012), steel, at: vec(0, 2.18, towerZ - 0.18))
        tower.addMesh(
            SCNCylinder(radius: 0.052, height: 0.024), Exercise3DMaterials.yellowAccent(),
            at: vec(0, 2.12, 0.34), euler: vec(0, 0, .pi / 2)
        )
        rig.cableStackWeightNode = tower.addMesh(box(0.34, 0.42, 0.16, 0.014), steel, at: vec(0, 0.32, towerZ))
        rig.cableHandleNode = rig.equipmentRoot.addMesh(
            SCNCylinder(radius: 0.015, height: 0.46), chrome, euler: vec(0, 0, .pi / 2)
        )
        rig.cableLineNode = rig.equipmentRoot.addMesh(SCNCylinder(radius: 0.004, height: 1.0), chrome)
        rig.equipmentRoot.addChildNode(tower)
    }
}

// MARK: - Biomechanical Rep-Cycle Pose Solver

enum Exercise3DPoseSolver {
    /// Smooth eccentric -> pause -> concentric -> lockout rep curve returning phase in [0, 1].
    static func repPhase(elapsed: Double, cycleDuration: Double) -> Float {
        let wrapped = elapsed.truncatingRemainder(dividingBy: cycleDuration)
        let cycleProgress = ((wrapped + cycleDuration).truncatingRemainder(dividingBy: cycleDuration)) / cycleDuration

        if cycleProgress < 0.42 { return Float(smoothStep(cycleProgress / 0.42)) }
        if cycleProgress < 0.54 { return 1.0 }
        if cycleProgress < 0.88 { return Float(1.0 - easeOutCubic((cycleProgress - 0.54) / 0.34)) }
        return 0.0
    }

    static func apply(
        archetype: Exercise3DArchetype,
        equipment: Exercise3DEquipmentStyle,
        phase: Float,
        to rig: Exercise3DRigNodes
    ) {
        resetJoints(rig)
        let glowIntensity = 0.10 + 0.24 * CGFloat(phase)
        rig.activeMuscleMaterial.emission.contents = Exercise3DMaterials.brandYellow.withAlphaComponent(glowIntensity)

        switch archetype {
        case .benchPress, .inclinePress, .overheadPress, .barbellRow, .pullUp, .curl, .lateralRaise, .cablePushdown:
            Exercise3DUpperBodyPoses.apply(archetype: archetype, phase: phase, to: rig)
        case .squat, .deadlift, .pushUp, .plank, .lunge:
            Exercise3DLowerBodyPoses.apply(archetype: archetype, equipment: equipment, phase: phase, to: rig)
        }
        syncEquipmentToHands(archetype: archetype, rig: rig, phase: phase)
    }

    static func setStandingLegs(_ rig: Exercise3DRigNodes, ankleAlpha: Float, thighBeta: Float) {
        let hipY = Exercise3DRigBuilder.footHeight
            + Exercise3DRigBuilder.shinLength * cos(ankleAlpha)
            + Exercise3DRigBuilder.thighLength * cos(thighBeta)
        let hipZ = Exercise3DRigBuilder.shinLength * sin(ankleAlpha)
            - Exercise3DRigBuilder.thighLength * sin(thighBeta)
        rig.pelvis.position = vec(0, hipY - Exercise3DRigBuilder.hipOffsetY, hipZ)

        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.hip.eulerAngles = vec(-thighBeta, 0, side * 0.05)
            limb.knee.eulerAngles = vec(thighBeta + ankleAlpha, 0, 0)
            limb.foot.eulerAngles = vec(-ankleAlpha, 0, -side * 0.05)
        }
    }

    private static func resetJoints(_ rig: Exercise3DRigNodes) {
        rig.pelvis.position = vec(0, 0.945, 0)
        for node in [rig.pelvis, rig.spineLower, rig.spineUpper, rig.neck, rig.head] {
            node.eulerAngles = SCNVector3Zero
        }
        for limb in [rig.left, rig.right] {
            for node in [limb.shoulder, limb.upperArm, limb.elbow, limb.forearm, limb.hand,
                         limb.hip, limb.thigh, limb.knee, limb.shin, limb.foot] {
                node.eulerAngles = SCNVector3Zero
            }
        }
    }

    private static func syncEquipmentToHands(archetype: Exercise3DArchetype, rig: Exercise3DRigNodes, phase: Float) {
        let leftHand = rig.left.hand.convertPosition(vec(0, -0.024, 0.014), to: rig.rigRoot)
        let rightHand = rig.right.hand.convertPosition(vec(0, -0.024, 0.014), to: rig.rigRoot)
        let mid = vec(
            (leftHand.x + rightHand.x) * 0.5, (leftHand.y + rightHand.y) * 0.5, (leftHand.z + rightHand.z) * 0.5
        )

        if let bar = rig.barbellNode {
            bar.position = archetype == .squat
                ? rig.spineUpper.convertPosition(vec(0, 0.275, -0.075), to: rig.rigRoot)
                : mid
        }
        if let handle = rig.cableHandleNode, let cable = rig.cableLineNode {
            handle.position = mid
            let pulley = vec(0, 2.12, 0.34)
            let deltaX = mid.x - pulley.x
            let deltaY = mid.y - pulley.y
            let deltaZ = mid.z - pulley.z
            let length = max(0.10, sqrt(deltaX * deltaX + deltaY * deltaY + deltaZ * deltaZ))
            (cable.geometry as? SCNCylinder)?.height = CGFloat(length)
            cable.position = vec((pulley.x + mid.x) * 0.5, (pulley.y + mid.y) * 0.5, (pulley.z + mid.z) * 0.5)
            cable.look(at: mid, up: vec(0, 0, 1), localFront: vec(0, 1, 0))
            rig.cableStackWeightNode?.position.y = 0.30 + phase * 0.44
        }
    }

    private static func smoothStep(_ progress: Double) -> Double {
        let clamped = max(0, min(1, progress))
        return clamped * clamped * (3 - 2 * clamped)
    }

    private static func easeOutCubic(_ progress: Double) -> Double {
        let inv = 1 - max(0, min(1, progress))
        return 1 - inv * inv * inv
    }
}

// MARK: - Upper Body Pose Kinematics

private enum Exercise3DUpperBodyPoses {
    static func apply(archetype: Exercise3DArchetype, phase: Float, to rig: Exercise3DRigNodes) {
        switch archetype {
        case .benchPress: poseBenchPress(rig, phase: phase)
        case .inclinePress: poseInclinePress(rig, phase: phase)
        case .barbellRow: poseBarbellRow(rig, phase: phase)
        case .overheadPress: poseOverheadPress(rig, phase: phase)
        case .pullUp: posePullUp(rig, phase: phase)
        case .curl: poseCurl(rig, phase: phase)
        case .lateralRaise: poseLateralRaise(rig, phase: phase)
        case .cablePushdown: poseCablePushdown(rig, phase: phase)
        default: break
        }
    }

    private static func poseBenchPress(_ rig: Exercise3DRigNodes, phase: Float) {
        // Supine on top of the flat bench pad (top y = 0.441); gentle thoracic arch keeps head & back above pad.
        rig.pelvis.position = vec(0, 0.545, 0.22)
        rig.pelvis.eulerAngles = vec(-.pi / 2, 0, 0)
        rig.spineLower.eulerAngles.x = 0.05
        rig.spineUpper.eulerAngles.x = -0.02
        rig.neck.eulerAngles.x = 0.06
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.hip.eulerAngles = vec(0.46, 0, side * 0.14)
            limb.knee.eulerAngles = vec(1.16, 0, 0)
            limb.foot.eulerAngles = vec(0.02, 0, 0)
            // Keep forearms stacked vertically under the barbell throughout eccentric & concentric phases.
            limb.shoulder.eulerAngles = vec(
                lerp3D(-1.55, -0.52, phase),
                side * lerp3D(0.04, 0.20, phase),
                side * lerp3D(0.16, 0.62, phase)
            )
            limb.elbow.eulerAngles = vec(lerp3D(-0.08, -1.24, phase), 0, 0)
        }
    }

    private static func poseInclinePress(_ rig: Exercise3DRigNodes, phase: Float) {
        rig.pelvis.position = vec(0, 0.50, 0.12)
        rig.pelvis.eulerAngles = vec(-0.76, 0, 0)
        rig.spineLower.eulerAngles.x = -0.06
        rig.neck.eulerAngles.x = 0.34
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.hip.eulerAngles = vec(-0.72, 0, side * 0.10)
            limb.knee.eulerAngles = vec(1.48, 0, 0)
            limb.shoulder.eulerAngles = vec(
                lerp3D(-2.30, -1.02, phase), side * lerp3D(0.05, -0.32, phase), side * lerp3D(0.14, 0.82, phase)
            )
            limb.elbow.eulerAngles = vec(lerp3D(-0.12, -1.62, phase), 0, 0)
        }
    }

    private static func poseBarbellRow(_ rig: Exercise3DRigNodes, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(rig, ankleAlpha: 0.15, thighBeta: 0.46)
        rig.spineLower.eulerAngles.x = 0.52
        rig.spineUpper.eulerAngles.x = 0.42 - lerp3D(0.0, 0.08, phase)
        rig.neck.eulerAngles.x = -0.45
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.shoulder.eulerAngles = vec(lerp3D(-0.92, 0.48, phase), 0, side * lerp3D(0.08, 0.34, phase))
            limb.elbow.eulerAngles = vec(lerp3D(-0.10, -1.62, phase), 0, 0)
        }
    }

    private static func poseOverheadPress(_ rig: Exercise3DRigNodes, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(rig, ankleAlpha: 0.04, thighBeta: 0.06)
        rig.spineUpper.eulerAngles.x = lerp3D(-0.06, 0.02, phase)
        rig.neck.eulerAngles.x = lerp3D(-0.08, 0.04, phase)
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.shoulder.eulerAngles = vec(lerp3D(-0.95, -2.98, phase), 0, side * lerp3D(0.55, 0.16, phase))
            limb.elbow.eulerAngles = vec(lerp3D(-1.95, -0.08, phase), 0, 0)
        }
    }

    private static func posePullUp(_ rig: Exercise3DRigNodes, phase: Float) {
        rig.pelvis.position = vec(0, 1.0, 0)
        rig.spineUpper.eulerAngles.x = lerp3D(0.04, -0.14, phase)
        rig.neck.eulerAngles.x = lerp3D(-0.18, -0.05, phase)
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.hip.eulerAngles = vec(-0.24, 0, side * 0.04)
            limb.knee.eulerAngles = vec(0.88, 0, 0)
            limb.foot.eulerAngles = vec(0.32, 0, 0)
            limb.shoulder.eulerAngles = vec(lerp3D(-2.96, -0.78, phase), 0, side * lerp3D(0.28, 0.72, phase))
            limb.elbow.eulerAngles = vec(lerp3D(-0.12, -2.05, phase), 0, 0)
        }
        let leftHandWorld = rig.left.hand.convertPosition(SCNVector3Zero, to: rig.rigRoot)
        rig.pelvis.position.y += (rig.pullUpBarY - leftHandWorld.y)
    }

    private static func poseCurl(_ rig: Exercise3DRigNodes, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(rig, ankleAlpha: 0.04, thighBeta: 0.06)
        rig.spineUpper.eulerAngles.x = lerp3D(0.02, -0.04, phase)
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.shoulder.eulerAngles = vec(lerp3D(0.05, -0.16, phase), 0, side * 0.08)
            limb.elbow.eulerAngles = vec(lerp3D(-0.16, -2.28, phase), 0, 0)
        }
    }

    private static func poseLateralRaise(_ rig: Exercise3DRigNodes, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(rig, ankleAlpha: 0.04, thighBeta: 0.06)
        rig.spineUpper.eulerAngles.x = 0.06
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.shoulder.eulerAngles = vec(-0.14, 0, side * lerp3D(0.14, 1.48, phase))
            limb.elbow.eulerAngles = vec(-0.26, 0, 0)
        }
    }

    private static func poseCablePushdown(_ rig: Exercise3DRigNodes, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(rig, ankleAlpha: 0.06, thighBeta: 0.12)
        rig.spineLower.eulerAngles.x = 0.10
        rig.spineUpper.eulerAngles.x = 0.06
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.shoulder.eulerAngles = vec(-0.10, 0, side * 0.08)
            limb.elbow.eulerAngles = vec(lerp3D(-2.02, -0.22, phase), 0, 0)
        }
    }
}

// MARK: - Lower Body & Core Pose Kinematics

private enum Exercise3DLowerBodyPoses {
    static func apply(
        archetype: Exercise3DArchetype,
        equipment: Exercise3DEquipmentStyle,
        phase: Float,
        to rig: Exercise3DRigNodes
    ) {
        switch archetype {
        case .squat: poseSquat(rig, equipment: equipment, phase: phase)
        case .deadlift: poseDeadlift(rig, phase: phase)
        case .pushUp: posePushUp(rig, phase: phase)
        case .plank: posePlank(rig, phase: phase)
        case .lunge: poseLunge(rig, equipment: equipment, phase: phase)
        default: break
        }
    }

    private static func poseSquat(_ rig: Exercise3DRigNodes, equipment: Exercise3DEquipmentStyle, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(
            rig, ankleAlpha: lerp3D(0.04, 0.42, phase), thighBeta: lerp3D(0.05, 1.44, phase)
        )
        let torsoLean = lerp3D(0.05, 0.52, phase)
        rig.spineLower.eulerAngles.x = torsoLean * 0.55
        rig.spineUpper.eulerAngles.x = torsoLean * 0.45
        rig.neck.eulerAngles.x = -torsoLean * 0.65

        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            switch equipment {
            case .barbell:
                limb.shoulder.eulerAngles = vec(0.28, side * 0.38, side * 1.12)
                limb.elbow.eulerAngles = vec(-1.92, 0, 0)
            case .dumbbells:
                limb.shoulder.eulerAngles = vec(-0.62, -side * 0.32, side * 0.24)
                limb.elbow.eulerAngles = vec(-1.72, 0, 0)
            default:
                limb.shoulder.eulerAngles = vec(lerp3D(-0.18, -1.35, phase), 0, side * 0.14)
                limb.elbow.eulerAngles = vec(-0.22, 0, 0)
            }
        }
    }

    private static func poseDeadlift(_ rig: Exercise3DRigNodes, phase: Float) {
        Exercise3DPoseSolver.setStandingLegs(
            rig, ankleAlpha: lerp3D(0.03, 0.22, phase), thighBeta: lerp3D(0.04, 0.88, phase)
        )
        let torsoLean = lerp3D(0.04, 1.14, phase)
        rig.spineLower.eulerAngles.x = torsoLean * 0.55
        rig.spineUpper.eulerAngles.x = torsoLean * 0.45
        rig.neck.eulerAngles.x = -torsoLean * 0.50
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.shoulder.eulerAngles = vec(-torsoLean + 0.04, 0, side * 0.07)
            limb.elbow.eulerAngles = vec(-0.06, 0, 0)
        }
    }

    private static func posePushUp(_ rig: Exercise3DRigNodes, phase: Float) {
        let bodyAngle = lerp3D(0.34, 0.09, phase)
        rig.pelvis.eulerAngles = vec(.pi / 2 - bodyAngle, 0, 0)
        rig.neck.eulerAngles.x = -0.35
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.hip.eulerAngles = vec(0.04, 0, side * 0.05)
            limb.knee.eulerAngles = vec(0.04, 0, 0)
            limb.foot.eulerAngles = vec(-1.15, 0, 0)
            limb.shoulder.eulerAngles = vec(
                lerp3D(-1.52 + bodyAngle, -0.36, phase),
                side * lerp3D(0.0, -0.34, phase),
                side * lerp3D(0.18, 0.84, phase)
            )
            limb.elbow.eulerAngles = vec(lerp3D(-0.08, -1.62, phase), 0, 0)
        }
        let leftFootY = rig.left.foot.convertPosition(vec(0, -0.07, 0.14), to: rig.rigRoot).y
        rig.pelvis.position = vec(0, rig.pelvis.position.y - leftFootY + 0.02, -0.10)
    }

    private static func posePlank(_ rig: Exercise3DRigNodes, phase: Float) {
        let breath = sin(phase * .pi * 2) * 0.015
        rig.pelvis.eulerAngles = vec(.pi / 2 - 0.14 + breath, 0, 0)
        rig.neck.eulerAngles.x = -0.25
        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            limb.hip.eulerAngles = vec(0.04, 0, side * 0.04)
            limb.knee.eulerAngles = vec(0.04, 0, 0)
            limb.foot.eulerAngles = vec(-1.18, 0, 0)
            limb.shoulder.eulerAngles = vec(-1.42, 0, side * 0.08)
            limb.elbow.eulerAngles = vec(-1.52, 0, 0)
        }
        let leftFootY = rig.left.foot.convertPosition(vec(0, -0.07, 0.14), to: rig.rigRoot).y
        rig.pelvis.position = vec(0, rig.pelvis.position.y - leftFootY + 0.02, -0.10)
    }

    private static func poseLunge(_ rig: Exercise3DRigNodes, equipment: Exercise3DEquipmentStyle, phase: Float) {
        let frontAnkle = lerp3D(0.06, 0.24, phase)
        let frontThigh = lerp3D(0.32, 1.46, phase)
        let hipY = Exercise3DRigBuilder.footHeight
            + Exercise3DRigBuilder.shinLength * cos(frontAnkle)
            + Exercise3DRigBuilder.thighLength * cos(frontThigh)

        rig.pelvis.position = vec(0, hipY - Exercise3DRigBuilder.hipOffsetY, 0.04)
        rig.spineLower.eulerAngles.x = lerp3D(0.04, 0.14, phase)
        rig.spineUpper.eulerAngles.x = 0.04

        rig.left.hip.eulerAngles = vec(-frontThigh, 0, 0.04)
        rig.left.knee.eulerAngles = vec(frontThigh + frontAnkle, 0, 0)
        rig.left.foot.eulerAngles = vec(-frontAnkle, 0, -0.04)

        let rearKnee = lerp3D(0.28, 1.56, phase)
        rig.right.hip.eulerAngles = vec(lerp3D(0.34, 0.10, phase), 0, -0.04)
        rig.right.knee.eulerAngles = vec(rearKnee, 0, 0)
        rig.right.foot.eulerAngles = vec(-rearKnee * 0.52, 0, 0.04)

        for (limb, side): (Exercise3DLimbSide, Float) in [(rig.left, 1), (rig.right, -1)] {
            let isDB = equipment == .dumbbells
            limb.shoulder.eulerAngles = vec(isDB ? -0.08 : -0.18, 0, side * (isDB ? 0.12 : 0.22))
            limb.elbow.eulerAngles = vec(isDB ? -0.14 : -0.62, 0, 0)
        }
    }
}
