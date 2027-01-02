@preconcurrency import BetterFit
import SceneKit
import SwiftUI
import UIKit

// MARK: - Recovery Body Map 3D

/// Interactive, rotatable SceneKit mannequin whose muscle groups are shaded by
/// `RecoveryStatus`. Built from primitives only — no bundled assets.
struct RecoveryBodyMap3D: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let regions: [BodyRegion: RecoveryStatus]
    var onSelectRegion: ((BodyRegion) -> Void)?

    @State private var facing: BodyFacing3D = .front

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AnatomySceneView(
                regions: regions,
                facing: facing,
                colorScheme: colorScheme,
                reduceMotion: reduceMotion,
                onSelectRegion: onSelectRegion
            )
            .accessibilityElement()
            .accessibilityLabel("3D muscle recovery model")
            .accessibilityHint("Drag to rotate. Tap a muscle group to adjust its recovery.")

            flipButton
        }
    }

    // MARK: - Controls

    private var flipButton: some View {
        Button {
            facing.toggle()
        } label: {
            Label(facing == .front ? "Back" : "Front", systemImage: "arrow.triangle.2.circlepath")
                .font(BFTypography.captionEmphasis)
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                .padding(.horizontal, BFSpacing.md)
                .padding(.vertical, BFSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: BFRadius.pill, style: .continuous)
                        .fill(BFColors.surfaceRaised(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: BFRadius.pill, style: .continuous)
                        .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .padding(BFSpacing.xs)
        .accessibilityLabel(facing == .front ? "Show back" : "Show front")
        .accessibilityIdentifier("recovery-3d-flip")
    }
}

// MARK: - Supporting Types

private enum BodyFacing3D {
    case front
    case back

    mutating func toggle() {
        self = self == .front ? .back : .front
    }

    /// Orbit angle (radians around Y) of the camera for this facing.
    var orbitAngle: Float {
        self == .front ? 0 : .pi
    }
}

// MARK: - Scene View

private struct AnatomySceneView: UIViewRepresentable {
    let regions: [BodyRegion: RecoveryStatus]
    let facing: BodyFacing3D
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    let onSelectRegion: ((BodyRegion) -> Void)?

    func makeCoordinator() -> AnatomySceneCoordinator {
        AnatomySceneCoordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let coordinator = context.coordinator
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = false
        view.scene = coordinator.rig.scene
        view.pointOfView = coordinator.rig.cameraNode
        view.allowsCameraControl = true
        view.cameraControlConfiguration.allowsTranslation = false

        let controller = view.defaultCameraController
        controller.interactionMode = .orbitTurntable
        controller.target = AnatomyRig3D.focus
        controller.inertiaEnabled = true
        controller.maximumVerticalAngle = 25
        controller.minimumVerticalAngle = -15

        let tap = UITapGestureRecognizer(
            target: coordinator,
            action: #selector(AnatomySceneCoordinator.handleTap(_:))
        )
        view.addGestureRecognizer(tap)
        coordinator.view = view
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onSelectRegion = onSelectRegion
        coordinator.apply(regions: regions, scheme: colorScheme)
        coordinator.setFacing(facing)
        coordinator.setIdleMotion(!reduceMotion)
    }
}

// MARK: - Coordinator

@MainActor
private final class AnatomySceneCoordinator: NSObject {
    let rig = AnatomyRig3D()
    weak var view: SCNView?
    var onSelectRegion: ((BodyRegion) -> Void)?

    private var appliedRegions: [BodyRegion: RecoveryStatus]?
    private var appliedScheme: ColorScheme?
    private var facing: BodyFacing3D = .front
    private var isIdleMotionEnabled: Bool?

    func apply(regions: [BodyRegion: RecoveryStatus], scheme: ColorScheme) {
        guard regions != appliedRegions || scheme != appliedScheme else { return }
        let animated = appliedRegions != nil
        appliedRegions = regions
        appliedScheme = scheme
        rig.shade(regions: regions, scheme: scheme, duration: animated ? 0.35 : 0)
    }

    func setFacing(_ newFacing: BodyFacing3D) {
        guard newFacing != facing else { return }
        facing = newFacing
        view?.defaultCameraController.stopInertia()
        rig.orbitCamera(to: newFacing.orbitAngle)
    }

    func setIdleMotion(_ enabled: Bool) {
        guard enabled != isIdleMotionEnabled else { return }
        isIdleMotionEnabled = enabled
        rig.setIdleMotion(enabled)
    }

    @objc func handleTap(_ gesture: UITapGestureRecognizer) {
        guard let view, gesture.state == .ended else { return }
        let hits = view.hitTest(gesture.location(in: view), options: nil)
        guard let region = hits.lazy.compactMap({ AnatomyRig3D.region(for: $0.node) }).first else { return }
        rig.pulse(region)
        onSelectRegion?(region)
    }
}

// MARK: - Rig

/// Hierarchical mannequin: root → ribcage (breathes) / pelvis / limbs.
/// Units are metres with the feet at y = 0 and the body facing +Z.
private final class AnatomyRig3D {
    static let focus = SCNVector3(0, 0.92, 0)
    static let cameraDistance: Float = 3.8
    static let cameraHeight: Float = 1.0
    static let trackedRegions: [BodyRegion] = BodyRegion.allCases.filter { $0 != .other }

    let scene = SCNScene()
    let root = SCNNode()
    let ribcage = SCNNode()
    let cameraNode = SCNNode()
    let baseMaterial = AnatomyRig3D.makeMaterial(roughness: 0.72, metalness: 0)
    private(set) var muscleMaterials: [BodyRegion: SCNMaterial] = [:]

    init() {
        for region in Self.trackedRegions {
            let material = Self.makeMaterial(roughness: 0.5, metalness: 0.02)
            material.emission.intensity = Self.restingGlow
            muscleMaterials[region] = material
        }
        root.name = "anatomy"
        scene.rootNode.addChildNode(root)
        ribcage.position = SCNVector3(0, 1.27, 0)
        root.addChildNode(ribcage)

        buildHead()
        buildTorso()
        buildBack()
        for side: Float in [-1, 1] {
            buildArm(side: side)
            buildLeg(side: side)
        }
        buildGround()
        buildLights()
        buildCamera()
    }

    // MARK: Regions

    static let restingGlow: CGFloat = 0.06

    static func region(for node: SCNNode) -> BodyRegion? {
        var current: SCNNode? = node
        while let candidate = current {
            if let name = candidate.name, let suffix = name.split(separator: ".").last.map(String.init),
               name.hasPrefix("muscle.") || name.hasPrefix("base."),
               let region = BodyRegion(rawValue: suffix) {
                return region
            }
            current = candidate.parent
        }
        return nil
    }

    func material(_ region: BodyRegion) -> SCNMaterial {
        muscleMaterials[region] ?? baseMaterial
    }

    func shade(regions: [BodyRegion: RecoveryStatus], scheme: ColorScheme, duration: CFTimeInterval) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        baseMaterial.diffuse.contents = UIColor(white: scheme == .dark ? 0.16 : 0.30, alpha: 1)
        for (region, material) in muscleMaterials {
            let color = UIColor((regions[region] ?? .recovered).bfColor(for: scheme))
            material.diffuse.contents = color
            material.emission.contents = color
        }
        SCNTransaction.commit()
    }

    func pulse(_ region: BodyRegion) {
        guard let material = muscleMaterials[region] else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.14
        material.emission.intensity = 0.75
        SCNTransaction.completionBlock = {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.55
            material.emission.intensity = AnatomyRig3D.restingGlow
            SCNTransaction.commit()
        }
        SCNTransaction.commit()
    }

    // MARK: Motion

    func setIdleMotion(_ enabled: Bool) {
        ribcage.removeAnimation(forKey: "breathe")
        root.removeAnimation(forKey: "sway")
        guard enabled else { return }

        let breathe = CABasicAnimation(keyPath: "scale")
        breathe.fromValue = NSValue(scnVector3: SCNVector3(1, 1, 1))
        breathe.toValue = NSValue(scnVector3: SCNVector3(1.02, 1.012, 1.04))
        breathe.duration = 2.0
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        ribcage.addAnimation(breathe, forKey: "breathe")

        let sway = CABasicAnimation(keyPath: "eulerAngles")
        sway.fromValue = NSValue(scnVector3: SCNVector3(0, -0.03, -0.006))
        sway.toValue = NSValue(scnVector3: SCNVector3(0, 0.03, 0.006))
        sway.duration = 3.8
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        root.addAnimation(sway, forKey: "sway")
    }

    /// Swings the camera around the body on an arc (never through it).
    func orbitCamera(to targetAngle: Float) {
        let focus = Self.focus
        let distance = Self.cameraDistance
        let endHeight = Self.cameraHeight
        let offset = cameraNode.position - focus
        var turn = targetAngle - atan2(offset.x, offset.z)
        while turn > .pi { turn -= 2 * .pi }
        while turn < -.pi { turn += 2 * .pi }
        let delta = turn
        let startAngle = targetAngle - delta
        let startHeight = cameraNode.position.y
        let duration: CGFloat = 0.7

        let orbit = SCNAction.customAction(duration: duration) { node, elapsed in
            let linear = Float(min(1, elapsed / duration))
            let eased = linear * linear * (3 - 2 * linear)
            let angle = startAngle + delta * eased
            let height = startHeight + (endHeight - startHeight) * eased
            node.position = SCNVector3(
                focus.x + sin(angle) * distance,
                height,
                focus.z + cos(angle) * distance
            )
            node.look(at: focus)
        }
        cameraNode.runAction(orbit, forKey: "orbit")
    }
}

// MARK: - Rig Construction

private extension AnatomyRig3D {
    static func makeMaterial(roughness: CGFloat, metalness: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(white: 0.16, alpha: 1)
        material.roughness.contents = roughness
        material.metalness.contents = metalness
        material.emission.contents = UIColor.black
        return material
    }

    @discardableResult
    func ellipsoid(
        _ name: String,
        in parent: SCNNode,
        at position: SCNVector3,
        radii: SCNVector3,
        euler: SCNVector3 = SCNVector3Zero,
        material: SCNMaterial? = nil
    ) -> SCNNode {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 36
        sphere.materials = [material ?? baseMaterial]
        let node = SCNNode(geometry: sphere)
        node.name = name
        node.position = position
        node.scale = radii
        node.eulerAngles = euler
        parent.addChildNode(node)
        return node
    }

    func muscle(
        _ region: BodyRegion,
        in parent: SCNNode,
        at position: SCNVector3,
        radii: SCNVector3,
        euler: SCNVector3 = SCNVector3Zero
    ) {
        ellipsoid(
            "muscle.\(region.rawValue)",
            in: parent,
            at: position,
            radii: radii,
            euler: euler,
            material: material(region)
        )
    }

    func roundedBox(_ name: String, in parent: SCNNode, at position: SCNVector3, size: SCNVector3) {
        let chamfer = CGFloat(min(size.x, size.y, size.z)) * 0.45
        let box = SCNBox(
            width: CGFloat(size.x),
            height: CGFloat(size.y),
            length: CGFloat(size.z),
            chamferRadius: chamfer
        )
        box.chamferSegmentCount = 6
        box.materials = [baseMaterial]
        let node = SCNNode(geometry: box)
        node.name = name
        node.position = position
        parent.addChildNode(node)
    }

    func buildHead() {
        ellipsoid("base", in: root, at: SCNVector3(0, 1.695, 0), radii: SCNVector3(0.09, 0.115, 0.102))
        ellipsoid("base", in: root, at: SCNVector3(0, 1.63, 0.028), radii: SCNVector3(0.07, 0.048, 0.072))
        let neck = SCNCylinder(radius: 0.058, height: 0.14)
        neck.radialSegmentCount = 32
        neck.materials = [baseMaterial]
        let neckNode = SCNNode(geometry: neck)
        neckNode.name = "base"
        neckNode.position = SCNVector3(0, 1.55, -0.008)
        root.addChildNode(neckNode)
    }

    func buildTorso() {
        // Ribcage + chest plates live under `ribcage` so they expand together.
        ellipsoid("base.chest", in: ribcage, at: SCNVector3(0, 0, 0), radii: SCNVector3(0.175, 0.25, 0.115))
        for side: Float in [-1, 1] {
            muscle(
                .chest, in: ribcage,
                at: SCNVector3(side * 0.076, 0.075, 0.074),
                radii: SCNVector3(0.09, 0.066, 0.04),
                euler: SCNVector3(0.12, side * 0.32, side * 0.14)
            )
            muscle(
                .core, in: root,
                at: SCNVector3(side * 0.122, 1.09, 0.026),
                radii: SCNVector3(0.042, 0.11, 0.072),
                euler: SCNVector3(0, 0, side * 0.12)
            )
        }
        ellipsoid("base.core", in: root, at: SCNVector3(0, 1.06, 0), radii: SCNVector3(0.14, 0.17, 0.098))
        ellipsoid("base.legs", in: root, at: SCNVector3(0, 0.94, -0.005), radii: SCNVector3(0.155, 0.1, 0.1))
        buildAbs()
    }

    func buildAbs() {
        // Three rows of rectus abdominis bellies sitting on the abdominal wall.
        let rows: [(height: Float, depth: Float)] = [(1.172, 0.098), (1.114, 0.093), (1.056, 0.09)]
        for row in rows {
            for side: Float in [-1, 1] {
                muscle(
                    .core, in: root,
                    at: SCNVector3(side * 0.03, row.height, row.depth),
                    radii: SCNVector3(0.027, 0.026, 0.016)
                )
            }
        }
        muscle(.core, in: root, at: SCNVector3(0, 0.99, 0.08), radii: SCNVector3(0.055, 0.04, 0.02))
    }

    func buildBack() {
        muscle(.back, in: ribcage, at: SCNVector3(0, 0.09, -0.09), radii: SCNVector3(0.09, 0.13, 0.035))
        for side: Float in [-1, 1] {
            muscle(
                .back, in: root,
                at: SCNVector3(side * 0.075, 1.5, -0.03),
                radii: SCNVector3(0.09, 0.045, 0.05),
                euler: SCNVector3(0, 0, -side * 0.45)
            )
            muscle(
                .back, in: ribcage,
                at: SCNVector3(side * 0.1, -0.02, -0.058),
                radii: SCNVector3(0.075, 0.16, 0.05),
                euler: SCNVector3(0, 0, -side * 0.3)
            )
            muscle(.back, in: root, at: SCNVector3(side * 0.03, 1.06, -0.083), radii: SCNVector3(0.028, 0.1, 0.03))
            muscle(.legs, in: root, at: SCNVector3(side * 0.07, 0.93, -0.07), radii: SCNVector3(0.085, 0.09, 0.065))
        }
    }

    func buildArm(side: Float) {
        muscle(.shoulders, in: root, at: SCNVector3(side * 0.205, 1.43, 0), radii: SCNVector3(0.068, 0.075, 0.07))

        let upperArm = SCNNode()
        upperArm.position = SCNVector3(side * 0.215, 1.42, 0)
        upperArm.eulerAngles = SCNVector3(0, 0, side * 0.1)
        root.addChildNode(upperArm)
        ellipsoid("base.arms", in: upperArm, at: SCNVector3(0, -0.14, 0), radii: SCNVector3(0.056, 0.15, 0.058))
        muscle(.arms, in: upperArm, at: SCNVector3(0, -0.13, 0.028), radii: SCNVector3(0.044, 0.095, 0.04))
        muscle(.arms, in: upperArm, at: SCNVector3(0, -0.12, -0.028), radii: SCNVector3(0.046, 0.11, 0.04))
        ellipsoid("base.arms", in: upperArm, at: SCNVector3(0, -0.285, 0), radii: SCNVector3(0.038, 0.038, 0.038))

        let forearm = SCNNode()
        forearm.position = SCNVector3(0, -0.29, 0)
        forearm.eulerAngles = SCNVector3(-0.08, 0, 0)
        upperArm.addChildNode(forearm)
        ellipsoid("base.arms", in: forearm, at: SCNVector3(0, -0.11, 0), radii: SCNVector3(0.038, 0.13, 0.036))
        muscle(.arms, in: forearm, at: SCNVector3(0, -0.08, 0.006), radii: SCNVector3(0.043, 0.11, 0.04))
        ellipsoid("base.arms", in: forearm, at: SCNVector3(0, -0.2, 0), radii: SCNVector3(0.028, 0.06, 0.024))
        roundedBox("base", in: forearm, at: SCNVector3(0, -0.3, 0), size: SCNVector3(0.05, 0.09, 0.026))
    }

    func buildLeg(side: Float) {
        let thigh = SCNNode()
        thigh.position = SCNVector3(side * 0.09, 0.92, 0)
        thigh.eulerAngles = SCNVector3(0, 0, side * 0.03)
        root.addChildNode(thigh)
        ellipsoid("base.legs", in: thigh, at: SCNVector3(0, -0.2, 0), radii: SCNVector3(0.09, 0.23, 0.095))
        muscle(.legs, in: thigh, at: SCNVector3(side * 0.035, -0.2, 0.03), radii: SCNVector3(0.05, 0.17, 0.06))
        muscle(.legs, in: thigh, at: SCNVector3(0, -0.18, 0.055), radii: SCNVector3(0.04, 0.16, 0.04))
        muscle(.legs, in: thigh, at: SCNVector3(-side * 0.035, -0.3, 0.045), radii: SCNVector3(0.04, 0.07, 0.04))
        muscle(.legs, in: thigh, at: SCNVector3(0, -0.2, -0.045), radii: SCNVector3(0.07, 0.18, 0.055))
        ellipsoid("base.legs", in: thigh, at: SCNVector3(0, -0.42, 0.005), radii: SCNVector3(0.052, 0.052, 0.052))

        let shin = SCNNode()
        shin.position = SCNVector3(0, -0.42, 0)
        thigh.addChildNode(shin)
        ellipsoid("base.legs", in: shin, at: SCNVector3(0, -0.2, 0), radii: SCNVector3(0.052, 0.2, 0.054))
        muscle(.legs, in: shin, at: SCNVector3(0, -0.12, -0.03), radii: SCNVector3(0.056, 0.12, 0.05))
        muscle(.legs, in: shin, at: SCNVector3(side * 0.015, -0.15, 0.03), radii: SCNVector3(0.025, 0.11, 0.025))
        ellipsoid("base", in: shin, at: SCNVector3(0, -0.4, 0), radii: SCNVector3(0.03, 0.03, 0.03))
        roundedBox("base", in: shin, at: SCNVector3(0, -0.445, 0.05), size: SCNVector3(0.08, 0.05, 0.22))
    }

    // MARK: Staging

    func buildGround() {
        let disc = SCNCylinder(radius: 0.38, height: 0.002)
        disc.radialSegmentCount = 48
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor.black
        material.transparency = 0.22
        disc.materials = [material]
        let node = SCNNode(geometry: disc)
        node.position = SCNVector3(0, 0.0, 0)
        scene.rootNode.addChildNode(node)
    }

    func buildLights() {
        addLight(.ambient, intensity: 260, euler: SCNVector3Zero)
        // Key from the upper right front, fill from the left, rim from behind.
        addLight(.directional, intensity: 1_100, euler: SCNVector3(-0.5, 0.45, 0))
        addLight(.directional, intensity: 420, euler: SCNVector3(-0.2, -0.75, 0))
        addLight(.directional, intensity: 950, euler: SCNVector3(-0.35, .pi, 0))
    }

    func addLight(_ type: SCNLight.LightType, intensity: CGFloat, euler: SCNVector3) {
        let light = SCNLight()
        light.type = type
        light.intensity = intensity
        light.color = UIColor.white
        let node = SCNNode()
        node.light = light
        node.eulerAngles = euler
        scene.rootNode.addChildNode(node)
    }

    func buildCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 28
        camera.zNear = 0.1
        camera.zFar = 20
        camera.wantsHDR = false
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, Self.cameraHeight, Self.cameraDistance)
        cameraNode.look(at: Self.focus)
        scene.rootNode.addChildNode(cameraNode)
    }
}

// MARK: - Vector Math

private func - (lhs: SCNVector3, rhs: SCNVector3) -> SCNVector3 {
    SCNVector3(lhs.x - rhs.x, lhs.y - rhs.y, lhs.z - rhs.z)
}

#Preview("3D body") {
    RecoveryBodyMap3D(regions: [.chest: .sore, .legs: .fatigued, .arms: .slightlyFatigued]) { _ in }
        .frame(height: 320)
        .preferredColorScheme(.dark)
}
