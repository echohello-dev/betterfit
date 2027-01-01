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
    @State private var showNewPassword = false
    @State private var newPassword = ""
    @State private var accountNotice: String?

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
    private let passwordResetURL = URL(string: "betterfit://auth/reset")!

    init() {
        // Check for UI testing and demo mode
        let args = ProcessInfo.processInfo.arguments
        let testOnboardingID = args.contains("UI_TESTING")
            ? ProcessInfo.processInfo.environment["BETTERFIT_UI_TEST_ONBOARDING_ID"] : nil
        self.testOnboardingID = testOnboardingID
        let suiteName = testOnboardingID.map { "BetterFit.onboarding.\($0)" }
            ?? (args.contains("DEMO_MODE") ? "BetterFit.demo" : nil)
        let setupDefaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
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
                supabaseAnonKey: key,
                userDefaults: setupDefaults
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
                            onShowSignIn: { if !isDemoMode || allowsTestSignIn { presentSignIn() } },
                            onLogout: isDemoMode ? nil : signOut,
                            trainingSetup: isDemoMode && testOnboardingID == nil
                                ? nil
                                : betterFitScope.flatMap { TrainingSetup.load(from: setupDefaults, scope: $0) },
                            gymStore: gymStore,
                            isSupabaseConfigured: config.isSupabaseConfigured,
                            showGuestBanner: $showConfigWarning
                        )
                        .id(ObjectIdentifier(betterFit))
                        .environment(\.accountContext, accountContext)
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
                    onSignIn: { idToken, nonce, fullName, appleUserID in
                        try await authService.signInWithApple(
                            idToken: idToken, nonce: nonce, fullName: fullName, appleUserID: appleUserID)
                    },
                    onEmailSignIn: { email, password in
                        try await authService.signInWithEmail(email: email, password: password)
                    },
                    onGoogleSignIn: {
                        try await authService.signInWithGoogle(redirectTo: authRedirectURL)
                    },
                    onGuestMode: { showSignIn = false },
                    onDismiss: { showSignIn = false },
                    onEmailSignUp: { email, password in
                        try await authService.signUpWithEmail(email: email, password: password)
                    },
                    onResetPassword: { email in
                        try await authService.resetPassword(email: email, redirectTo: passwordResetURL)
                    },
                    isSupabaseConfigured: config.isSupabaseConfigured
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
                Task { await handleAuthCallback(url) }
            }
            .alert("Set a new password", isPresented: $showNewPassword) {
                SecureField("New password", text: $newPassword)
                Button("Cancel", role: .cancel) { newPassword = "" }
                Button("Save") { saveNewPassword() }
            } message: {
                Text("At least \(EmailAuthValidator.minimumPasswordLength) characters.")
            }
            .alert(
                "Account",
                isPresented: Binding(get: { accountNotice != nil }, set: { if !$0 { accountNotice = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(accountNotice ?? "")
            }
            .onChange(of: authService.user?.id) { _, accountID in
                guard config.isSupabaseConfigured, !isDemoMode else { return }
                if accountID != nil {
                    showSignIn = false
                    initializeBetterFitWithSupabasePersistence()
                    Task { await authService.checkAppleCredentialState() }
                } else {
                    initializeBetterFitWithLocalPersistence()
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
        }
    }
}

// MARK: - Account Lifecycle

private extension BetterFitApp {
    var allowsTestSignIn: Bool {
        ProcessInfo.processInfo.arguments.contains("UI_TESTING_SIGNIN")
    }

    var accountContext: AccountContext {
        #if DEBUG
        // UI tests cannot sign in, so they exercise the account controls with a stand-in.
        if ProcessInfo.processInfo.arguments.contains("UI_TESTING_ACCOUNT") {
            return AccountContext(
                methodLabel: "Email", email: "ui-test@example.com", deleteAccount: {})
        }
        #endif
        var context = AccountContext(
            methodLabel: authService.authProviderLabel,
            email: authService.user?.email,
            displayName: authService.displayName
        )
        if authService.isAuthenticated {
            context.deleteAccount = { try await deleteAccount() }
        }
        return context
    }

    /// The sign-in sheet belongs to the app root, which can't present while a screen
    /// such as Profile has its own sheet open. Close that one first.
    @MainActor
    func presentSignIn() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let root = scene?.keyWindow?.rootViewController, root.presentedViewController != nil else {
            showSignIn = true
            return
        }
        root.dismiss(animated: true) { showSignIn = true }
    }

    @MainActor
    func deleteAccount() async throws {
        let result = try await authService.deleteAccount()
        let notice = result == .deleted
            ? "Your account was deleted."
            : "Your account could not be deleted on the server. You were signed out and this "
                + "device's account data was removed. Contact support to finish deleting it."
        Task {
            // Let the dismissed sheets finish before presenting.
            try? await Task.sleep(for: .seconds(1))
            accountNotice = notice
        }
    }

    @MainActor
    func handleAuthCallback(_ url: URL) async {
        do {
            try await authService.handleOAuthCallback(url: url)
            guard url.path == passwordResetURL.path else { return }
            showSignIn = false
            try? await Task.sleep(for: .seconds(1))
            showNewPassword = true
        } catch {
            accountNotice = "Couldn't complete sign in: \(error.localizedDescription)"
        }
    }

    func saveNewPassword() {
        let password = newPassword
        newPassword = ""
        Task {
            do {
                try await authService.updatePassword(password)
                accountNotice = "Your password was updated."
            } catch {
                accountNotice = "Password not updated: \(error.localizedDescription) "
                    + "Request a new reset link to try again."
            }
        }
    }
}
