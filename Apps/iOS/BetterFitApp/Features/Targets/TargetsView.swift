import BetterFit
import SwiftUI

// MARK: - Targets — weekly goals, week plan, streak, records

struct TargetsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue
    let betterFit: BetterFit
    let theme: AppTheme
    var planManager: WorkoutPlanManager?

    @State private var history: [Workout]?
    @State private var loadedStreakCurrent: Int?
    @State private var loadedStreakBest: Int?

    private var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    // MARK: - Data

    private var currentHistory: [Workout] {
        history ?? betterFit.getWorkoutHistory()
    }

    private var summary: WeeklyTargetsSummary {
        WeeklyTargetsSummary(
            workouts: currentHistory,
            plannedWorkoutsThisWeek: plannedWorkouts
        )
    }

    private var workoutsDone: Int {
        summary.workoutsDone
    }

    private var plannedWorkouts: Int {
        weekDays.filter { $0.workoutType != nil || !$0.exercises.isEmpty }.count
    }

    private var workoutsTarget: Int? {
        summary.workoutsTarget
    }

    private var weekVolumeK: Double {
        summary.weekVolumeKilograms / 1000
    }

    private var weekTimeH: Double {
        summary.weekDurationSeconds / 3600
    }

    private var volumeTargetK: Double? {
        summary.trailingAverageVolumeKilograms.map { $0 / 1000 }
    }

    private var timeTargetH: Double? {
        summary.trailingAverageDurationSeconds.map { $0 / 3600 }
    }

    private var hasLoadData: Bool {
        summary.hasLoadData
    }

    private var hasDurationData: Bool {
        summary.hasDurationData
    }

    private var streakCurrent: Int {
        loadedStreakCurrent ?? betterFit.socialManager.getCurrentStreak()
    }

    private var streakBest: Int {
        max(loadedStreakBest ?? betterFit.socialManager.getLongestStreak(), streakCurrent)
    }

    private var weekDays: [WorkoutPlanDay] {
        planManager?.getCurrentWeekDays() ?? []
    }

    // MARK: - Weekly targets

    private struct WeeklyTarget {
        let label: String
        let value: Double
        let target: Double?
        let unit: String
    }

    private var targets: [WeeklyTarget] {
        var rows = [
            WeeklyTarget(
                label: "Workouts",
                value: Double(workoutsDone),
                target: workoutsTarget.map { Double($0) },
                unit: ""
            )
        ]
        if hasLoadData {
            rows.append(WeeklyTarget(
                label: "Volume",
                value: weekVolumeK,
                target: volumeTargetK,
                unit: "k"
            ))
        }
        if hasDurationData {
            rows.append(WeeklyTarget(
                label: "Time",
                value: weekTimeH,
                target: timeTargetH,
                unit: "h"
            ))
        }
        return rows
    }

    private var targetsSectionMeta: String {
        let fromPlan = plannedWorkouts > 0
        let fromAverage = volumeTargetK != nil
            || timeTargetH != nil
            || (!fromPlan && workoutsTarget != nil)
        switch (fromPlan, fromAverage) {
        case (true, true): return "Goals from your plan and 4-week averages"
        case (true, false): return "Goals from your plan"
        case (false, true): return "Goals from your 4-week averages"
        default: return "This week so far"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                weekSlab

                VStack(alignment: .leading, spacing: 0) {
                    BFSectionRule(label: "Weekly targets", trailing: targetsSectionMeta)
                    ForEach(Array(targets.enumerated()), id: \.offset) { _, item in
                        targetRow(item)
                    }

                    if !weekDays.isEmpty {
                        BFSectionRule(label: "The week", trailing: "Mon–Sun")
                        ForEach(weekDays) { day in
                            weekDayRow(day)
                        }
                    }

                    BFSectionRule(label: "Strength & Trends")
                    NavigationLink {
                        TrendsView(theme: theme, betterFit: betterFit)
                    } label: {
                        StrengthScoreCard(workouts: currentHistory, theme: theme)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("targets-open-trends")
                    .padding(.vertical, BFSpacing.sm)

                    BFSectionRule(label: "Streak")
                    BFLedgerRow(
                        systemImage: "flame.fill",
                        title: "Current streak",
                        meta: "Best is \(streakBest) days"
                    ) {
                        BFLedgerTrailing(value: "\(streakCurrent) days")
                    }

                    recordsSection
                }
                .padding(.horizontal, BFSpacing.pageHorizontal)
                .padding(.bottom, 110)
            }
        }
        .bfBackground(theme: theme)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Targets")
                    .font(BFTypography.screenTitle)
                    .tracking(BFTypography.displayTracking)
            }
        }
        .onAppear {
            refreshData()
        }
        .onReceive(NotificationCenter.default.publisher(for: BetterFit.historyDidChangeNotification)) { _ in
            refreshData()
        }
        .onReceive(NotificationCenter.default.publisher(for: .workoutCompleted)) { _ in
            refreshData()
        }
    }

    private func refreshData() {
        history = betterFit.getWorkoutHistory()
        loadedStreakCurrent = betterFit.socialManager.getCurrentStreak()
        loadedStreakBest = betterFit.socialManager.getLongestStreak()
    }

    @ViewBuilder
    private var recordsSection: some View {
        let topRecords = Array(StrengthAnalytics.personalRecords(from: currentHistory).prefix(3))
        BFSectionRule(
            label: "Personal records",
            trailing: topRecords.isEmpty ? nil : "\(topRecords.count) top lifts"
        )
        if topRecords.isEmpty {
            BFLedgerRow(
                systemImage: "medal.fill",
                title: "Keep training",
                meta: "Personal records appear here"
            ) {
                EmptyView()
            }
        } else {
            ForEach(topRecords) { record in
                let displayWeight = weightUnit.convert(record.heaviestWeightKg, from: .kg)
                let est1RM = weightUnit.convert(record.bestEstimated1RMKg, from: .kg)
                BFLedgerRow(
                    systemImage: "medal.fill",
                    title: record.exerciseName,
                    meta: "Best \(BFFormat.trimmed(displayWeight)) \(weightUnit.rawValue) × \(record.bestRepsAtHeaviest)"
                ) {
                    BFLedgerTrailing(
                        value: BFFormat.trimmed(est1RM),
                        meta: "est 1RM \(weightUnit.rawValue)"
                    )
                }
            }
        }
    }

    // MARK: - Slab

    private var weekSlab: some View {
        BFSlab {
            VStack(alignment: .leading, spacing: 0) {
                BFEyebrow(text: "This week", color: BFColors.identityInk.opacity(0.6))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(workoutsDone)")
                        .font(BFTypography.readout)
                        .foregroundStyle(BFColors.identityInk)
                        .accessibilityIdentifier("targets-workouts-done")
                    if let workoutsTarget {
                        Text("/ \(workoutsTarget)")
                            .font(BFTypography.screenTitle)
                            .monospacedDigit()
                            .foregroundStyle(BFColors.identityInk.opacity(0.5))
                    }
                }
                .padding(.top, 10)

                Text(slabMessage)
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.identityInk)
                    .padding(.top, 14)
                    .fixedSize(horizontal: false, vertical: true)

                if let workoutsTarget {
                    HStack(spacing: 5) {
                        ForEach(0..<workoutsTarget, id: \.self) { index in
                            Rectangle()
                                .fill(index < workoutsDone ? BFColors.identityInk : BFColors.identityInk.opacity(0.22))
                                .frame(height: 8)
                        }
                    }
                    .padding(.top, 18)
                }
            }
        }
    }

    private var slabMessage: String {
        guard let workoutsTarget else {
            return "Workouts done this week."
        }
        let left = max(0, workoutsTarget - workoutsDone)
        if left == 0 {
            return "Weekly goal reached. Good work."
        }
        if left == 1 {
            return "Workouts done. One more reaches your goal."
        }
        return "Workouts done. \(left) more reach your goal."
    }

    // MARK: - Target row

    private func targetRow(_ item: WeeklyTarget) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(item.label)
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                Spacer()
                Text(BFFormat.trimmed(item.value) + item.unit)
                    .font(BFTypography.subheadlineEmphasis)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                if let target = item.target {
                    Text("/ \(BFFormat.trimmed(target))\(item.unit)")
                        .font(BFTypography.footnote)
                        .monospacedDigit()
                        .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                }
            }
            if let target = item.target, target > 0 {
                let pct = item.value / target
                BFBar(progress: pct)
                Text("\(Int((pct * 100).rounded()))% of the week")
                    .font(BFTypography.caption)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BFColors.separator(for: colorScheme))
                .frame(height: 1)
        }
    }

    // MARK: - Week day

    private func weekDayRow(_ day: WorkoutPlanDay) -> some View {
        let name: String = {
            if day.isRest { return "Rest" }
            if let type = day.workoutType { return type.rawValue }
            if day.exercises.isEmpty { return "Rest" }
            return "Session"
        }()
        let isRest = day.isScheduledRest
        let isCompleted = summary.isPlanDayCompleted(
            date: day.date,
            markedCompleted: day.isCompleted,
            isRest: isRest
        )
        let meta: String = {
            if day.isToday {
                return isCompleted ? "Today · Completed" : "Today"
            }
            if isCompleted { return "Completed" }
            return isRest ? "Scheduled rest" : "Scheduled"
        }()
        return BFLedgerRow(
            gutter: dayLabel(day.date),
            gutterAccent: day.isToday,
            title: name,
            meta: meta,
            dim: isRest && !isCompleted
        ) {
            if isCompleted {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(BFColors.accentText(for: colorScheme))
                    .accessibilityLabel("Completed")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(
            day.isToday ? "targets-week-day-today" : "targets-week-day-\(dayLabel(day.date))"
        )
    }

    private func dayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EE"
        return String(formatter.string(from: date).prefix(2)).uppercased()
    }

}

#Preview {
    NavigationStack {
        TargetsView(betterFit: BetterFit(), theme: .defaultTheme)
    }
    .preferredColorScheme(.dark)
}
