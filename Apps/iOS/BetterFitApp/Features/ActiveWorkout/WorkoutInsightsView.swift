import BetterFit
import Charts
import SwiftUI

struct WorkoutInsightsView: View {
    let exercises: [WorkoutSummaryExercise]
    let history: [Workout]
    let heartRate: [HealthKitService.HeartRateSample]
    let heartRateUnavailable: Bool
    let healthKitManager: HealthKitManager?
    let weightUnit: WeightUnitSetting

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let trainingHistory = WorkoutHistorySummary(workouts: history, now: .now)
        ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.sm) {
                sessionProgress
                heartRateSection
                trainingSection(trainingHistory)
                recentWorkouts(trainingHistory.recent)
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.bottom, BFSpacing.xl)
        }
    }

    // MARK: - Session progress

    private var sessionProgress: some View {
        let setsDone = exercises.reduce(0) { $0 + $1.setsDone }
        let setsPlanned = exercises.reduce(0) { $0 + $1.setsPlanned }
        let finished = exercises.filter { $0.setsDone >= $0.setsPlanned }.count
        let volume = weightUnit.convert(exercises.reduce(0) { $0 + $1.volume }, from: .kg)

        return VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFSectionRule(label: "This workout")
            BFSpecStrip(items: [
                BFSpecItem(value: "\(setsDone)/\(setsPlanned)", label: "Sets logged"),
                BFSpecItem(value: "\(finished)/\(exercises.count)", label: "Exercises"),
                BFSpecItem(
                    value: volume.formatted(.number.precision(.fractionLength(0...1))),
                    label: "Volume \(weightUnit.rawValue)"
                )
            ])
            .accessibilityIdentifier("session-progress")
            BFBar(
                progress: setsPlanned > 0 ? Double(setsDone) / Double(setsPlanned) : 0,
                color: BFColors.workoutSuccess
            )
            .accessibilityHidden(true)
        }
    }

    // MARK: - Heart rate

    private var heartRateSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFSectionRule(
                label: "Heart rate",
                trailing: heartRate.last.map { $0.date.formatted(.dateTime.hour().minute()) }
            )
            if heartRate.isEmpty {
                let status: LocalizedStringKey = heartRateUnavailable
                    ? "Heart-rate readings are unavailable."
                    : "No heart-rate readings this session."
                Text(status)
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                if let healthKitManager, healthKitManager.isAvailable, !healthKitManager.isConnected {
                    Button("Connect Apple Health") {
                        Task { await healthKitManager.requestAuthorization() }
                    }
                    .buttonStyle(.bfGhost)
                    .disabled(healthKitManager.isLoading)
                }
            } else {
                Chart(heartRate) { sample in
                    LineMark(x: .value("Time", sample.date), y: .value("BPM", sample.bpm))
                        .foregroundStyle(BFColors.accent)
                    if heartRate.count == 1 {
                        PointMark(x: .value("Time", sample.date), y: .value("BPM", sample.bpm))
                            .foregroundStyle(BFColors.accent)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) {
                        AxisValueLabel(format: .dateTime.hour().minute())
                    }
                }
                .frame(height: 124)
                .accessibilityLabel("Recent heart rate in beats per minute")
            }
        }
    }

    // MARK: - Training history

    private func trainingSection(_ history: WorkoutHistorySummary) -> some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFSectionRule(label: "Training history", trailing: "Past 7 days")
            BFSpecStrip(items: [
                BFSpecItem(value: "\(history.streak)", label: "Day streak"),
                BFSpecItem(value: "\(history.weekCount)", label: "Workouts in 7 days")
            ])
            Chart(history.week) { day in
                BarMark(
                    x: .value("Day", day.date, unit: .day),
                    y: .value("Workouts", day.count)
                )
                .foregroundStyle(BFColors.workoutSuccess)
            }
            .chartYScale(domain: 0...max(1, history.week.map(\.count).max() ?? 0))
            .chartXAxis {
                AxisMarks(values: history.week.map(\.date)) {
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .frame(height: 100)
            .accessibilityLabel("Workouts in the past seven days")
        }
    }

    private func recentWorkouts(_ workouts: [Workout]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(label: "Recent workouts")
            if workouts.isEmpty {
                Text("Completed workouts will appear here.")
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
            ForEach(workouts) { workout in
                BFLedgerRow(title: workout.name, meta: workout.date.formatted(.dateTime.day().month(.abbreviated))) {
                    BFLedgerTrailing(value: "\(workout.exercises.count)", meta: "exercises")
                }
            }
        }
    }
}
