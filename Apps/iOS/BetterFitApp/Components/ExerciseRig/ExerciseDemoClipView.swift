import AVFoundation
import Observation
import SwiftUI
import UIKit

// MARK: - Native Loop Playback

@MainActor
@Observable
final class ExerciseDemoPlayback {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private(set) var wantsPlayback = true

    func load(_ url: URL, autoPlay: Bool) {
        stop()
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        wantsPlayback = autoPlay
        setActive(true)
    }

    func toggle() {
        wantsPlayback.toggle()
        setActive(true)
    }

    func setActive(_ active: Bool) {
        if active && wantsPlayback { player.play() } else { player.pause() }
    }

    func stop() {
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }
}

// MARK: - Demo Surface

struct ExerciseDemoClipView: View {
    let url: URL
    let posterURL: URL?
    let isRig: Bool
    let exerciseName: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var playback = ExerciseDemoPlayback()

    var body: some View {
        Button { playback.toggle() } label: {
            ZStack {
                if let posterURL, let image = UIImage(contentsOfFile: posterURL.path) {
                    Image(uiImage: image).resizable().scaledToFit()
                }
                ExerciseDemoVideoSurface(player: playback.player)
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: playback.wantsPlayback ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(BFColors.textPrimary(for: .dark))
                    .frame(width: BFControlSize.minTapTarget, height: BFControlSize.minTapTarget)
                    .background(Circle().fill(BFColors.surfaceRaised(for: .dark)))
                    .padding(BFSpacing.md)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(playback.wantsPlayback ? "Pause" : "Play") \(exerciseName) demonstration")
        .accessibilityValue(playback.wantsPlayback ? "Playing" : "Paused")
        .accessibilityIdentifier(isRig ? "exercise-rig-player" : "exercise-generated-player")
        .onAppear {
            playback.load(url, autoPlay: !reduceMotion)
            playback.setActive(scenePhase == .active)
        }
        .onDisappear { playback.stop() }
        .onChange(of: scenePhase) { _, phase in playback.setActive(phase == .active) }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced && playback.wantsPlayback { playback.toggle() }
        }
    }
}

// MARK: - AVPlayerLayer Bridge

private struct ExerciseDemoVideoSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerSurface {
        let view = PlayerSurface()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: PlayerSurface, context: Context) { view.playerLayer.player = player }

    static func dismantleUIView(_ view: PlayerSurface, coordinator: ()) { view.playerLayer.player = nil }

    final class PlayerSurface: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer {
            guard let playerLayer = layer as? AVPlayerLayer else {
                preconditionFailure("PlayerSurface must use an AVPlayerLayer")
            }
            return playerLayer
        }
    }
}
