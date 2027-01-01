import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - Live session — Ledger layout

struct ActiveSessionView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) var colorScheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue
    @AppStorage(ExerciseDemoStyle.storageKey) var exerciseDemoStyle = ExerciseDemoStyle.ink

    let betterFit: BetterFit?
    let session: ActiveSessionState
    var theme: AppTheme = .defaultTheme
    var healthKitManager: HealthKitManager?
    let onEnd: () -> Void
    var onFinishedSummary: ((WorkoutSummaryData) -> Void)? = nil
    var onCheckpoint: (() -> Void)? = nil

    @State var weight: Double = 60
    @State var reps: Int = 8
    /// Completed set indexes per exercise (supports completing any open set).
    @State var completedSetIndexes: [UUID: Set<Int>] = [:]
    /// Custom session order (supports out-of-order training + drag reorder).
    @State var orderedIDs: [UUID] = []
    /// Superset groups: exercise id → shared group id (same id = paired).
    @State var supersetGroup: [UUID: UUID] = [:]
    /// Draft text while typing so fields stay editable mid-keystroke.
    @State var draftLoad: [String: String] = [:]
    @State var draftReps: [String: String] = [:]
    @FocusState var focusedField: FieldFocus?
    @State var preferredRest = 90
    @State var startedAt = Date()
    @State var showFinish = false
    @State var showAddExercise = false
    @State var showPlateCalculator = false
    @State var replacementID: UUID?
    @State var setTypes: [UUID: [Int: SetType]] = [:]
    @State var exertionRatings: [UUID: ExertionRating] = [:]
    @State var exerciseNotes: [UUID: String] = [:]
    @State var completion: WorkoutCompletion?
    @State var heartRate: [HealthKitService.HeartRateSample] = []
    @State var heartRateUnavailable = false
    @State private var page: SessionPage = .workout

    private enum SessionPage: String {
        case workout = "Workout"
        case insights = "Insights"
    }

    enum FieldFocus: Hashable {
        case headerLoad
        case headerReps
        case setLoad(Int)
        case setReps(Int)
    }

    var workout: Workout? { betterFit?.getActiveWorkout() }
    var weightUnit: WeightUnitSetting { WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs }

    /// Exercises in the user's working order.
    var exercises: [WorkoutExercise] {
        let all = workout?.exercises ?? []
        if orderedIDs.isEmpty { return all }
        let mapped = orderedIDs.compactMap { id in all.first(where: { $0.id == id }) }
        // Append any new exercises not yet in the order list.
        let missing = all.filter { ex in !orderedIDs.contains(ex.id) }
        return mapped + missing
    }

    var current: WorkoutExercise? {
        guard exercises.indices.contains(session.exerciseIndex) else { return exercises.first }
        return exercises[session.exerciseIndex]
    }

    private var heartRateStart: Date? {
        healthKitManager?.isConnected == true ? workout?.date : nil
    }

    func isSuperset(_ id: UUID) -> Bool {
        supersetGroup[id] != nil
    }

    func supersetPartner(of id: UUID) -> UUID? {
        guard let group = supersetGroup[id] else { return nil }
        return orderedIDs.first { $0 != id && supersetGroup[$0] == group }
    }

    func supersetLabel(for id: UUID) -> String? {
        guard let group = supersetGroup[id] else { return nil }
        let members = orderedIDs.filter { supersetGroup[$0] == group }
        guard members.count >= 2, let pos = members.firstIndex(of: id) else { return "Superset" }
        return "Superset \(pos + 1)/\(members.count)"
    }

    // MARK: - View

    var body: some View {
        ZStack(alignment: .bottom) {
            BFColors.background(for: colorScheme).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Picker("Session view", selection: Binding(
                    get: { page },
                    set: { nextPage in
                        commitFocusedField()
                        focusedField = nil
                        page = nextPage
                    }
                )) {
                    Text(SessionPage.workout.rawValue).tag(SessionPage.workout)
                    Text(SessionPage.insights.rawValue).tag(SessionPage.insights)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("session-page-picker")
                .padding(.horizontal, BFSpacing.pageHorizontal)
                .padding(.bottom, BFSpacing.md)
                if page == .insights {
                    WorkoutInsightsView(
                        exercises: exerciseSummaries(),
                        history: betterFit?.getWorkoutHistory() ?? [],
                        heartRate: heartRate,
                        heartRateUnavailable: heartRateUnavailable,
                        healthKitManager: healthKitManager,
                        weightUnit: weightUnit
                    )
                } else if let current {
                    ScrollViewReader { proxy in
                        List {
                            if ExerciseDemoView.hasDemo(for: current.exercise.name) {
                                ExerciseDemoView(exerciseName: current.exercise.name, fillsWidth: true)
                                    .padding(.bottom, BFSpacing.md)
                                    .bfLedgerListRow(inset: 0)
                            }
                            exerciseHeader(current).bfLedgerListRow(inset: 0)
                            if let deadline = session.restDeadline {
                                restBar(until: deadline).bfLedgerListRow(inset: 0)
                            }
                            quickActions(current) {
                                proxy.scrollTo("session-exercises", anchor: .top)
                            }
                            .bfLedgerListRow(inset: 0)
                            setsSection(current)
                            sessionOrderSection { index in
                                jumpTo(index)
                                proxy.scrollTo("session-sets", anchor: .top)
                            }
                            finishButton
                                .padding(.bottom, BFSpacing.xxl)
                                .bfLedgerListRow(inset: 0)
                        }
                        .bfLedgerList()
                    }
                } else {
                    emptyState
                }
            }

        }
        .overlay(alignment: .bottom) {
            if let completion, focusedField == nil {
                WorkoutCompletionFeedback(completion: completion)
                    .id(completion.id)
                    .padding(.bottom, BFSpacing.sm)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if current != nil && focusedField == nil {
                dock
            }
        }
        .onAppear {
            bootstrap()
            WorkoutCompletionAudio.shared.prepare()
        }
        .interactiveDismissDisabled(focusedField != nil)
        .task(id: heartRateStart) {
            heartRate = []
            heartRateUnavailable = false
            guard let start = heartRateStart, let betterFit else { return }
            do {
                try await betterFit.healthKitService.observeWorkoutHeartRate(since: start) { readings in
                    heartRate = readings
                }
            } catch {
                if !Task.isCancelled { heartRateUnavailable = true }
            }
        }
        .task(id: session.restDeadline) {
            guard let deadline = session.restDeadline else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
            } catch {
                return
            }
            if session.restDeadline == deadline { stopRest() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    commitFocusedField()
                    focusedField = nil
                }
                .fontWeight(.semibold)
            }
        }
        .confirmationDialog("Finish workout?", isPresented: $showFinish, titleVisibility: .visible) {
            Button("Finish & save") { finish() }
            Button("Keep training", role: .cancel) {}
        }
        .sheet(isPresented: $showAddExercise, onDismiss: { replacementID = nil }) {
            AddExerciseSheet(theme: theme, isReplacing: replacementID != nil) { planned in
                addExercise(planned)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showPlateCalculator) {
            PlateCalculatorSheet(
                unit: weightUnit,
                initialWeight: weightUnit.convert(weight, from: .kg)
            ) { appliedDisplay in
                guard let we = current else { return }
                let appliedKg = WeightUnitSetting.kg.convert(appliedDisplay, from: weightUnit)
                updateSet(we: we, index: session.setIndex, load: appliedKg, reps: reps)
            }
            .presentationDetents([.large])
        }
    }
}

#Preview {
    ActiveSessionView(betterFit: BetterFit(), session: ActiveSessionState(), onEnd: {})
}
