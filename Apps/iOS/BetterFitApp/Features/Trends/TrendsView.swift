import BetterFit
import Charts
import SwiftUI

// MARK: - Trends

/// Strength score, estimated 1RM progression, weekly volume, and personal records.
///
/// Every section is computed from real logged sets. Nothing here is placeholder data:
/// when history holds no completed sets the sections say so instead of inventing a curve.
struct TrendsView: View {
    @Environment(\.colorScheme) private var colorScheme
    let theme: AppTheme
    let betterFit: BetterFit?

    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw: String = WeightUnitSetting.lbs.rawValue
    @State private var history: [Workout] = []
    @State private var selectedExercise: String?

    init(theme: AppTheme, betterFit: BetterFit? = nil) {
        self.theme = theme
        self.betterFit = betterFit
    }

    // MARK: - View

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.xxl) {
                Text("Trends")
                    .bfHeading(theme: theme, size: 36, relativeTo: .largeTitle)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))

                StrengthScoreCard(summary: scoreSummary, theme: theme)
                    .accessibilityIdentifier("trends-strength-score")

                oneRepMaxSection
                volumeSection
                recordsSection

                Spacer(minLength: 0)
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.lg)
            .padding(.bottom, 110)
        }
        .bfPageBackground()
        .accessibilityIdentifier("trends-view")
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: BetterFit.historyDidChangeNotification)) { _ in
            refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .workoutCompleted)) { _ in
            refresh()
        }
    }

    // MARK: - Data

    private var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    private var scoreSummary: StrengthScoreSummary {
        StrengthAnalytics.strengthScore(from: history)
    }

    private var trackedExercises: [String] {
        StrengthAnalytics.trackedExerciseNames(from: history)
    }

    private var activeExercise: String? {
        if let selectedExercise, trackedExercises.contains(selectedExercise) {
            return selectedExercise
        }
        return trackedExercises.first
    }

    private var oneRepMaxPoints: [OneRepMaxPoint] {
        guard let activeExercise else { return [] }
        return StrengthAnalytics.oneRepMaxProgression(for: activeExercise, in: history)
    }

    private var volumeTrend: [WeeklyVolumePoint] {
        StrengthAnalytics.weeklyVolumeTrend(from: history)
    }

    private var records: [ExercisePR] {
        StrengthAnalytics.personalRecords(from: history)
    }

    private func refresh() {
        history = betterFit?.getWorkoutHistory() ?? []
    }

    // MARK: - Estimated 1RM Section

    private var oneRepMaxSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFSectionRule(label: "Estimated 1RM", trailing: activeExercise)

            BFDSCard {
                VStack(alignment: .leading, spacing: BFSpacing.md) {
                    if trackedExercises.isEmpty {
                        emptyNote("Log a completed weighted set to chart your estimated 1RM.")
                    } else {
                        exercisePicker
                        if oneRepMaxPoints.isEmpty {
                            emptyNote("No completed weighted sets for this exercise yet.")
                        } else {
                            oneRepMaxChart
                        }
                    }
                }
            }
            .accessibilityIdentifier("trends-1rm-chart")
        }
    }

    private var exercisePicker: some View {
        Menu {
            ForEach(trackedExercises, id: \.self) { name in
                Button(name) { selectedExercise = name }
            }
        } label: {
            HStack(spacing: BFSpacing.sm) {
                Text(activeExercise ?? "Select exercise")
                    .font(BFTypography.subheadlineEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            }
            .padding(.horizontal, BFSpacing.md)
            .frame(height: BFControlSize.buttonSmall)
            .background(Capsule().fill(BFColors.surfaceRaised(for: colorScheme)))
        }
        .accessibilityIdentifier("trends-exercise-picker")
    }

    private var oneRepMaxChart: some View {
        Chart(oneRepMaxPoints) { point in
            AreaMark(
                x: .value("Date", point.date),
                y: .value("Estimated 1RM", display(point.estimated1RMKg))
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(theme.accentSurface(0.1, for: colorScheme).gradient)

            LineMark(
                x: .value("Date", point.date),
                y: .value("Estimated 1RM", display(point.estimated1RMKg))
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(theme.accent)
            .symbol(Circle().strokeBorder(lineWidth: 2))
        }
        .frame(height: 200)
        .chartYAxis {
            AxisMarks(position: .leading)
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
    }

    // MARK: - Weekly Volume Section

    private var volumeSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFSectionRule(label: "Weekly volume", trailing: volumeMeta)

            BFDSCard {
                VStack(alignment: .leading, spacing: BFSpacing.md) {
                    if volumeTrend.allSatisfy({ $0.volumeKg == 0 }) {
                        emptyNote("Completed sets in the last 8 weeks will chart your volume here.")
                    } else {
                        volumeChart
                    }
                }
            }
            .accessibilityIdentifier("trends-volume-chart")
        }
    }

    private var volumeChart: some View {
        Chart(volumeTrend) { point in
            BarMark(
                x: .value("Week", point.label),
                y: .value("Volume", display(point.volumeKg))
            )
            .foregroundStyle(theme.accent.gradient)
            .cornerRadius(4)
        }
        .frame(height: 200)
        .chartYAxis {
            AxisMarks(position: .leading)
        }
    }

    private var volumeMeta: String? {
        let sessions = volumeTrend.reduce(0) { $0 + $1.sessionCount }
        guard sessions > 0 else { return nil }
        return sessions == 1 ? "1 session" : "\(sessions) sessions"
    }

    // MARK: - Personal Records Section

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(
                label: "Personal records",
                trailing: records.isEmpty ? nil : (records.count == 1 ? "1 lift" : "\(records.count) lifts")
            )

            if records.isEmpty {
                BFLedgerRow(
                    systemImage: "trophy",
                    title: "No weighted sets logged yet",
                    meta: "Complete a weighted set to start your leaderboard."
                )
            } else {
                ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                    BFLedgerRow(
                        gutter: String(format: "%02d", index + 1),
                        gutterAccent: index == 0,
                        title: record.exerciseName,
                        meta: recordMeta(record)
                    ) {
                        BFLedgerTrailing(
                            value: loadLabel(record.bestEstimated1RMKg),
                            meta: "est. 1RM \(weightUnit.rawValue)"
                        )
                    }
                }
            }
        }
        .accessibilityIdentifier("trends-pr-list")
    }

    private func recordMeta(_ record: ExercisePR) -> String {
        let best = "\(loadLabel(record.heaviestWeightKg)) \(weightUnit.rawValue) × \(record.bestRepsAtHeaviest)"
        return "Best \(best) · \(dateLabel(record.achievedDate))"
    }

    // MARK: - Formatting

    private func display(_ kilograms: Double) -> Double {
        weightUnit.convert(kilograms, from: .kg)
    }

    private func loadLabel(_ kilograms: Double) -> String {
        BFFormat.trimmed(display(kilograms))
    }

    private func dateLabel(_ date: Date) -> String {
        let label = FrequentWorkoutEntry.relativeDateLabel(for: date)
        return label.prefix(1).uppercased() + label.dropFirst()
    }

    private func emptyNote(_ text: String) -> some View {
        Text(text)
            .font(BFTypography.footnote)
            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    TrendsView(theme: .fitbod)
}
