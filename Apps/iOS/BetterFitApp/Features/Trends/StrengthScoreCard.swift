import BetterFit
import SwiftUI

// MARK: - Strength Score Card

/// Ledger-styled readout of the user's strength score, weekly change, and per-region split.
///
/// Embeds anywhere: `ProfileView` and `TargetsView` can pass `onTap` to route to Trends,
/// and the card degrades to an honest empty state when no sets are logged yet.
struct StrengthScoreCard: View {
    let summary: StrengthScoreSummary
    let theme: AppTheme
    var onTap: (() -> Void)?

    @Environment(\.colorScheme) private var scheme

    init(summary: StrengthScoreSummary, theme: AppTheme, onTap: (() -> Void)? = nil) {
        self.summary = summary
        self.theme = theme
        self.onTap = onTap
    }

    init(workouts: [Workout], now: Date = Date(), theme: AppTheme, onTap: (() -> Void)? = nil) {
        self.init(
            summary: StrengthAnalytics.strengthScore(from: workouts, now: now),
            theme: theme,
            onTap: onTap
        )
    }

    var body: some View {
        if let onTap {
            Button(action: onTap) { card }
                .buttonStyle(.plain)
        } else {
            card
        }
    }

    // MARK: - Card

    private var card: some View {
        BFDSCard {
            VStack(alignment: .leading, spacing: BFSpacing.md) {
                header
                if hasData {
                    readout
                    regionBars
                } else {
                    emptyState
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var hasData: Bool {
        summary.trainedExerciseCount > 0 && summary.overallScore > 0
    }

    private var header: some View {
        HStack(spacing: BFSpacing.sm) {
            BFEyebrow(text: "Strength score")
            Spacer(minLength: 0)
            if hasData {
                deltaPill
            }
            if onTap != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BFColors.textTertiary(for: scheme))
            }
        }
    }

    // MARK: - Readout

    private var readout: some View {
        VStack(alignment: .leading, spacing: BFSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: BFSpacing.sm) {
                Text("\(summary.overallScore)")
                    .font(BFTypography.readout)
                    .foregroundStyle(BFColors.textPrimary(for: scheme))
                    .accessibilityIdentifier("strength-score-value")
                Text("points")
                    .font(BFTypography.title3)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
            }

            Text(readoutNote)
                .font(BFTypography.footnote)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var readoutNote: String {
        let exercises = summary.trainedExerciseCount == 1
            ? "1 exercise"
            : "\(summary.trainedExerciseCount) exercises"
        return "\(exercises) trained in the last 4 weeks"
    }

    private var deltaPill: some View {
        Text(deltaLabel)
            .font(BFTypography.captionEmphasis)
            .monospacedDigit()
            .foregroundStyle(BFColors.accentInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(theme.accent))
            .accessibilityIdentifier("strength-score-delta")
    }

    private var deltaLabel: String {
        if summary.weeklyDelta > 0 { return "+\(summary.weeklyDelta) this week" }
        if summary.weeklyDelta < 0 { return "\(summary.weeklyDelta) this week" }
        return "Baseline"
    }

    // MARK: - Regions

    private var regionBars: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            ForEach(regions, id: \.region) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: BFSpacing.sm) {
                        Text(label(for: item.region))
                            .font(BFTypography.footnote)
                            .foregroundStyle(BFColors.textPrimary(for: scheme))
                        Spacer(minLength: 0)
                        Text("\(item.score)")
                            .font(BFTypography.statSmall)
                            .foregroundStyle(BFColors.textPrimary(for: scheme))
                    }
                    BFBar(progress: Double(item.score) / 100.0, color: theme.accent)
                }
            }
        }
        .accessibilityIdentifier("strength-score-regions")
    }

    private var regions: [(region: BodyRegion, score: Int)] {
        summary.byRegion
            .map { (region: $0.key, score: $0.value) }
            .sorted { lhs, rhs in
                lhs.score == rhs.score
                    ? label(for: lhs.region) < label(for: rhs.region)
                    : lhs.score > rhs.score
            }
    }

    private func label(for region: BodyRegion) -> String {
        switch region {
        case .chest: return "Chest"
        case .back: return "Back"
        case .shoulders: return "Shoulders"
        case .arms: return "Arms"
        case .core: return "Core"
        case .legs: return "Legs"
        case .other: return "Other"
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: BFSpacing.xs) {
            Text("No strength score yet")
                .font(BFTypography.bodyEmphasis)
                .foregroundStyle(BFColors.textPrimary(for: scheme))
            Text("Log a completed set to build your score. Planned sets never count.")
                .font(BFTypography.footnote)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strength-score-empty")
    }
}

// MARK: - Workout PR Badges Strip

/// Compact celebration strip for records set inside a finished workout.
struct WorkoutPRBadgesStrip: View {
    let prs: [DetectedWorkoutPR]
    let unit: WeightUnitSetting

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if prs.isEmpty {
            EmptyView()
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BFSpacing.sm) {
                    ForEach(prs) { record in
                        badge(record)
                    }
                }
            }
            .accessibilityIdentifier("workout-pr-badges")
        }
    }

    private func badge(_ record: DetectedWorkoutPR) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "medal.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(BFColors.accentText(for: scheme))
                Text(record.exerciseName)
                    .font(BFTypography.footnoteEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: scheme))
                    .lineLimit(1)
            }

            Text("\(kindLabel(record.kind)) · \(valueLabel(record.newValueKg))")
                .font(BFTypography.captionEmphasis)
                .monospacedDigit()
                .foregroundStyle(BFColors.textPrimary(for: scheme))

            if let previous = record.previousBestKg {
                Text("was \(valueLabel(previous))")
                    .font(BFTypography.caption)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textTertiary(for: scheme))
            }
        }
        .padding(.horizontal, BFSpacing.md)
        .padding(.vertical, BFSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .fill(BFColors.surfaceRaised(for: scheme))
        )
        .overlay {
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .stroke(BFColors.border(for: scheme), lineWidth: 1)
        }
    }

    private func kindLabel(_ kind: DetectedWorkoutPR.Kind) -> String {
        switch kind {
        case .estimatedOneRepMax: return "Est. 1RM"
        case .heaviestWeight: return "Heaviest"
        case .setVolume: return "Set volume"
        }
    }

    private func valueLabel(_ kilograms: Double) -> String {
        let converted = unit.convert(kilograms, from: .kg)
        return "\(BFFormat.trimmed(converted)) \(unit.rawValue)"
    }
}

// MARK: - Previews

#Preview("Strength score") {
    StrengthScoreCard(
        summary: StrengthScoreSummary(
            overallScore: 64,
            weeklyDelta: 4,
            byRegion: [.chest: 71, .back: 58, .legs: 63],
            trainedExerciseCount: 7
        ),
        theme: .fitbod
    )
    .padding(BFSpacing.pageHorizontal)
    .bfPageBackground()
    .preferredColorScheme(.dark)
}

#Preview("Empty strength score") {
    StrengthScoreCard(summary: .empty, theme: .fitbod)
        .padding(BFSpacing.pageHorizontal)
        .bfPageBackground()
        .preferredColorScheme(.dark)
}

#Preview("PR badges") {
    WorkoutPRBadgesStrip(
        prs: [
            DetectedWorkoutPR(
                exerciseName: "Bench Press",
                kind: .estimatedOneRepMax,
                newValueKg: 118,
                previousBestKg: 112
            ),
            DetectedWorkoutPR(
                exerciseName: "Back Squat",
                kind: .heaviestWeight,
                newValueKg: 150,
                previousBestKg: 145
            )
        ],
        unit: .kg
    )
    .padding(BFSpacing.pageHorizontal)
    .bfPageBackground()
    .preferredColorScheme(.dark)
}
