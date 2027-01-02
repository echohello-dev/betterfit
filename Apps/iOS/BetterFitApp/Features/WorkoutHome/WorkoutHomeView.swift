import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - Plan (Workout tab) — Ledger layout

struct WorkoutHomeView: View {
    @Environment(\.colorScheme) var colorScheme
    @AppStorage(ExerciseDemoStyle.storageKey) var exerciseDemoStyle = ExerciseDemoStyle.ink
    @ObservedObject var supersets = BFSupersetStore.shared

    let betterFit: BetterFit
    let theme: AppTheme
    let healthKitManager: HealthKitManager?
    let planManager: WorkoutPlanManager?
    let gymStore: GymProfileStore
    let isGuest: Bool
    let user: AuthenticatedUser?
    let hasActiveWorkout: Bool
    let demoModeOverride: Bool?
    var onSearch: () -> Void = {}
    var onProfile: () -> Void = {}
    var onStartWorkout: () -> Void = {}

    @State var exercises: [PlannedExercise] = []
    @State var sessionName = "Pull Day"
    @State var workoutType: WorkoutType? = .pull
    @State var source = "suggested"
    @State var showAddExercise = false
    @State var showGym = false
    @State var showCustomizer = false
    @State var gymProfiles: GymProfileSet
    @State var selectedExercise: PlannedExercise?
    @State var workoutPreview: WorkoutPreview?
    @State private var startAfterPreviewDismisses = false
    @State var historyRevision = 0
    /// When set, the add-exercise sheet swaps this exercise in place (Replace flow).
    @State var replaceTargetId: UUID?
    #if DEBUG
        @AppStorage("betterfit.workoutHome.demoMode") var demoModeEnabled = false
    #else
        var demoModeEnabled: Bool { false }
    #endif

    var isDemoModeActive: Bool {
        if let demoModeOverride { return demoModeOverride }
        if ProcessInfo.processInfo.arguments.contains("DEMO_MODE") { return true }
        return demoModeEnabled
    }

    init(
        betterFit: BetterFit,
        theme: AppTheme,
        healthKitManager: HealthKitManager? = nil,
        planManager: WorkoutPlanManager? = nil,
        gymStore: GymProfileStore = GymProfileStore(),
        isGuest: Bool = false,
        user: AuthenticatedUser? = nil,
        hasActiveWorkout: Bool = false,
        demoMode: Bool? = nil,
        onSearch: @escaping () -> Void = {},
        onProfile: @escaping () -> Void = {},
        onStartWorkout: @escaping () -> Void = {}
    ) {
        self.betterFit = betterFit
        self.theme = theme
        self.healthKitManager = healthKitManager
        self.planManager = planManager
        self.gymStore = gymStore
        self._gymProfiles = State(initialValue: gymStore.load())
        self.isGuest = isGuest
        self.user = user
        self.hasActiveWorkout = hasActiveWorkout
        self.demoModeOverride = demoMode
        self.onSearch = onSearch
        self.onProfile = onProfile
        self.onStartWorkout = onStartWorkout
    }

    // MARK: - Derived

    var todayPlan: WorkoutPlanDay? {
        planManager?.getTodayPlan()
    }

    var plannedMinutes: Int {
        if let targetDuration = todayPlan?.targetDurationMinutes {
            return targetDuration
        }
        return max(20, exercises.count * 6)
    }

    var muscleCount: Int {
        Set(exercises.flatMap(\.muscleGroups)).count
    }

    var dateLabel: String {
        Date.now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    var initials: String {
        let name = user?.email?.prefix(2) ?? (isGuest ? "GU" : "BF")
        return String(name).uppercased()
    }

    var eyebrow: String {
        let type = workoutType?.rawValue ?? "Train"
        return "Today · \(type)"
    }

    var suggestedSessions: [HomeSessionOption] {
        buildSuggestedSessions()
    }

    var frequentSessions: [HomeSessionOption] {
        buildFrequentSessions()
    }

    var otherSessionOptions: [HomeSessionOption] {
        source == "suggested" ? suggestedSessions : frequentSessions
    }

    // MARK: - Body

    var body: some View {
        List {
            header.bfLedgerListRow(inset: 0)
            quickActions
                .padding(.top, 14)
                .padding(.bottom, 4)
                .bfLedgerListRow(inset: 0)
            workList
            if !hasActiveWorkout {
                // Keep the last session reachable above the floating Start button at rest.
                otherSessions
                    .padding(.bottom, BFControlSize.buttonLarge + BFSpacing.sm)
                    .bfLedgerListRow()
            }
        }
        .bfLedgerList()
        .bfBackground(theme: theme)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            topBar
        }
        .onAppear(perform: loadPlan)
        .onReceive(NotificationCenter.default.publisher(for: BetterFit.historyDidChangeNotification)) { event in
            guard event.object as? BetterFit === betterFit else { return }
            historyRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .workoutCompleted)) { _ in
            historyRevision += 1
        }
        .sheet(isPresented: $showAddExercise, onDismiss: { replaceTargetId = nil }) {
            AddExerciseSheet(theme: theme, isReplacing: replaceTargetId != nil) { planned in
                if let targetId = replaceTargetId {
                    guard let targetIndex = exercises.firstIndex(where: { $0.id == targetId }) else { return }
                    BFSupersetStore.shared.unlink(targetId)
                    exercises[targetIndex] = planned
                } else {
                    exercises.append(planned)
                }
                persistExercises()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showGym) {
            GymSettingsView(profiles: $gymProfiles, store: gymStore) { equipment in
                betterFit.equipmentSwapManager.setAvailableEquipment(equipment)
                planManager?.updateEquipment(equipment)
                loadPlan()
            }
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showCustomizer) {
            WorkoutCustomizerSheet(
                betterFit: betterFit,
                availableEquipment: gymProfiles.active.equipment,
                initialDuration: plannedMinutes
            ) { generated in
                applyGeneratedWorkout(generated)
            }
            .presentationDetents([.large])
        }
        .sheet(item: $selectedExercise, onDismiss: {
            if replaceTargetId != nil { showAddExercise = true }
        }) { exercise in
            ExerciseDetailSheet(
                exercise: exercise,
                theme: theme,
                onDelete: {
                    remove(exercise)
                    selectedExercise = nil
                },
                onReplace: {
                    // Swap this exercise in place via the add-exercise picker.
                    replaceTargetId = exercise.id
                    selectedExercise = nil
                },
                onSuperset: {
                    // Pair with the next row (or the previous one at the end),
                    // matching the work-list swipe/context-menu behaviour.
                    guard let exerciseIndex = exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
                    if exerciseIndex + 1 < exercises.count {
                        pairSuperset(currentIndex: exerciseIndex, withIndex: exerciseIndex + 1)
                    } else if exerciseIndex > 0 {
                        pairSuperset(currentIndex: exerciseIndex - 1, withIndex: exerciseIndex)
                    }
                },
                onUpdate: { updated in
                    if let exerciseIndex = exercises.firstIndex(where: { $0.id == exercise.id }) {
                        exercises[exerciseIndex] = updated
                        persistExercises()
                    }
                }
            )
            .presentationDetents([.large])
        }
        .sheet(item: $workoutPreview, onDismiss: startWorkoutAfterPreview) { preview in
            WorkoutPreviewScreen(
                theme: theme,
                workout: preview,
                onAdopt: { replaceWorkoutPreview(preview) },
                onStart: {
                    replaceWorkoutPreview(preview)
                    startAfterPreviewDismisses = true
                }
            )
        }
    }

    private func startWorkoutAfterPreview() {
        guard startAfterPreviewDismisses else { return }
        startAfterPreviewDismisses = false
        onStartWorkout()
    }
}
#Preview {
    NavigationStack {
        WorkoutHomeView(betterFit: BetterFit(), theme: .defaultTheme, demoMode: true)
    }
    .preferredColorScheme(.dark)
}
