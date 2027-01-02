import BetterFit
import SwiftUI

// MARK: - Log — streak, consistency, workout history ledger

struct LogView: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue

    let betterFit: BetterFit
    let theme: AppTheme

    @State private var history: [Workout] = []
    @State private var streak: Int = 0
    @State private var showAddPast = false

    private var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    private var currentMonthTitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM"
        return formatter.string(from: Date())
    }

    private var monthSections: [WorkoutLogFormatting.MonthSection] {
        WorkoutLogFormatting.groupByMonth(history)
    }

    private var trainedSessions: [Workout] {
        history.filter(\.earnsTrainingCredit)
    }

    private var streakDates: Set<Date> {
        guard streak > 0 else { return [] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let workoutDays = Set(trainedSessions.map { cal.startOfDay(for: $0.date) })
        guard let anchor = workoutDays.contains(today)
            ? today
            : cal.date(byAdding: .day, value: -1, to: today),
            workoutDays.contains(anchor)
        else {
            return []
        }
        var active: Set<Date> = []
        var cursor = anchor
        for _ in 0..<streak {
            if workoutDays.contains(cursor) {
                active.insert(cursor)
            }
            guard let previous = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return active
    }

    private var heatmapValues: [Int] {
        var values = Array(repeating: 0, count: 26 * 7)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for workout in trainedSessions {
            let day = cal.startOfDay(for: workout.date)
            let daysAgo = cal.dateComponents([.day], from: day, to: today).day ?? 0
            guard daysAgo >= 0, daysAgo < values.count else { continue }
            let idx = values.count - 1 - daysAgo
            values[idx] = min(4, values[idx] + 1)
        }
        return values
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BFReadout(
                    value: "\(streak)",
                    unit: "days",
                    label: "Current streak",
                    note: streakNote
                )

                BFSectionRule(label: "Consistency", trailing: "26 weeks")
                LogContributionHeatmap(values: heatmapValues)
                    .padding(.vertical, 4)

                historySections

                BFAddRow(label: "Log a past workout") {
                    showAddPast = true
                }

                allTimeSection
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.bottom, 110)
        }
        .bfBackground(theme: theme)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Log")
                    .font(BFTypography.screenTitle)
                    .tracking(BFTypography.displayTracking)
            }
        }
        .sheet(isPresented: $showAddPast) {
            LogPastWorkoutSheet(betterFit: betterFit, theme: theme) {
                refreshHistory()
            }
            .presentationDetents([.large])
        }
        .onAppear {
            refreshHistory()
        }
        .onReceive(NotificationCenter.default.publisher(for: BetterFit.historyDidChangeNotification)) { _ in
            refreshHistory()
        }
        .onReceive(NotificationCenter.default.publisher(for: .workoutCompleted)) { _ in
            refreshHistory()
        }
    }

    // MARK: - History Sections

    @ViewBuilder
    private var historySections: some View {
        if monthSections.isEmpty {
            BFSectionRule(label: currentMonthTitle, trailing: "0 sessions")
            BFEmptyState(
                systemImage: "calendar",
                title: "No workouts logged yet",
                message: "Completed workouts show up here. Tap any session to inspect sets, weights, and volume."
            )
            .accessibilityIdentifier("log-empty-state")
        } else {
            let activeStreakDays = streakDates
            ForEach(monthSections) { section in
                BFSectionRule(
                    label: section.title,
                    trailing: section.sessionCountLabel
                )
                ForEach(section.workouts) { workout in
                    sessionLink(workout, activeStreakDays: activeStreakDays)
                }
            }
        }
    }

    private func sessionLink(_ workout: Workout, activeStreakDays: Set<Date>) -> some View {
        let cal = Calendar.current
        let day = cal.component(.day, from: workout.date)
        let startOfDay = cal.startOfDay(for: workout.date)
        let isToday = cal.isDateInToday(workout.date)
        let inStreak = activeStreakDays.contains(startOfDay)
        let meta = WorkoutLogFormatting.sessionRowMeta(for: workout)
        let volume = WorkoutLogFormatting.compactVolume(
            kilograms: workout.completedVolumeKilograms,
            unit: weightUnit
        )

        return NavigationLink {
            WorkoutLogDetailView(workout: workout, theme: theme)
        } label: {
            LogSessionRow(
                day: day,
                name: workout.name,
                meta: meta,
                volume: volume,
                unitLabel: weightUnit.rawValue,
                isToday: isToday,
                inStreak: inStreak
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(sessionAccessibilityLabel(workout: workout, meta: meta, volume: volume))
        .accessibilityHint("Opens saved workout details")
        .accessibilityIdentifier("log-workout-row-\(workout.id.uuidString)")
    }

    // MARK: - All-Time Stats

    private var allTimeSection: some View {
        let totalDuration = WorkoutLogFormatting.totalDuration(history.totalValidDuration)
        let totalVolume = WorkoutLogFormatting.compactVolume(
            kilograms: history.totalCompletedVolumeKilograms,
            unit: weightUnit
        )

        return Group {
            BFSectionRule(label: "All time")

            BFLedgerRow(systemImage: "dumbbell.fill", title: "Sessions") {
                BFLedgerTrailing(value: "\(history.count)")
                    .accessibilityIdentifier("log-total-sessions-value")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("log-total-sessions")

            BFLedgerRow(systemImage: "scalemass.fill", title: "Volume lifted") {
                BFLedgerTrailing(
                    value: totalVolume ?? "—",
                    meta: totalVolume == nil ? nil : weightUnit.rawValue
                )
                .accessibilityIdentifier("log-total-volume-value")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("log-total-volume")

            BFLedgerRow(systemImage: "clock.fill", title: "Time training") {
                BFLedgerTrailing(value: totalDuration.value, meta: totalDuration.unit)
                    .accessibilityIdentifier("log-total-time-value")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("log-total-time")
        }
    }

    // MARK: - Data & Helpers

    private func refreshHistory() {
        let loaded = betterFit.getWorkoutHistory().sorted { $0.date > $1.date }
        history = loaded
        if loaded.isEmpty {
            streak = betterFit.socialManager.getCurrentStreak()
        } else {
            streak = WorkoutHistorySummary(workouts: loaded, now: Date()).streak
        }
    }

    private var streakNote: String {
        if streak == 0 {
            return "Start a session today to open a new run."
        }
        return "Keep going. Consistency compounds — one session at a time."
    }

    private func sessionAccessibilityLabel(
        workout: Workout,
        meta: String,
        volume: String?
    ) -> String {
        let dateText = workout.date.formatted(.dateTime.day().month(.abbreviated))
        if let volume {
            return "\(workout.name), \(dateText), \(meta), \(volume) \(weightUnit.rawValue)"
        }
        return "\(workout.name), \(dateText), \(meta)"
    }
}

// MARK: - Session Row

private struct LogSessionRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let day: Int
    let name: String
    let meta: String
    let volume: String?
    let unitLabel: String
    let isToday: Bool
    let inStreak: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .fill(inStreak ? BFColors.accent : Color.clear)
                    .frame(width: 32, height: 32)
                Text("\(day)")
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(
                        inStreak
                            ? BFColors.accentInk
                            : isToday
                            ? BFColors.accentText(for: colorScheme)
                            : BFColors.textTertiary(for: colorScheme)
                    )
            }
            .frame(width: 32)

            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    .lineLimit(2)

                Text(meta)
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if let volume {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(volume)
                            .font(BFTypography.subheadlineEmphasis)
                            .monospacedDigit()
                            .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                        Text(unitLabel)
                            .font(BFTypography.caption)
                            .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            }
        }
        .padding(.vertical, 14)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BFColors.separator(for: colorScheme))
                .frame(height: 1)
        }
    }
}

// MARK: - Compact contribution heatmap (Log)

private struct LogContributionHeatmap: View {
    let values: [Int]
    var cell: CGFloat = 9
    var gap: CGFloat = 3
    @Environment(\.colorScheme) private var scheme

    private let rows = 7

    var body: some View {
        let cols = max(1, Int(ceil(Double(values.count) / Double(rows))))
        HStack(spacing: gap) {
            ForEach(0..<cols, id: \.self) { col in
                VStack(spacing: gap) {
                    ForEach(0..<rows, id: \.self) { row in
                        let idx = col * rows + row
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(BFColors.heat(level: idx < values.count ? values[idx] : 0, for: scheme))
                            .frame(width: cell, height: cell)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("Training consistency heatmap")
    }
}

#Preview {
    NavigationStack {
        LogView(betterFit: BetterFit(), theme: .defaultTheme)
    }
    .preferredColorScheme(.dark)
}
