import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

enum AppTab: String, CaseIterable {
    case workout
    case body
    case targets
    case log

    var title: String {
        switch self {
        case .workout: "Workout"
        case .body: "Body"
        case .targets: "Targets"
        case .log: "Log"
        }
    }

    var icon: String {
        switch self {
        case .workout: "dumbbell.fill"
        case .body: "figure.run"
        case .targets: "target"
        case .log: "calendar"
        }
    }
}

struct RootTabView: View {
    let betterFit: BetterFit
    let theme: AppTheme
    let isGuest: Bool
    let user: AuthenticatedUser?
    let onShowSignIn: () -> Void
    let onLogout: (() -> Void)?
    private let gymStore: GymProfileStore

    var isSupabaseConfigured: Bool = true
    @Binding var showGuestBanner: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: AppTab = .workout
    @State var activeWorkoutId: UUID?
    @State var activeSession = ActiveSessionState()
    @State private var showStopConfirmation = false
    @State var showActiveSession = false
    @State var loadedDraftScope: String?
    @State var isRestoringSession = false
    @State var hasUnrestoredDraft = false
    @State private var restoreAttempt = 0
    @State var sessionStorageError: String?
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSearch = false
    @State private var showProfile = false
    @State private var searchQuery = ""
    @State private var healthKitManager: HealthKitManager?
    @State private var planManager: WorkoutPlanManager
    @State private var summaryData: WorkoutSummaryData?
    @State private var sessionSaveFailed = false
    @State private var saveFailed = false
    @State private var showSummary = false
    @State private var isKeyboardVisible = false

    init(
        betterFit: BetterFit,
        theme: AppTheme,
        isGuest: Bool,
        user: AuthenticatedUser?,
        onShowSignIn: @escaping () -> Void,
        onLogout: (() -> Void)?,
        trainingSetup: TrainingSetup? = nil,
        gymStore: GymProfileStore = GymProfileStore(),
        isSupabaseConfigured: Bool = true,
        showGuestBanner: Binding<Bool> = .constant(false)
    ) {
        self.betterFit = betterFit
        self.theme = theme
        self.isGuest = isGuest
        self.user = user
        self.onShowSignIn = onShowSignIn
        self.onLogout = onLogout
        self.gymStore = gymStore
        self._planManager = State(initialValue: WorkoutPlanManager(
            trainingSetup: trainingSetup,
            equipment: gymStore.load().availableEquipment
        ))
        self.isSupabaseConfigured = isSupabaseConfigured
        self._showGuestBanner = showGuestBanner
    }

    private var hasActiveWorkout: Bool {
        hasUnrestoredDraft || activeWorkoutId != nil || betterFit.getActiveWorkout() != nil
    }

    /// One-yellow rule (design.md): at most one yellow fill is visible at a time.
    /// When the screen leads with a full yellow field the field owns the yellow,
    /// so the docked action renders as neutral glass. `AppTheme.quietPrimaryAction`
    /// encodes exactly this ("header took the yellow"), so the decision holds for
    /// any yellow-field screen — not a WorkoutHome special case.
    private var dockIsQuiet: Bool { theme.quietPrimaryAction }

    var body: some View {
        tabView
            .disabled(isRestoringSession)
            .task(id: "\(draftScope ?? "disabled"):\(restoreAttempt)") {
                let scope = draftScope
                let openAfterRetry = restoreAttempt > 0 && loadedDraftScope == scope
                await restoreActiveSession()
                if !Task.isCancelled, loadedDraftScope == scope, openAfterRetry,
                   betterFit.getActiveWorkout() != nil {
                    showActiveSession = true
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { checkpointActiveSession() }
            }
            .onAppear {
                if healthKitManager == nil {
                    healthKitManager = HealthKitManager(healthKitService: betterFit.healthKitService)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                guard !isKeyboardVisible else { return }
                withAnimation(.snappy(duration: 0.22)) { isKeyboardVisible = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                guard isKeyboardVisible else { return }
                withAnimation(.snappy(duration: 0.22)) { isKeyboardVisible = false }
            }
        .sheet(isPresented: $showActiveSession, onDismiss: presentWorkoutSummary) {
            NavigationStack {
                ActiveSessionView(
                    betterFit: betterFit,
                    session: activeSession,
                    theme: theme,
                    healthKitManager: healthKitManager,
                    onEnd: completeWorkout,
                    onFinishedSummary: { summaryData = $0 },
                    onCheckpoint: checkpointActiveSession
                )
                .toolbar(.hidden, for: .navigationBar)
                .alert("Could not save workout", isPresented: $sessionSaveFailed) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Your session is still open. Please try saving again.")
                }
            }
            .modifier(WorkoutProgressAlert(message: $sessionStorageError, enabled: true))
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .alert("Could not save workout", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your session is still open. Please try saving again.")
        }
        .sheet(isPresented: $showSummary, onDismiss: { summaryData = nil }) {
            if let summaryData {
                WorkoutSummaryView(data: summaryData) {
                    showSummary = false
                }
            }
        }
        .sheet(isPresented: $showSearch) {
            AppSearchView(
                theme: theme,
                betterFit: betterFit,
                query: $searchQuery,
                previousTabIcon: "xmark",
                onDismiss: { showSearch = false }
            )
        }
        .sheet(isPresented: $showProfile) {
            NavigationStack {
                ProfileView(
                    betterFit: betterFit,
                    theme: theme,
                    isGuest: isGuest,
                    user: user,
                    onShowSignIn: onShowSignIn,
                    onLogout: onLogout
                )
            }
        }
        .tint(BFColors.accentText(for: colorScheme))
        .modifier(WorkoutProgressAlert(
            message: $sessionStorageError, enabled: !showActiveSession && !showSummary
        ))
    }

    // MARK: - Tab view

    private var tabView: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                tabContent(for: tab)
                    .tabItem {
                        Label(tab.title, systemImage: tab.icon)
                    }
                    .tag(tab)
            }
        }
    }

    // MARK: - Start workout pill (standalone)

    @ViewBuilder
    private var startWorkoutDock: some View {
        if hasActiveWorkout {
            activeWorkoutControls
        } else {
            BFDockPrimaryButton(
                title: "Start workout",
                systemImage: "play.fill",
                standalone: false,
                quiet: dockIsQuiet
            ) {
                startOrResumeWorkout()
            }
            .accessibilityLabel("Start workout")
        }
    }

    @ViewBuilder
    private var activeWorkoutControls: some View {
        HStack(spacing: 10) {
            BFDockPrimaryButton(
                title: "Resume workout",
                systemImage: "play.fill",
                standalone: false,
                quiet: dockIsQuiet,
                action: startOrResumeWorkout
            )

            Button {
                showStopConfirmation = true
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(BFColors.background(for: .dark))
                    .frame(width: BFControlSize.buttonLarge, height: BFControlSize.buttonLarge)
                    .background(Circle().fill(Color.white))
                    .shadow(color: Color.black.opacity(0.28), radius: 14, y: 6)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop workout")
        }
        .confirmationDialog(
            "End workout",
            isPresented: $showStopConfirmation,
            titleVisibility: .visible
        ) {
            Button("Complete & save") { completeWorkout() }
            Button("Discard workout", role: .destructive) { cancelWorkout() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Would you like to save this workout or discard it?")
        }
    }

    // MARK: - Workout actions

    private func presentWorkoutSummary() {
        showSummary = summaryData != nil
    }

    private func completeWorkout() {
        guard loadedDraftScope == draftScope, var workout = checkpointWorkout() else {
            summaryData = nil
            sessionStorageError = "Your workout could not be saved. Please try again."
            return
        }
        checkpointActiveSession()
        workout.isCompleted = true
        workout.duration = Date.now.timeIntervalSince(workout.date)
        guard betterFit.completeWorkout(workout) else {
            summaryData = nil
            if showActiveSession {
                sessionSaveFailed = true
            } else {
                saveFailed = true
            }
            return
        }
        planManager.markDayCompleted(for: workout)
        activeWorkoutId = nil
        showActiveSession = false
        NotificationCenter.default.post(name: .workoutCompleted, object: nil)
        do {
            try draftStore?.clear()
        } catch {
            sessionStorageError = "Workout saved, but the draft could not be removed."
        }
    }

    private func cancelWorkout() {
        do {
            try draftStore?.clear()
        } catch {
            sessionStorageError = "Your workout could not be discarded. Please try again."
            return
        }
        betterFit.cancelWorkout()
        hasUnrestoredDraft = false
        activeWorkoutId = nil
        showActiveSession = false
        NotificationCenter.default.post(name: .workoutCompleted, object: nil)
    }

    private func startOrResumeWorkout() {
        selectedTab = .workout

        if hasUnrestoredDraft {
            restoreAttempt += 1
            return
        }

        if hasActiveWorkout {
            betterFit.resumeWorkout()
            NotificationCenter.default.post(name: .workoutResumed, object: activeWorkoutId)
            showActiveSession = true
            return
        }

        // Prefer today's plan (what Plan tab is showing).
        var workoutToStart: Workout
        if let todayPlan = planManager.getTodayPlan(), !todayPlan.exercises.isEmpty {
            workoutToStart = todayPlan.toWorkout()
        } else if !planManager.usesTrainingSetup, let recommended = betterFit.getRecommendedWorkout() {
            workoutToStart = recommended
        } else {
            workoutToStart = Workout(name: "Quick workout", exercises: [], date: Date())
        }

        workoutToStart.date = .now
        activeSession = ActiveSessionState()
        betterFit.startWorkout(workoutToStart)
        activeWorkoutId = workoutToStart.id
        checkpointActiveSession()
        NotificationCenter.default.post(name: .workoutStarted, object: workoutToStart.id)
        showActiveSession = true
    }

    // MARK: - Tabs

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .workout:
            NavigationStack {
                WorkoutHomeView(
                    betterFit: betterFit,
                    theme: theme,
                    healthKitManager: healthKitManager,
                    planManager: planManager,
                    gymStore: gymStore,
                    isGuest: isGuest,
                    user: user,
                    hasActiveWorkout: hasActiveWorkout,
                    onSearch: { showSearch = true },
                    onProfile: { showProfile = true },
                    onStartWorkout: startOrResumeWorkout
                )
                .toolbar(.hidden, for: .navigationBar)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !showActiveSession && !isKeyboardVisible {
                    startWorkoutDock
                        .padding(.horizontal, BFSpacing.lg)
                        .padding(.bottom, BFSpacing.sm)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        case .body:
            NavigationStack {
                RecoveryView(betterFit: betterFit, theme: theme)
            }
        case .targets:
            NavigationStack {
                TargetsView(betterFit: betterFit, theme: theme, planManager: planManager)
            }
        case .log:
            NavigationStack {
                LogView(betterFit: betterFit, theme: theme)
            }
        }
    }
}

#Preview {
    UserDefaults.standard.set(true, forKey: "betterfit.workoutHome.demoMode")
    let theme: AppTheme = .defaultTheme
    return RootTabView(
        betterFit: BetterFit(),
        theme: theme,
        isGuest: false,
        user: nil,
        onShowSignIn: {},
        onLogout: {}
    )
    .preferredColorScheme(.dark)
}
