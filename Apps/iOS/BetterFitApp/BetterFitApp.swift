import BetterFit
import SwiftUI

@main
struct BetterFitApp: App {
    @StateObject private var authService: AuthService
    @State private var betterFit: BetterFit?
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
                    if (!isDemoMode || testOnboardingID != nil) && !hasCompletedOnboarding {
                        OnboardingView(
                            gym: gymStore.load().active,
                            unit: WeightUnitSetting(rawValue: setupDefaults.string(forKey: WeightUnitSetting.storageKey) ?? ""),
                            onSignIn: config.isSupabaseConfigured && !authService.isAuthenticated
                                ? { showSignIn = true } : nil,
                            onFinish: finishOnboarding
                        )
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
                                : TrainingSetup.load(from: setupDefaults, scope: activeSetupScope),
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
            .onChange(of: authService.user?.id) { _, accountID in
                guard config.isSupabaseConfigured, !isDemoMode else { return }
                if accountID != nil {
                    showSignIn = false
                    initializeBetterFitWithSupabasePersistence()
                } else {
                    initializeBetterFitWithLocalPersistence()
                }
            }
        }
    }

    // MARK: - BetterFit Initialization

    private var activeSetupScope: TrainingSetupScope {
        if !isDemoMode, config.isSupabaseConfigured, let userID = authService.user?.id {
            return .account(userID)
        }
        return .guest
    }

    private func initializeBetterFitWithLocalPersistence() {
        let localPersistence = LocalPersistenceService(userDefaults: setupDefaults)
        initializeBetterFit(persistenceService: localPersistence, scope: .guest)
    }

    private func initializeBetterFitWithSupabasePersistence() {
        let supabasePersistence = authService.makePersistenceService()
        let scope = authService.user.map { TrainingSetupScope.account($0.id) }
        initializeBetterFit(persistenceService: supabasePersistence, scope: scope)
    }

    private func initializeBetterFit(
        persistenceService: PersistenceProtocol,
        scope: TrainingSetupScope?
    ) {
        let instance = BetterFit(persistenceService: persistenceService)
        instance.equipmentSwapManager.setAvailableEquipment(gymStore.load().availableEquipment)
        betterFit = instance
        guard let scope else { return }
        Task {
            await instance.restoreTrainingPlan(from: setupDefaults, scope: scope)
        }
    }

    // MARK: - Onboarding and account

    private func finishOnboarding(setup: TrainingSetup, unit: WeightUnitSetting, gym: GymProfile?) {
        let scope = activeSetupScope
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
            betterFit?.equipmentSwapManager.setAvailableEquipment(profiles.availableEquipment)
        }
        if let betterFit {
            Task {
                await betterFit.restoreTrainingPlan(from: setupDefaults, scope: scope)
            }
        }
        hasCompletedOnboarding = true
    }

    private func signOut() {
        Task {
            try? await authService.signOut()
        }
    }
}
