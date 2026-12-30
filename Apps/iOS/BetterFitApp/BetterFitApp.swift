import BetterFit
import SwiftUI

@main
struct BetterFitApp: App {
    @StateObject private var authService: AuthService
    @State private var betterFit: BetterFit?
    @State private var needsAccountSetup = false
    @State private var betterFitScope: TrainingSetupScope?
    @State private var showSignIn = false
    @State private var showConfigWarning = true

    @AppStorage(AppTheme.storageKey) private var storedTheme: String = AppTheme.defaultTheme
        .rawValue
    @AppStorage(AppearancePreference.storageKey) private var storedAppearance: String =
        AppearancePreference.defaultPreference.rawValue
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    private let config: AppConfiguration
    private let testOnboardingID: String?
    private let setupDefaults: UserDefaults
    private let gymStore: GymProfileStore
    private let isDemoMode: Bool
    private let authRedirectURL = URL(string: "betterfit://auth/callback")!

    init() {
        // Check for UI testing and demo mode
        let args = ProcessInfo.processInfo.arguments
        let testOnboardingID = args.contains("UI_TESTING")
            ? ProcessInfo.processInfo.environment["BETTERFIT_UI_TEST_ONBOARDING_ID"] : nil
        self.testOnboardingID = testOnboardingID
        let setupDefaults = testOnboardingID.flatMap { UserDefaults(suiteName: "BetterFit.onboarding.\($0)") }
            ?? .standard
        self.setupDefaults = setupDefaults
        self.gymStore = GymProfileStore(defaults: setupDefaults)
        _hasCompletedOnboarding = AppStorage(wrappedValue: false, "hasCompletedOnboarding", store: setupDefaults)
        self.isDemoMode = args.contains("DEMO_MODE") || args.contains("UI_TESTING")
        // Load application configuration from environment
        let config = AppConfiguration()
        self.config = config

        // Initialize Supabase auth service with configuration
        let url = config.getSupabaseURL()
        let key = config.getSupabaseAnonKey()

        _authService = StateObject(
            wrappedValue: AuthService(
                supabaseURL: url,
                supabaseAnonKey: key
            ))
    }

    var body: some Scene {
        WindowGroup {
            let theme = AppTheme.fromStorage(storedTheme)
            let appearance = AppearancePreference.fromStorage(storedAppearance)

            Group {
                if let betterFit {
                    if (!isDemoMode || testOnboardingID != nil) && (!hasCompletedOnboarding || needsAccountSetup) {
                        OnboardingView(
                            gym: gymStore.load().active,
                            unit: WeightUnitSetting(rawValue: setupDefaults.string(forKey: WeightUnitSetting.storageKey) ?? ""),
                            onSignIn: config.isSupabaseConfigured && !authService.isAuthenticated
                                ? { showSignIn = true } : nil,
                            onFinish: finishOnboarding
                        )
                        .id(betterFitScope)
                    } else {
                        RootTabView(
                            betterFit: betterFit,
                            theme: theme,
                            isGuest: authService.isGuest,
                            user: authService.user,
                            onShowSignIn: { if !isDemoMode { showSignIn = true } },
                            onLogout: isDemoMode ? nil : signOut,
                            trainingSetup: isDemoMode && testOnboardingID == nil
                                ? nil
                                : betterFitScope.flatMap { TrainingSetup.load(from: setupDefaults, scope: $0) },
                            gymStore: gymStore,
                            isSupabaseConfigured: config.isSupabaseConfigured,
                            showGuestBanner: $showConfigWarning
                        )
                        .id(ObjectIdentifier(betterFit))
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .bfBackground(theme: theme)
                }
            }
            .tint(theme.accent)
            .preferredColorScheme(appearance.resolvedColorScheme)
            .defaultAppStorage(setupDefaults)
            .sheet(isPresented: $showSignIn) {
                SignInView(
                    theme: theme,
                    onSignIn: { idToken, nonce in
                        try await authService.signInWithApple(idToken: idToken, nonce: nonce)
                    },
                    onEmailSignIn: { email, password in
                        try await authService.signInWithEmail(email: email, password: password)
                    },
                    onGoogleSignIn: {
                        try await authService.signInWithGoogle(redirectTo: authRedirectURL)
                    },
                    onGuestMode: { showSignIn = false },
                    onDismiss: { showSignIn = false }
                )
                .presentationDragIndicator(.visible)
            }
            .task {
                if isDemoMode || !config.isSupabaseConfigured {
                    authService.continueAsGuest()
                    initializeBetterFitWithLocalPersistence()
                } else {
                    if authService.isAuthenticated {
                        initializeBetterFitWithSupabasePersistence()
                    } else {
                        initializeBetterFitWithLocalPersistence()
                    }
                    await authService.listenForSessionChanges()
                }
            }
            .onOpenURL { url in
                guard url.scheme == authRedirectURL.scheme else { return }
                Task {
                    do {
                        try await authService.handleOAuthCallback(url: url)
                    } catch {
                        print("Failed to handle OAuth callback: \(error)")
                    }
                }
            }
            .onChange(of: authService.isAuthenticated) { _, isAuthenticated in
                guard isAuthenticated, config.isSupabaseConfigured else { return }
                showSignIn = false
                Task {
                    await migrateGuestDataIfNeeded()
                    guard authService.isAuthenticated else { return }
                    initializeBetterFitWithSupabasePersistence()
                }
            }
        }
    }

    // MARK: - BetterFit Initialization

    @MainActor
    private func initializeBetterFitWithLocalPersistence() {
        let localPersistence = LocalPersistenceService(userDefaults: setupDefaults)
        initializeBetterFit(persistenceService: localPersistence, scope: .guest)
    }

    @MainActor
    private func initializeBetterFitWithSupabasePersistence() {
        guard let accountID = authService.user?.id else { return }
        let supabasePersistence = authService.makePersistenceService()
        initializeBetterFit(persistenceService: supabasePersistence, scope: .account(accountID))
    }

    @MainActor
    private func initializeBetterFit(
        persistenceService: PersistenceProtocol,
        scope: TrainingSetupScope
    ) {
        let instance = BetterFit(persistenceService: persistenceService)
        instance.equipmentSwapManager.setAvailableEquipment(gymStore.load().availableEquipment)
        betterFit = instance
        betterFitScope = scope
        needsAccountSetup = scope.needsAccountSetup(in: setupDefaults)
        Task { @MainActor in
            await instance.restoreTrainingPlan(
                from: setupDefaults,
                scope: scope,
                shouldApply: { betterFit === instance && betterFitScope == scope }
            )
        }
    }

    // MARK: - Data Migration

    private func migrateGuestDataIfNeeded() async {
        guard authService.isAuthenticated else { return }

        // Get guest data
        let localPersistence = LocalPersistenceService()

        do {
            // Check if there's any guest data to migrate
            let workouts = try await localPersistence.getWorkouts()
            guard !workouts.isEmpty else { return }

            // Migrate to Supabase
            let supabasePersistence = authService.makePersistenceService()

            // Migrate workouts
            for workout in workouts {
                try await supabasePersistence.saveWorkout(workout)
            }

            // Migrate templates
            let templates = try await localPersistence.getTemplates()
            for template in templates {
                try await supabasePersistence.saveTemplate(template)
            }

            // Migrate plans
            let plans = try await localPersistence.getPlans()
            for plan in plans {
                try await supabasePersistence.savePlan(plan)
            }

            // Migrate user profile
            if let profile = try await localPersistence.getUserProfile() {
                try await supabasePersistence.saveUserProfile(profile)
            }

            // Migrate body map recovery
            if let recovery = try await localPersistence.getBodyMapRecovery() {
                try await supabasePersistence.saveBodyMapRecovery(recovery)
            }

            // Migrate streak data
            let streakData = try await localPersistence.getStreakData()
            try await supabasePersistence.saveStreakData(
                currentStreak: streakData.currentStreak,
                longestStreak: streakData.longestStreak,
                lastWorkoutDate: streakData.lastWorkoutDate
            )

            // Don't clear guest data yet (keep as backup per ADR)
            // try await localPersistence.clearAllData()

            print("Successfully migrated guest data to Supabase")
        } catch {
            print("Failed to migrate guest data: \(error)")
        }
    }

    // MARK: - Onboarding and account

    @MainActor
    private func finishOnboarding(setup: TrainingSetup, unit: WeightUnitSetting, gym: GymProfile?) {
        guard let betterFit, let scope = betterFitScope else { return }
        var savedSetup = setup
        savedSetup.startDate = .now
        savedSetup.preferences.planID = UUID()
        savedSetup.save(to: setupDefaults, scope: scope)
        setupDefaults.set(unit.rawValue, forKey: WeightUnitSetting.storageKey)
        if let gym {
            var profiles = gymStore.load()
            let activeID = profiles.active.id
            profiles.rename(activeID, to: gym.name)
            profiles.setEquipment(
                TrainingSetupPreferences.sanitizedEquipment(gym.equipment),
                for: activeID
            )
            gymStore.save(profiles)
            betterFit.equipmentSwapManager.setAvailableEquipment(profiles.availableEquipment)
        }
        Task { @MainActor in
            await betterFit.restoreTrainingPlan(
                from: setupDefaults,
                scope: scope,
                shouldApply: { self.betterFit === betterFit && self.betterFitScope == scope }
            )
        }
        needsAccountSetup = false
        hasCompletedOnboarding = true
    }

    private func signOut() {
        Task {
            try? await authService.signOut()
            guard !authService.isAuthenticated else { return }
            initializeBetterFitWithLocalPersistence()
        }
    }
}
