import SceneKit
import SwiftUI

// MARK: - 3D Playback Controller

final class Exercise3DPlaybackController: NSObject, SCNSceneRendererDelegate {
    let scene: SCNScene
    let rig: Exercise3DRigNodes
    let archetype: Exercise3DArchetype
    let equipment: Exercise3DEquipmentStyle

    private let lock = NSLock()
    private var isAnimating: Bool
    private var elapsed: Double = 0
    private var lastRenderTime: TimeInterval?

    init(exerciseName: String, isDark: Bool, autoPlay: Bool) {
        let built = Exercise3DRigBuilder.makeScene(exerciseName: exerciseName, isDark: isDark)
        self.scene = built.scene
        self.rig = built.rig
        self.archetype = built.archetype
        self.equipment = built.equipment
        self.isAnimating = autoPlay
        super.init()

        let initialPhase: Float = autoPlay ? 0 : archetype.staticPosePhase
        Exercise3DPoseSolver.apply(archetype: archetype, equipment: equipment, phase: initialPhase, to: rig)
    }

    func setAnimating(_ animating: Bool, staticOnPause: Bool = false) {
        lock.lock()
        isAnimating = animating
        lastRenderTime = nil
        lock.unlock()

        if !animating && staticOnPause {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            Exercise3DPoseSolver.apply(
                archetype: archetype,
                equipment: equipment,
                phase: archetype.staticPosePhase,
                to: rig
            )
            SCNTransaction.commit()
        }
    }

    func updateTheme(isDark: Bool) {
        Exercise3DRigBuilder.updateLighting(for: rig, scene: scene, isDark: isDark)
    }

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        lock.lock()
        let active = isAnimating
        guard active else {
            lastRenderTime = nil
            lock.unlock()
            return
        }

        let delta: Double
        if let last = lastRenderTime {
            delta = min(0.05, max(0, time - last))
        } else {
            delta = 0
        }
        lastRenderTime = time
        elapsed += delta
        let currentElapsed = elapsed
        lock.unlock()

        let phase = Exercise3DPoseSolver.repPhase(elapsed: currentElapsed, cycleDuration: archetype.cycleDuration)
        Exercise3DPoseSolver.apply(archetype: archetype, equipment: equipment, phase: phase, to: rig)
    }
}

// MARK: - Interactive 3D Viewer

struct Exercise3DModelView: View {
    let exerciseName: String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var wantsPlayback = true
    @State private var controller: Exercise3DPlaybackController?

    private var isActivelyPlaying: Bool {
        wantsPlayback && !reduceMotion && scenePhase == .active
    }

    var body: some View {
        ZStack {
            if let controller {
                Exercise3DSceneSurface(
                    controller: controller,
                    isPlaying: isActivelyPlaying,
                    isDark: colorScheme == .dark
                )
            } else {
                BFColors.surface(for: colorScheme)
            }
        }
        .overlay(alignment: .bottomLeading) { orbitHint }
        .overlay(alignment: .bottomTrailing) { playbackButton }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exercise-3d-player")
        .onAppear {
            wantsPlayback = !reduceMotion
            rebuildController()
        }
        .onChange(of: exerciseName) { _, _ in
            rebuildController()
        }
        .onChange(of: colorScheme) { _, scheme in
            controller?.updateTheme(isDark: scheme == .dark)
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                wantsPlayback = false
                controller?.setAnimating(false, staticOnPause: true)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            controller?.setAnimating(wantsPlayback && !reduceMotion && phase == .active)
        }
    }

    // MARK: Chrome

    private var orbitHint: some View {
        HStack(spacing: BFSpacing.xs) {
            Image(systemName: "rotate.3d")
                .font(.system(size: 11, weight: .semibold))
            Text("360° · Drag to rotate")
                .font(BFTypography.captionEmphasis)
        }
        .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        .padding(.horizontal, BFSpacing.sm)
        .padding(.vertical, BFSpacing.xs)
        .background(Capsule().fill(BFColors.glassFill(for: colorScheme)))
        .overlay(Capsule().strokeBorder(BFColors.glassBorder(for: colorScheme), lineWidth: 1))
        .padding(BFSpacing.md)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var playbackButton: some View {
        Button {
            wantsPlayback.toggle()
            controller?.setAnimating(isActivelyPlaying)
        } label: {
            Image(systemName: wantsPlayback ? "pause.fill" : "play.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(BFColors.textPrimary(for: .dark))
                .frame(width: BFControlSize.minTapTarget, height: BFControlSize.minTapTarget)
                .background(Circle().fill(BFColors.surfaceRaised(for: .dark)))
        }
        .buttonStyle(.plain)
        .padding(BFSpacing.md)
        .accessibilityLabel("\(wantsPlayback ? "Pause" : "Play") \(exerciseName) 3D demonstration")
        .accessibilityValue(wantsPlayback ? "Playing" : "Paused")
    }

    // MARK: Lifecycle

    private func rebuildController() {
        let autoPlay = wantsPlayback && !reduceMotion && scenePhase == .active
        controller = Exercise3DPlaybackController(
            exerciseName: exerciseName,
            isDark: colorScheme == .dark,
            autoPlay: autoPlay
        )
    }
}

// MARK: - SceneKit UIViewRepresentable Bridge

private struct Exercise3DSceneSurface: UIViewRepresentable {
    let controller: Exercise3DPlaybackController
    let isPlaying: Bool
    let isDark: Bool

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = false
        configure(view)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        if view.scene !== controller.scene {
            configure(view)
        }
        controller.updateTheme(isDark: isDark)
        controller.setAnimating(isPlaying)
        view.isPlaying = isPlaying
    }

    static func dismantleUIView(_ view: SCNView, coordinator: ()) {
        view.isPlaying = false
        view.delegate = nil
        view.scene = nil
    }

    private func configure(_ view: SCNView) {
        view.scene = controller.scene
        view.pointOfView = controller.rig.cameraNode
        view.delegate = controller
        view.isPlaying = isPlaying

        let camControl = view.defaultCameraController
        camControl.interactionMode = .orbitTurntable
        camControl.inertiaEnabled = true
        camControl.target = controller.archetype.cameraFraming.target
        camControl.maximumVerticalAngle = 82
        camControl.minimumVerticalAngle = -10
    }
}

// MARK: - Preview

#Preview("3D Exercise Model") {
    VStack(spacing: BFSpacing.lg) {
        Exercise3DModelView(exerciseName: "Barbell Bench Press")
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous))
        Exercise3DModelView(exerciseName: "Back Squat")
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous))
    }
    .padding()
    .background(Color.black)
}
