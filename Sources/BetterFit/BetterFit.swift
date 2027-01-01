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
    private let workoutHistoryLock = NSLock()
    // Both remote rows store a best streak. Never replace an unread row with an estimate.
    private let remoteReadLock = NSLock()
    private var remoteReads = (profile: false, streak: false)
    private var progress: WorkoutProgressJournal
    private var remoteUploadTask: Task<Bool, Never>?
    private var remoteProgressTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(persistenceService: PersistenceProtocol? = nil) {
        // Default to local persistence (guest mode) if none provided
        self.persistenceService = persistenceService ?? LocalPersistenceService()

        self.progress = WorkoutProgressJournal(store: self.persistenceService)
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
            // Load persisted data asynchronously for remote/custom persistence services
            remoteProgressTask = Task {
                await loadPersistedData()
            }
        }
    }

    // MARK: - Data Loading

    private func hydrateFromLocalPersistence(_ localPersistence: LocalPersistenceService) {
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
    private func loadPersistedData() async {
        var didLoadWorkouts = false

        do {
            // Load workout history
            let persistedWorkouts = try await persistenceService.getWorkouts()
            mergePersistedWorkouts(persistedWorkouts)
            remoteReadLock.withLock {
                for workout in persistedWorkouts where workout.earnsTrainingCredit {
                    progress.confirmUpload(workout.id)
                }
            }
            didLoadWorkouts = true
        } catch {
            print("Failed to load persisted workouts: \(error)")
        }

        await readMissingProgress()
        await flushPendingProgress()
        if didLoadWorkouts || remoteReads.streak {
            notifyHistoryDidChange()
        }

        Task { await loadPlanAndTemplates() }
    }

    private func loadPlanAndTemplates() async {
        do {
            // Load active plan
            if let activePlan = try await persistenceService.getActivePlan() {
                planManager.updatePlan(activePlan)
            }

            // Load templates
            let templates = try await persistenceService.getTemplates()
            for template in templates {
                templateManager.addTemplate(template)
            }

            // Load recovery data
            if try await persistenceService.getBodyMapRecovery() != nil {
                // Update body map with recovery data (implementation depends on BodyMapManager API)
                // bodyMapManager.setRecovery(recovery)
            }
        } catch {
            print("Failed to load persisted plan or templates: \(error)")
        }
    }

    private func mergePersistedWorkouts(_ persistedWorkouts: [Workout]) {
        withWorkoutHistory { currentWorkouts in
            let persistedIds = Set(persistedWorkouts.map(\.id))
            currentWorkouts = persistedWorkouts + currentWorkouts.filter {
                !persistedIds.contains($0.id)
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
    public func completeWorkout(_ workout: Workout, saveToHealthKit: Bool = true) {
        autoTrackingService.stopTracking()

        let (history, action) = recordCompletion(workout)
        guard action != .ignoreStale else { return }
        let earnsCredit = action == .firstCredit
        if earnsCredit {
            bodyMapManager.recordWorkout(workout)
            remoteReadLock.withLock {
                if persistenceService is LocalPersistenceService {
                    socialManager.recordWorkout(date: workout.date)
                } else {
                    progress.record(workout)
                }
            }
        }
        let writesHealthKit = saveToHealthKit && action.writesHealthKit

        // Persist workout, user profile, streak data, and recovery map
        if let localPersistence = persistenceService as? LocalPersistenceService {
            try? localPersistence.saveWorkoutSynchronously(workout)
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
            if writesHealthKit {
                Task { _ = await healthKitService.saveWorkout(workout) }
            }
            remoteReadLock.withLock {
                // Preserve replacement order without blocking saves on startup reads.
                let priorUpload = remoteUploadTask
                let upload = Task {
                    _ = await priorUpload?.value
                    do {
                        try await persistenceService.saveWorkout(workout)
                        return true
                    } catch {
                        print("Workout upload failed: \(error)")
                        return false
                    }
                }
                remoteUploadTask = upload
                let previous = remoteProgressTask
                remoteProgressTask = Task {
                    await previous?.value
                    if await upload.value, workout.earnsTrainingCredit {
                        remoteReadLock.withLock {
                            if progress.confirmUpload(workout.id) {
                                socialManager.recordWorkout(date: workout.date)
                            }
                        }
                    }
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

    private func recordCompletion(_ workout: Workout) -> ([Workout], Workout.CompletionAction) {
        // A stale draft must never erase the logged sets that establish prior credit.
        return withWorkoutHistory { currentWorkouts in
            let action = workout.completionAction(in: currentWorkouts)
            if action != .ignoreStale {
                currentWorkouts.removeAll { $0.id == workout.id }
                currentWorkouts.append(workout)
            }
            return (currentWorkouts, action)
        }
    }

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
                    var profile = saved ?? socialManager.getUserProfile()
                    if remoteReads.streak { profile.currentStreak = socialManager.getCurrentStreak() }
                    profile.longestStreak = max(profile.longestStreak, socialManager.getLongestStreak())
                    socialManager.updateUserProfile(profile)
                    remoteReads.profile = true
                }
            } catch {
                print("Failed to load persisted profile: \(error)")
            }
        }

        if !remoteReads.streak {
            let saved = try? await persistenceService.getStreakData()
            remoteReadLock.withLock {
                let previous = socialManager.getUserProfile()
                if let saved, saved.lastWorkoutDate != nil || saved.currentStreak > 0 || saved.longestStreak > 0 {
                    var streak = Streak(
                        currentStreak: saved.currentStreak,
                        longestStreak: max(saved.longestStreak, socialManager.getUserProfile().longestStreak),
                        lastWorkoutDate: saved.lastWorkoutDate
                    )
                    for date in progress.streakDates where date > (streak.lastWorkoutDate ?? .distantPast) {
                        streak.updateWithWorkout(date: date)
                    }
                    restoreStreak((streak.currentStreak, streak.longestStreak, streak.lastWorkoutDate),
                                  fallbackWorkouts: [])
                } else {
                    let confirmed = getWorkoutHistory().filter { !progress.awaitsUpload($0.id) }
                    restoreStreak((0, 0, nil), fallbackWorkouts: confirmed)
                }
                if saved != nil {
                    remoteReads.streak = true
                    if remoteReads.profile && previous != socialManager.getUserProfile() {
                        progress.refreshProfileCounters()
                    }
                }
            }
        }
    }

    func saveRemoteProgress() async {
        await readMissingProgress()
        await flushPendingProgress()
        try? await persistenceService.saveBodyMapRecovery(bodyMapManager.getRecoveryMap())
    }

    private struct ProgressSnapshot {
        let profile: UserProfile
        let lastDate: Date?
        let profileIDs: Set<UUID>
        let legacyPendingIDs: Set<UUID>
        let streakIDs: Set<UUID>
    }

    func flushPendingProgress() async {
        // A finish during either write must not be acknowledged by this snapshot.
        let snapshot = remoteReadLock.withLock {
            let profile = socialManager.getUserProfile()
            let ids = remoteReads.profile ? progress.profileIDs : []
            return ProgressSnapshot(
                profile: profile, lastDate: socialManager.getLastWorkoutDate(),
                profileIDs: ids, legacyPendingIDs: progress.legacyPendingIDs,
                streakIDs: remoteReads.streak ? progress.streakIDs : []
            )
        }
        if !snapshot.profileIDs.isEmpty {
            do {
                if let owner = persistenceService as? WorkoutProgressOwner {
                    let total = try await owner.creditWorkouts(
                        snapshot.profileIDs, pending: snapshot.legacyPendingIDs, profile: snapshot.profile
                    )
                    remoteReadLock.withLock {
                        var profile = socialManager.getUserProfile()
                        profile.totalWorkouts = total
                        socialManager.updateUserProfile(profile)
                    }
                } else {
                    try await persistenceService.saveUserProfile(snapshot.profile)
                }
                remoteReadLock.withLock { progress.acknowledge(.profile, ids: snapshot.profileIDs) }
            } catch {
                print("Profile progress remains pending: \(error)")
            }
        }
        if !snapshot.streakIDs.isEmpty {
            do {
                try await persistenceService.saveStreakData(
                    currentStreak: snapshot.profile.currentStreak,
                    longestStreak: snapshot.profile.longestStreak,
                    lastWorkoutDate: snapshot.lastDate
                )
                remoteReadLock.withLock { progress.acknowledge(.streak, ids: snapshot.streakIDs) }
            } catch {
                print("Streak progress remains pending: \(error)")
            }
        }
    }
}
