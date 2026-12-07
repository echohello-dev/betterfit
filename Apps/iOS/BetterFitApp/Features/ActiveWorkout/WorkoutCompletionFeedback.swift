import AVFoundation
import SwiftUI
import UIKit

struct WorkoutCompletion: Identifiable {
    enum Milestone {
        case set, exercise, workout

        var title: String {
            switch self {
            case .set: return "Set logged"
            case .exercise: return "Exercise complete"
            case .workout: return "All sets logged"
            }
        }
    }

    let id = UUID()
    let milestone: Milestone
    let progress: String
}

@MainActor
final class WorkoutCompletionAudio {
    static let shared = WorkoutCompletionAudio()

    private lazy var tick = player(named: "workout-set-logged")
    private lazy var chime = player(named: "workout-exercise-complete")

    func prepare() {
        _ = tick
        _ = chime
    }

    func play(_ milestone: WorkoutCompletion.Milestone) {
        let player = milestone == .set ? tick : chime
        player?.currentTime = 0
        player?.play()

        if milestone == .set {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func player(named name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player.prepareToPlay()
        return player
    }
}

struct WorkoutCompletionFeedback: View {
    let completion: WorkoutCompletion

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    private var isMilestone: Bool { completion.milestone != .set }

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(completion.milestone.title)
                    .font(isMilestone ? BFTypography.headline : BFTypography.footnoteEmphasis)
                Text(completion.progress)
                    .font(BFTypography.caption)
            }
        } icon: {
            Image(systemName: isMilestone ? "checkmark.seal.fill" : "checkmark.circle.fill")
                .font(.system(size: isMilestone ? 23 : 17, weight: .semibold))
        }
        .foregroundStyle(BFColors.accentInk)
        .padding(.horizontal, BFSpacing.lg)
        .padding(.vertical, BFSpacing.md)
        .background(isMilestone ? BFColors.workoutSuccess : BFColors.accent, in: .capsule)
        .opacity(visible ? 1 : 0)
        .scaleEffect(visible || reduceMotion ? 1 : 0.88)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(!visible)
        .accessibilityIdentifier("workout-completion-feedback")
        .task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.28, bounce: 0.25)) {
                visible = true
            }
            AccessibilityNotification.Announcement(
                "\(completion.milestone.title). \(completion.progress)"
            ).post()
            do {
                try await Task.sleep(for: .seconds(isMilestone ? 2 : 1.15))
            } catch {
                return
            }
            withAnimation(.easeOut(duration: 0.22)) { visible = false }
        }
    }
}
