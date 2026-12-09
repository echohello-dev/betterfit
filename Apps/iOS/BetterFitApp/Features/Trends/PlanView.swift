import BetterFit
import Charts
import SwiftUI

// MARK: - Plan View

struct PlanView: View {
    @Environment(\.colorScheme) var colorScheme
    let betterFit: BetterFit
    let theme: AppTheme
    let planManager: WorkoutPlanManager

    @State private var map: BodyMapRecovery = .init()
    @State private var showExercisePicker = false
    @State private var selectedDayIndex: Int = 0
    @State private var showAdjustSetsSheet = false
    @State private var exerciseToAdjust: PlannedExercise?

    // MARK: - Computed Properties

    private var weekDays: [WorkoutPlanDay] {
        planManager.getCurrentWeekDays()
    }

    private var selectedPlanDay: WorkoutPlanDay? {
        guard weekDays.indices.contains(selectedDayIndex) else { return nil }
        return weekDays[selectedDayIndex]
    }

    private var plannedExercises: [PlannedExercise] {
        selectedPlanDay?.exercises ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                weekStripWithStats

                selectedDaySection

                compactRecoveryRow

                Spacer(minLength: BFSpacing.xxl)
            }
            .padding(20)
        }
        .bfPageBackground()
        .navigationTitle("Plan")
        .sheet(isPresented: $showExercisePicker) {
            ExercisePickerView(theme: theme, usageByName: exerciseUsage) { exercises in
                addExercises(exercises)
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showAdjustSetsSheet) {
            if let exercise = exerciseToAdjust {
                AdjustSetsSheet(theme: theme, exercise: exercise) { updated in
                    if let date = selectedPlanDay?.date,
                        let index = plannedExercises.firstIndex(where: { $0.id == exercise.id })
                    {
                        var exercises = plannedExercises
                        exercises[index] = updated
                        planManager.updateExercises(for: date, exercises: exercises)
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .onAppear {
            refresh()
            if let todayIndex = weekDays.firstIndex(where: { $0.isToday }) {
                selectedDayIndex = todayIndex
            }
        }
    }

    // MARK: - Week Strip with Stats

    private var weekStripWithStats: some View {
        VStack(spacing: 16) {
            // Week selector
            HStack(spacing: 6) {
                ForEach(Array(weekDays.enumerated()), id: \.element.id) { index, day in
                    compactDayButton(day, index: index)
                }
            }

            // Inline stats row
            HStack(spacing: 0) {
                inlineStat(value: "4/5", label: "workouts")
                Spacer(minLength: 0)
                inlineStat(value: "12.4K", label: "lbs lifted")
                Spacer(minLength: 0)
                inlineStat(value: "3.2h", label: "trained")
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func compactDayButton(_ day: WorkoutPlanDay, index: Int) -> some View {
        let isSelected = index == selectedDayIndex
        let hasWorkout = day.workoutType != nil || !day.exercises.isEmpty

        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedDayIndex = index
            }
        } label: {
            VStack(spacing: 4) {
                Text(day.dayOfWeek.prefix(1))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(day.isToday ? theme.accent : BFColors.textSecondary(for: colorScheme))

                ZStack {
                    Circle()
                        .fill(isSelected ? theme.accent : Color.clear)
                        .frame(width: 32, height: 32)

                    if day.isToday && !isSelected {
                        Circle()
                            .stroke(theme.accent, lineWidth: 2)
                            .frame(width: 32, height: 32)
                    }

                    Text("\(day.dayNumber)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isSelected ? .white : .primary)
                }

                // Workout indicator dot
                Circle()
                    .fill(hasWorkout ? theme.accent : BFColors.border(for: colorScheme))
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func inlineStat(value: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        }
    }

    // MARK: - Selected Day Section

    private var selectedDaySection: some View {
        let dayName =
            selectedPlanDay?.isToday == true
            ? "Today"
            : (selectedPlanDay?.fullDayName ?? "")

        return VStack(alignment: .leading, spacing: 12) {
            // Day header with add button
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(dayName)
                        .font(.title3.weight(.bold))

                    if let workoutType = selectedPlanDay?.workoutType {
                        Text(workoutType.rawValue)
                            .font(.caption)
                            .foregroundStyle(theme.accent)
                    } else if selectedPlanDay?.isRest == true {
                        Text("Rest Day")
                            .font(.caption)
                            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    }
                }

                Spacer(minLength: 0)

                Button {
                    showExercisePicker = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(theme.accent)
                }
            }

            // Exercises or empty state
            if plannedExercises.isEmpty {
                emptyDayCard
            } else {
                exercisesList
            }
        }
    }

    private var emptyDayCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "list.bullet.clipboard")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(theme.accentSurface(0.5, for: colorScheme))

            VStack(spacing: 4) {
                Text("No exercises planned")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))

                Text("Add the exercises you want to train this day.")
                    .font(.caption)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    .multilineTextAlignment(.center)
            }

            Button {
                showExercisePicker = true
            } label: {
                Text("Add exercises")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: BFRadius.button, style: .continuous)
                            .fill(theme.accent)
                    )
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .background {
            RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                .fill(BFColors.surface(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                        .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                }
        }
    }

    private var exercisesList: some View {
        UnifiedExerciseTimeline(
            exercises: plannedExercises,
            selectedIndex: nil,
            theme: theme,
            showHeader: false,
            headerTitle: "",
            onSelect: { _ in },
            onDelete: { index in
                if let date = selectedPlanDay?.date {
                    withAnimation {
                        planManager.removeExercise(at: index, from: date)
                    }
                }
            },
            onReplace: { _ in },
            onSuperset: { _ in },
            onComplete: nil,
            onMove: { indices, newOffset in
                if let date = selectedPlanDay?.date {
                    withAnimation {
                        planManager.moveExercise(from: indices, to: newOffset, on: date)
                    }
                }
            },
            onAdd: { showExercisePicker = true },
            onAdjustSets: { index in
                exerciseToAdjust = plannedExercises[index]
                showAdjustSetsSheet = true
            }
        )
        .frame(height: CGFloat(min(plannedExercises.count, 5)) * 88)
    }

    // MARK: - Compact Recovery Row

    private var compactRecoveryRow: some View {
        let overall = betterFit.bodyMapManager.getOverallRecoveryPercentage()

        return HStack(spacing: 12) {
            BodyMapCompanion(regions: map.regions, size: 52)

            VStack(alignment: .leading, spacing: 2) {
                Text("Recovery · \(Int(overall))%")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))

                Text(recoveryHeadline(overall))
                    .font(.caption.weight(.semibold))
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                ForEach(BodyRegion.allCases.filter { $0 != .other }.prefix(6), id: \.self) {
                    region in
                    let status =
                        map.regions[region]
                        ?? betterFit.bodyMapManager.getRecoveryStatus(for: region)
                    BFRecoveryDot(status: status, size: 8)
                }
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                .fill(BFColors.surface(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                        .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                }
        }
    }

    // MARK: - Helpers

    private func recoveryHeadline(_ overall: Double) -> String {
        switch overall {
        case 0..<35: return "Rest recommended"
        case 35..<70: return "Moderate intensity"
        default: return "Ready to push"
        }
    }

    private func refresh() {
        map = betterFit.bodyMapManager.getRecoveryMap()
    }

    private var exerciseUsage: [String: Int] {
        betterFit.getWorkoutHistory().flatMap(\.exercises).reduce(into: [:]) { counts, entry in
            counts[entry.exercise.name.lowercased(), default: 0] += 1
        }
    }

    private func addExercises(_ exercises: [SelectableExercise]) {
        guard let selectedDay = selectedPlanDay else { return }
        for exercise in exercises {
            let newExercise = PlannedExercise(
                name: exercise.name,
                category: exercise.category,
                sets: 3,
                reps: "8-12",
                targetWeight: nil,
                muscleGroups: exercise.muscleGroups,
                equipmentRequired: exercise.template.equipmentRequired
            )
            planManager.addExercise(newExercise, to: selectedDay.date)
        }
    }
}

#Preview {
    UserDefaults.standard.set(true, forKey: "betterfit.workoutHome.demoMode")
    return NavigationStack {
        PlanView(betterFit: BetterFit(), theme: .fitbod, planManager: WorkoutPlanManager())
    }
}
