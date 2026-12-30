import Foundation

/// BetterFit - Open-source strength training coach for iOS and Apple Watch
///
/// Core Features:
/// - Plan mode with AI adaptation
/// - Reusable workout templates
/// - Fast equipment swaps
/// - Body-map recovery view
/// - Social streaks and challenges
/// - Smart notifications
/// - Auto-tracking via Watch sensors
/// - Clean consistent 3D/AI equipment images
public class BetterFit {

    // MARK: - Core Services

    public let planManager: PlanManager
    public let templateManager: TemplateManager
    public let equipmentSwapManager: EquipmentSwapManager
    public let bodyMapManager: BodyMapManager
    public let socialManager: SocialManager
    public let notificationManager: SmartNotificationManager

    // MARK: - Advanced Services

    public let autoTrackingService: AutoTrackingService
    public let aiAdaptationService: AIAdaptationService
    public let imageService: EquipmentImageService
    public let healthKitService: HealthKitService

    // MARK: - Persistence

    public let persistenceService: PersistenceProtocol

    // MARK: - Notifications

    /// Posted on the main queue whenever persisted or in-memory workout history changes.
    public static let historyDidChangeNotification = Notification.Name("BetterFit.historyDidChange")

    // MARK: - State

    private var workoutHistory: [Workout] = []
    private(set) var initialLoad: Task<Void, Never>?
    private let workoutHistoryLock = NSLock()
    // Both remote rows store a best streak. Never replace an unread row with an estimate.
    private let remoteReadLock = NSLock()
    private var remoteReads = (profile: false, streak: false)
    private var pendingProfileCount = 0
    private var pendingStreakDates: [Date] = []
    private var remoteProgressTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(persistenceService: PersistenceProtocol? = nil) {
        // Default to local persistence (guest mode) if none provided
        self.persistenceService = persistenceService ?? LocalPersistenceService()

        self.planManager = PlanManager()
        self.templateManager = TemplateManager()
        self.equipmentSwapManager = EquipmentSwapManager()
        self.bodyMapManager = BodyMapManager()
        self.socialManager = SocialManager()
        self.notificationManager = SmartNotificationManager()

        self.autoTrackingService = AutoTrackingService()
        self.aiAdaptationService = AIAdaptationService()
        self.imageService = EquipmentImageService()
        self.healthKitService = HealthKitService()

        if let localPersistence = self.persistenceService as? LocalPersistenceService {
            hydrateFromLocalPersistence(localPersistence)
        } else {
            let cloud = self.persistenceService as? SupabasePersistenceService
            let pending = cloud?.pendingWorkouts() ?? []
            mergePersistedWorkouts(pending)
            initialLoad = Task {
                await loadPersistedData()
                for workout in pending { try? await cloud?.upload(workout) }
            }
            remoteProgressTask = initialLoad
        }
    }

    // MARK: - Data Loading

    private func hydrateFromLocalPersistence(_ localPersistence: LocalPersistenceService) {
        if let recovery = try? localPersistence.getBodyMapRecoverySynchronously() {
            bodyMapManager.restore(recovery)
        }

        do {
            let persistedWorkouts = try localPersistence.getWorkoutsSynchronously()
            mergePersistedWorkouts(persistedWorkouts)

            if let profile = try localPersistence.getUserProfileSynchronously() {
                socialManager.updateUserProfile(profile)
            }

            let streakData = localPersistence.getStreakDataSynchronously()
            restoreStreak(streakData, fallbackWorkouts: persistedWorkouts)

            if let activePlan = try localPersistence.getActivePlanSynchronously() {
                planManager.updatePlan(activePlan)
            }

            let templates = try localPersistence.getTemplatesSynchronously()
            for template in templates {
                templateManager.addTemplate(template)
            }
        } catch {
            print("Failed to load local persisted data: \(error)")
        }
    }

    /// Load persisted data from storage
    @MainActor
    private func loadPersistedData() async {
        if let workouts = try? await persistenceService.getWorkouts() {
            mergePersistedWorkouts(workouts)
        }
        await readMissingProgress()
        notifyHistoryDidChange()

        if let plan = try? await persistenceService.getActivePlan() {
            planManager.updatePlan(plan)
        }
        for template in (try? await persistenceService.getTemplates()) ?? [] {
            templateManager.addTemplate(template)
        }
        if let recovery = try? await persistenceService.getBodyMapRecovery() {
            bodyMapManager.restore(recovery)
        }
    }

    private func mergePersistedWorkouts(_ persistedWorkouts: [Workout]) {
        withWorkoutHistory { currentWorkouts in
            let existing = Set(currentWorkouts.map(\.id))
            currentWorkouts += persistedWorkouts.filter {
                !existing.contains($0.id)
            }
        }
    }

    private func restoreStreak(
        _ streakData: (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?),
        fallbackWorkouts: [Workout]
    ) {
        if streakData.lastWorkoutDate != nil || streakData.currentStreak > 0 || streakData.longestStreak > 0 {
            socialManager.restoreStreak(
                currentStreak: streakData.currentStreak,
                longestStreak: streakData.longestStreak,
                lastWorkoutDate: streakData.lastWorkoutDate
            )
        } else {
            let creditedWorkouts = fallbackWorkouts.filter(\.earnsTrainingCredit)
            let profileBest = socialManager.getUserProfile().longestStreak
            guard !creditedWorkouts.isEmpty || profileBest > 0 else { return }
            let summary = WorkoutHistorySummary(workouts: creditedWorkouts, now: Date())
            socialManager.restoreStreak(
                currentStreak: summary.streak,
                longestStreak: max(summary.streak, profileBest),
                lastWorkoutDate: creditedWorkouts.map(\.date).max()
            )
        }
    }

    private func notifyHistoryDidChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.historyDidChangeNotification, object: self)
        }
    }

    // MARK: - Workout Management

    /// Start a new workout
    public func startWorkout(_ workout: Workout) {
        var session = workout
        if session.plannedSetCount > 0 { session.tracksSets = true }
        autoTrackingService.startTracking(workout: session)

        // Schedule smart notifications
        scheduleWorkoutNotifications()
    }

    /// Pause the current workout
    public func pauseWorkout() {
        autoTrackingService.pauseTracking()
    }

    /// Resume a paused workout
    public func resumeWorkout() {
        autoTrackingService.resumeTracking()
    }

    /// Check if workout is paused
    public func isWorkoutPaused() -> Bool {
        return autoTrackingService.isPausedTracking()
    }

    /// Cancel the current workout without saving
    public func cancelWorkout() {
        autoTrackingService.stopTracking()
    }

    /// Complete a workout
    /// - Parameters:
    ///   - workout: The completed workout
    ///   - saveToHealthKit: Whether to save the workout to Apple Health (default: true, set to false for demo data)
    ///   - workoutDraftScope: Optional checkpoint scope requiring protection until its draft is cleared.
    @discardableResult
    public func completeWorkout(
        _ workout: Workout, saveToHealthKit: Bool = true, workoutDraftScope: String? = nil
    ) -> Bool {
        let cloud = persistenceService as? SupabasePersistenceService
        do {
            try cloud?.stage(workout, workoutDraftScope: workoutDraftScope)
            try (persistenceService as? LocalPersistenceService)?.saveWorkoutSynchronously(workout)
        } catch {
            return false
        }
        autoTrackingService.stopTracking()

        // Record in history (replace if same ID already exists so retries don't duplicate)
        let (history, isNew) = withWorkoutHistory { currentWorkouts in
            let count = currentWorkouts.count
            currentWorkouts.removeAll { $0.id == workout.id }
            currentWorkouts.append(workout)
            return (currentWorkouts, currentWorkouts.count > count)
        }

        let earnsCredit = isNew && workout.earnsTrainingCredit
        if earnsCredit {
            bodyMapManager.recordWorkout(workout)
            remoteReadLock.withLock {
                socialManager.recordWorkout(date: workout.date)
                if !(persistenceService is LocalPersistenceService) {
                    if !remoteReads.profile { pendingProfileCount += 1 }
                    if !remoteReads.streak { pendingStreakDates.append(workout.date) }
                }
            }
        }
        let writesHealthKit = saveToHealthKit && earnsCredit

        // Persist workout, user profile, streak data, and recovery map
        if let localPersistence = persistenceService as? LocalPersistenceService {
            try? localPersistence.saveUserProfileSynchronously(socialManager.getUserProfile())
            localPersistence.saveStreakDataSynchronously(
                currentStreak: socialManager.getCurrentStreak(),
                longestStreak: socialManager.getLongestStreak(),
                lastWorkoutDate: socialManager.getLastWorkoutDate()
            )
            try? localPersistence.saveBodyMapRecoverySynchronously(bodyMapManager.getRecoveryMap())
            if writesHealthKit {
                Task {
                    _ = await healthKitService.saveWorkout(workout)
                }
            }
        } else {
            Task {
                if let cloud {
                    // A failed upload stays staged for the next authenticated launch.
                    try? await cloud.upload(workout)
                } else {
                    try? await persistenceService.saveWorkout(workout)
                }
                if writesHealthKit {
                    _ = await healthKitService.saveWorkout(workout)
                }
            }
            remoteReadLock.withLock {
                let previous = remoteProgressTask
                remoteProgressTask = Task {
                    await previous?.value
                    await saveRemoteProgress()
                }
            }
        }

        // Analyze and adapt plan if needed
        if earnsCredit, let activePlan = planManager.getActivePlan() {
            let creditedHistory = history.filter(\.earnsTrainingCredit)
            let adaptations = aiAdaptationService.analyzePerformance(
                workouts: creditedHistory,
                currentPlan: activePlan
            )

            if !adaptations.isEmpty {
                var updatedPlan = activePlan
                aiAdaptationService.applyAdaptations(adaptations, to: &updatedPlan)
                planManager.updatePlan(updatedPlan)

                // Persist updated plan
                Task {
                    try? await persistenceService.savePlan(updatedPlan)
                }
            }
        }

        notifyHistoryDidChange()
        return true
    }

    /// Get workout history
    public func getWorkoutHistory() -> [Workout] {
        withWorkoutHistory { $0 }
    }

    // MARK: - Personal Records

    /// Represents a personal record entry computed from workout history
    public struct PersonalRecordEntry: Identifiable {
        public let id = UUID()
        public let exerciseName: String
        public let maxWeight: Double
        public let date: Date
    }

    /// Get personal records computed from workout history.
    /// A PR is the maximum weight lifted for a given exercise name.
    public func getPersonalRecords() -> [PersonalRecordEntry] {
        var records: [String: (weight: Double, date: Date)] = [:]

        let history = withWorkoutHistory { $0 }
        for workout in history {
            for workoutExercise in workout.exercises {
                let name = workoutExercise.exercise.name
                for set in workoutExercise.sets where set.isCompleted {
                    guard let weight = set.weight, weight > 0 else { continue }
                    let date = set.timestamp ?? workout.date

                    if let existing = records[name] {
                        if weight > existing.weight {
                            records[name] = (weight, date)
                        }
                    } else {
                        records[name] = (weight, date)
                    }
                }
            }
        }

        return records.map { name, record in
            PersonalRecordEntry(
                exerciseName: name,
                maxWeight: record.weight,
                date: record.date
            )
        }.sorted { $0.maxWeight > $1.maxWeight }
    }

    // MARK: - Smart Features

    // MARK: - Suggested Workouts Section
    /// Create the first planned workout using generated equipment alternatives.
    public func getRecommendedWorkout() -> Workout? {
        guard var workout = nextPlannedWorkout() else { return nil }

        // Check for equipment swaps needed
        let swaps = equipmentSwapManager.suggestSwaps(for: workout)
        if !swaps.isEmpty {
            // Apply first available alternative for each
            for (original, alternatives) in swaps {
                if let alternative = alternatives.first {
                    _ = equipmentSwapManager.applySwap(
                        workout: &workout,
                        originalExerciseId: original.id,
                        newExercise: alternative
                    )
                }
            }
        }

        return workout
    }

    /// Create the first planned workout, swapping unavailable equipment using
    /// the first eligible catalogue alternative for each workout entry.
    /// Entries without a match stay unchanged and may still require unavailable
    /// equipment. The stored plan and template are not changed.
    /// Supply a catalogue appropriate for the workout: muscle matching alone
    /// does not establish movement equivalence. Recovery does not rank results.
    public func getRecommendedWorkout(from catalogue: [Exercise]) -> Workout? {
        guard var workout = nextPlannedWorkout() else { return nil }

        for suggestion in equipmentSwapManager.suggestEntrySwaps(for: workout, from: catalogue) {
            if let alternative = suggestion.alternatives.first {
                _ = equipmentSwapManager.applySwap(
                    workout: &workout,
                    workoutExerciseId: suggestion.workoutExerciseId,
                    newExercise: alternative
                )
            }
        }

        return workout
    }

    private func nextPlannedWorkout() -> Workout? {
        guard let activePlan = planManager.getActivePlan(),
            let currentWeek = activePlan.getCurrentWeek(),
            let firstWorkoutId = currentWeek.workouts.first,
            let template = templateManager.getTemplate(id: firstWorkoutId)
        else {
            return nil
        }
        return template.createWorkout()
    }

    /// Schedule smart notifications
    private func scheduleWorkoutNotifications() {
        let history = withWorkoutHistory { $0 }
        notificationManager.scheduleNotifications(
            userProfile: socialManager.getUserProfile(),
            workoutHistory: history,
            activePlan: planManager.getActivePlan()
        )
    }

    // MARK: - Private Helpers

    private func withWorkoutHistory<Result>(
        _ operation: (inout [Workout]) -> Result
    ) -> Result {
        workoutHistoryLock.lock()
        defer { workoutHistoryLock.unlock() }
        return operation(&workoutHistory)
    }

    // MARK: - Health Integration

    /// Process motion data from Watch
    public func processMotionData(_ data: MotionData) -> TrackingEvent? {
        return autoTrackingService.processMotionData(data)
    }

    /// Get tracking status
    public func getTrackingStatus() -> TrackingStatus {
        return autoTrackingService.getTrackingStatus()
    }

    /// Get active workout when auto-tracking is running
    public func getActiveWorkout() -> Workout? {
        return autoTrackingService.getCurrentWorkout()
    }

    /// Update the active workout mid-session (add/remove/edit exercises).
    /// No-op when no workout is active.
    public func updateActiveWorkout(_ workout: Workout) {
        autoTrackingService.updateCurrentWorkout(workout)
    }
}

// MARK: - Remote workout progress

private extension BetterFit {
    // The initial load and subsequent saves run in order. A failed read leaves only
    // that row pending. Completions can arrive synchronously during either await.
    func readMissingProgress() async {
        if !remoteReads.profile {
            do {
                let saved = try await persistenceService.getUserProfile()
                remoteReadLock.withLock {
                    if var profile = saved {
                        profile.totalWorkouts += pendingProfileCount
                        if remoteReads.streak { profile.currentStreak = socialManager.getCurrentStreak() }
                        profile.longestStreak = max(profile.longestStreak, socialManager.getLongestStreak())
                        socialManager.updateUserProfile(profile)
                    }
                    pendingProfileCount = 0
                    remoteReads.profile = true
                }
            } catch {
                print("Failed to load persisted profile: \(error)")
            }
        }

        if !remoteReads.streak {
            let saved = try? await persistenceService.getStreakData()
            remoteReadLock.withLock {
                if let saved, saved.lastWorkoutDate != nil || saved.currentStreak > 0 || saved.longestStreak > 0 {
                    var streak = Streak(
                        currentStreak: saved.currentStreak,
                        longestStreak: max(saved.longestStreak, socialManager.getUserProfile().longestStreak),
                        lastWorkoutDate: saved.lastWorkoutDate
                    )
                    for date in pendingStreakDates.sorted() where date > (streak.lastWorkoutDate ?? .distantPast) {
                        streak.updateWithWorkout(date: date)
                    }
                    restoreStreak((streak.currentStreak, streak.longestStreak, streak.lastWorkoutDate),
                                  fallbackWorkouts: [])
                } else {
                    restoreStreak((0, 0, nil), fallbackWorkouts: getWorkoutHistory())
                }
                if saved != nil {
                    pendingStreakDates.removeAll()
                    remoteReads.streak = true
                }
            }
        }
    }

    func saveRemoteProgress() async {
        await readMissingProgress()
        let (profile, lastDate) = remoteReadLock.withLock {
            (socialManager.getUserProfile(), socialManager.getLastWorkoutDate())
        }
        if remoteReads.profile {
            try? await persistenceService.saveUserProfile(profile)
        }
        if remoteReads.streak {
            try? await persistenceService.saveStreakData(
                currentStreak: profile.currentStreak, longestStreak: profile.longestStreak, lastWorkoutDate: lastDate
            )
        }
        try? await persistenceService.saveBodyMapRecovery(bodyMapManager.getRecoveryMap())
    }
}
