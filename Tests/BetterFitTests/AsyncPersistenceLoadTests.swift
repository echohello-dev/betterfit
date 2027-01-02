import Foundation
import Testing

@testable import BetterFit

// MARK: - Out-of-order uploads

extension AsyncPersistenceLoadTests {
    @Test func delayedUploadCreditsTotalWithoutRewindingStreak() async throws {
        let calendar = Calendar.current
        // Keep Tuesday within the active streak window regardless of the test run date.
        let tuesday = try #require(calendar.nextDate(
            after: Date(), matching: DateComponents(hour: 18, weekday: 3), matchingPolicy: .nextTime
        ))
        var monday = remoteWorkout()
        monday.date = try #require(calendar.date(byAdding: .hour, value: -34, to: tuesday))
        var wednesday = remoteWorkout()
        wednesday.date = try #require(calendar.date(byAdding: .hour, value: 14, to: tuesday))

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }

        let offline = try await launch(store)
        store.failure = "rejected"
        _ = try await finish(monday, app: offline, store: store)
        #expect(store.profile.totalWorkouts == 40)

        // A second device saved Tuesday before Monday's upload could succeed.
        store.failure = nil
        store.streak = Streak(currentStreak: 3, longestStreak: 20, lastWorkoutDate: tuesday)
        store.profile.currentStreak = 3
        store.profile.totalWorkouts = 41
        let retry = try await launch(store)
        _ = try await finish(monday, app: retry, store: store)
        #expect(store.streak.lastWorkoutDate == tuesday)
        #expect(store.streak.currentStreak == 3)
        #expect(store.streak.longestStreak == 20)
        #expect(store.profile.totalWorkouts == 42)

        let restored = try await launch(store)
        #expect(restored.socialManager.getLastWorkoutDate() == tuesday)
        #expect(restored.socialManager.getCurrentStreak() == 3)
        #expect(restored.socialManager.getLongestStreak() == 20)
        _ = try await finish(monday, app: restored, store: store)
        #expect(store.profile.totalWorkouts == 42)
        _ = try await finish(wednesday, app: restored, store: store)
        let next = try await launch(store)
        #expect(next.socialManager.getLastWorkoutDate() == wednesday.date)
        #expect(next.socialManager.getCurrentStreak() == 4)
        #expect(next.socialManager.getLongestStreak() == 20)
        #expect(next.socialManager.getUserProfile().totalWorkouts == 43)
    }
}

// MARK: - Cross-device profile credit

extension AsyncPersistenceLoadTests {
    @Test func onlyUnattemptedLegacyCreditCanClaimUnknownHistory() async throws {
        struct LegacyEntry: Codable {
            var date = Date()
            var needsProfile = true
            var needsStreak = false
            var uploaded = true
            var targetTotal: Int?
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        let file = try #require(store.progressFile)
        let counted = remoteWorkout()
        let pending = remoteWorkout()
        let ambiguous = remoteWorkout()
        store.historicalIDs = [counted.id, pending.id, ambiguous.id]
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }

        store.failure = "profileWrite"
        let app = try await launch(store)
        _ = try await finish(counted, app: app, store: store)
        store.failure = nil
        let retry = try await launch(store)
        #expect(retry.socialManager.getUserProfile().totalWorkouts == 40)

        try await store.saveWorkout(pending)
        try await store.saveWorkout(ambiguous)
        let entries = [pending.id: LegacyEntry(), ambiguous.id: LegacyEntry(targetTotal: 41)]
        try JSONEncoder().encode(entries).write(to: file)
        for _ in 0..<2 {
            let restored = try await launch(store)
            #expect(restored.socialManager.getUserProfile().totalWorkouts == 41)
            let remaining = try JSONDecoder().decode([UUID: LegacyEntry].self, from: Data(contentsOf: file))
            #expect(remaining.count == 1)
            #expect(remaining[ambiguous.id]?.targetTotal == 41)
        }
    }

    @Test(arguments: [true, false])
    func deletedUploadCannotBlockLaterCredit(reconnectBeforeFinish: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        let file = try #require(store.progressFile)
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }

        let app = try await launch(store)
        let deleted = remoteWorkout()
        let retained = remoteWorkout()
        store.failure = "profileWrite"
        _ = try await finish(deleted, app: app, store: store)
        try await store.deleteWorkout(deleted.id)
        #expect(FileManager.default.fileExists(atPath: file.path))
        if reconnectBeforeFinish { store.failure = nil }
        _ = try await finish(retained, app: app, store: store)
        #expect(store.profile.totalWorkouts == (reconnectBeforeFinish ? 41 : 40))
        #expect(FileManager.default.fileExists(atPath: file.path) == !reconnectBeforeFinish)

        store.failure = nil
        for _ in 0..<2 {
            let restored = try await launch(store)
            #expect(restored.getWorkoutHistory().map(\.id) == [retained.id])
            #expect(restored.socialManager.getUserProfile().totalWorkouts == 41)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test(arguments: [true, false])
    func equalCloudTotalsRequireDistinctWorkoutAcknowledgements(lostReply: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        let first = remoteWorkout()
        let second = remoteWorkout()
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }

        store.failure = lostReply ? "lostReply" : "profileWrite"
        let deviceA = try await launch(store)
        _ = try await finish(first, app: deviceA, store: store)
        store.failure = nil
        if !lostReply {
            // B shares cloud storage but has its own local journal.
            store.progressRoot = root.appendingPathComponent("deviceB")
            let deviceB = try await launch(store)
            _ = try await finish(second, app: deviceB, store: store)
            store.progressRoot = root
        }
        #expect(store.profile.totalWorkouts == 41)
        let file = try #require(store.progressFile)
        #expect(FileManager.default.fileExists(atPath: file.path))

        for _ in 0..<2 {
            let restored = try await launch(store)
            let expected = lostReply ? 41 : 42
            #expect(restored.socialManager.getUserProfile().totalWorkouts == expected)
            #expect(store.profile.totalWorkouts == expected)
            #expect(store.profile.longestStreak == 20)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }
}

struct AsyncPersistenceLoadTests {
    private enum StubError: Error {
        case profileReadFailed
        case streakReadFailed
    }

    @Test(arguments: [true, false], [true, false])
    func protectsUnreadStreakAndProfileRows(hasSavedStreak: Bool, hasProfile: Bool) async throws {
        let savedWorkout = remoteWorkout()
        let persistence = PartialPersistenceService(
            workouts: [savedWorkout], hasSavedStreak: hasSavedStreak, hasProfile: hasProfile)

        let (notifications, continuation) = AsyncStream<BetterFit>.makeStream()
        let token = NotificationCenter.default.addObserver(
            forName: BetterFit.historyDidChangeNotification,
            object: nil,
            queue: nil
        ) { notification in
            guard let source = notification.object as? BetterFit else { return }
            continuation.yield(source)
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            continuation.finish()
            persistence.writes.continuation.finish()
            persistence.saved.continuation.finish()
        }
        defer {
            timeout.cancel()
            NotificationCenter.default.removeObserver(token)
            continuation.finish()
        }

        let betterFit = BetterFit(persistenceService: persistence)
        let received = await notifications.first { $0 === betterFit }
        try #require(received != nil, "Timed out waiting for history notification after partial load")

        #expect(betterFit.getWorkoutHistory().map(\.id) == [savedWorkout.id])
        #expect(betterFit.socialManager.getCurrentStreak() == (hasSavedStreak ? 2 : 1))
        let expectedBest = hasSavedStreak ? 20 : (hasProfile ? 15 : 1)
        #expect(betterFit.socialManager.getLongestStreak() == expectedBest)

        let savedIDs = try await exerciseRetries(
            betterFit, persistence, savedWorkout, hasProfile, hasSavedStreak, expectedBest
        )

        let relaunched = BetterFit(persistenceService: persistence)
        let loaded = await notifications.first { $0 === relaunched }
        try #require(loaded != nil)
        #expect(Set(relaunched.getWorkoutHistory().map(\.id)) == savedIDs.union([savedWorkout.id]))
        #expect(relaunched.socialManager.getUserProfile().id == persistence.profileID)
        #expect(relaunched.socialManager.getUserProfile().totalWorkouts == 42)
        #expect(relaunched.socialManager.getCurrentStreak() == 3)
        #expect(relaunched.socialManager.getLongestStreak() == 20)
    }

    private func remoteWorkout() -> Workout {
        let bench = Exercise(
            name: "Bench Press",
            equipmentRequired: .barbell,
            muscleGroups: [.chest]
        )
        return Workout(
            name: "Remote Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [ExerciseSet(reps: 8, weight: 60, isCompleted: true)]
                )
            ],
            date: Date(),
            duration: 1800,
            isCompleted: true
        )
    }

    private func exerciseRetries(
        _ betterFit: BetterFit, _ persistence: PartialPersistenceService, _ savedWorkout: Workout,
        _ hasProfile: Bool, _ hasSavedStreak: Bool, _ expectedBest: Int
    ) async throws -> Set<UUID> {
        let next = Workout(name: "Next", exercises: savedWorkout.exercises, isCompleted: true)
        let another = Workout(name: "Another", exercises: savedWorkout.exercises, isCompleted: true)
        for workout in [next, another] {
            betterFit.completeWorkout(workout, saveToHealthKit: false)
            var writes: [String: Int] = [:]
            for await (row, best) in persistence.writes.stream {
                writes[row] = best
                if row == "recovery" { break }
            }
            #expect(writes["recovery"] == 1)
            #expect(writes["profile"] == (hasProfile ? expectedBest : nil))
            #expect(writes["streak"] == (hasSavedStreak ? expectedBest : nil))
        }
        #expect(persistence.profileReads == (hasProfile ? 1 : 3))
        #expect(persistence.streakReads == (hasSavedStreak ? 1 : 3))

        // Retrying a saved ID triggers reconciliation without another credit.
        persistence.reconnect()
        betterFit.completeWorkout(another, saveToHealthKit: false)
        let saved = await persistence.writes.stream.first { $0.0 == "recovery" }
        try #require(saved != nil)
        var savedIDs = Set<UUID>()
        for await id in persistence.saved.stream {
            savedIDs.insert(id)
            if savedIDs.count == 2 { break }
        }
        #expect(savedIDs.count == 2)
        #expect(persistence.profileReads == (hasProfile ? 1 : 4))
        #expect(persistence.streakReads == (hasSavedStreak ? 1 : 4))
        #expect(persistence.profile.id == persistence.profileID)
        #expect(persistence.profile.totalWorkouts == 42)
        #expect(persistence.profile.longestStreak == 20)
        #expect(persistence.streak.currentStreak == 3)

        return savedIDs
    }

    @Test(arguments: ["profile", "streak", "both", "profileWrite", "streakWrite", "lostReply"])
    func recoversPendingProgressOnNextLaunch(failure: String) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(
            workouts: [], hasSavedStreak: !["streak", "both"].contains(failure),
            hasProfile: !["profile", "both"].contains(failure)
        )
        store.progressRoot = root
        store.failure = failure
        let other = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        other.progressRoot = root
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.saved.continuation.finish()
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }

        var app: BetterFit? = try await launch(store)
        let workout = remoteWorkout()
        app?.completeWorkout(workout, saveToHealthKit: false)
        let uploaded = await store.saved.stream.first { $0 == workout.id }
        try #require(uploaded != nil)
        let finished = await store.writes.stream.first { $0.0 == "recovery" }
        try #require(finished != nil)
        app = nil
        let file = try #require(store.progressFile)
        let contents = try String(contentsOf: file, encoding: .utf8)
        #expect(contents.contains(workout.id.uuidString))
        #expect(!contents.contains(workout.name))
        #expect(!contents.contains("Bench Press"))

        let otherApp = try await launch(other)
        #expect(otherApp.socialManager.getUserProfile().totalWorkouts == 40)
        #expect(otherApp.socialManager.getCurrentStreak() == 2)
        #expect(FileManager.default.fileExists(atPath: file.path))
        store.reconnect()
        store.failure = nil
        for _ in 0..<2 {
            let restored = try await launch(store)
            #expect(restored.getWorkoutHistory().map(\.id) == [workout.id])
            #expect(restored.socialManager.getUserProfile().id == store.profileID)
            #expect(restored.socialManager.getUserProfile().totalWorkouts == 41)
            #expect(store.profile.totalWorkouts == 41)
            #expect(store.profile.longestStreak == 20)
            #expect(store.streak.currentStreak == 3)
            #expect(store.streak.longestStreak == 20)
        }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test(arguments: ["rejected", "uploadReplyLost"])
    func waitsForConfirmedUploadBeforeCrediting(failure: String) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        store.failure = failure
        let file = try #require(store.progressFile)
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }

        let workout = remoteWorkout()
        var app = try await launch(store)
        let writes = try await finish(workout, app: app, store: store)
        #expect(writes.isEmpty)
        #expect(store.profile.totalWorkouts == 40)
        #expect(store.streak.currentStreak == 2)
        #expect(FileManager.default.fileExists(atPath: file.path))

        store.failure = nil
        app = try await launch(store)
        if failure == "rejected" {
            #expect(app.getWorkoutHistory().isEmpty)
            #expect(store.profile.totalWorkouts == 40)
            #expect(store.streak.currentStreak == 2)
            #expect(FileManager.default.fileExists(atPath: file.path))
            let other = remoteWorkout()
            _ = try await finish(other, app: app, store: store)
            #expect(store.profile.totalWorkouts == 41)
            #expect(FileManager.default.fileExists(atPath: file.path))
            _ = try await finish(workout, app: app, store: store)
        }
        let expected = failure == "rejected" ? 42 : 41
        #expect(store.profile.totalWorkouts == expected)
        #expect(store.streak.currentStreak == 3)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let beforeRetry = store.progressWrites
        #expect(beforeRetry == (failure == "rejected" ? 4 : 2))
        _ = try await finish(workout, app: app, store: store)
        #expect(store.progressWrites == beforeRetry)
        let final = try await launch(store)
        #expect(final.socialManager.getUserProfile().totalWorkouts == expected)
        #expect(final.socialManager.getCurrentStreak() == 3)
        #expect(final.socialManager.getLongestStreak() == 20)
    }

    private func finish(_ workout: Workout, app: BetterFit, store: PartialPersistenceService) async throws -> [String] {
        app.completeWorkout(workout, saveToHealthKit: false)
        var rows: [String] = []
        for await (row, _) in store.writes.stream {
            if row == "recovery" { return rows }
            rows.append(row)
        }
        throw StubError.streakReadFailed
    }

    private func launch(_ store: PartialPersistenceService) async throws -> BetterFit {
        let (events, continuation) = AsyncStream<BetterFit>.makeStream()
        let token = NotificationCenter.default.addObserver(
            forName: BetterFit.historyDidChangeNotification, object: nil, queue: nil
        ) { event in
            if let source = event.object as? BetterFit { continuation.yield(source) }
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            continuation.finish()
        }
        defer {
            timeout.cancel()
            NotificationCenter.default.removeObserver(token)
            continuation.finish()
        }
        let app = BetterFit(persistenceService: store)
        let loaded = await events.first { $0 === app }
        return try #require(loaded)
    }
}

private extension AsyncPersistenceLoadTests {
    final class PartialPersistenceService: PersistenceProtocol, WorkoutProgressOwner {
        var progressAccountID: UUID? { profileID }
        var progressRoot: URL?
        var failure: String?
        var startupGate: AsyncStream<Void>?
        private var workouts: [Workout]
        private let lock = NSLock()
        let saved = AsyncStream<UUID>.makeStream()

        private var hasSavedStreak: Bool
        private var hasProfile: Bool
        var historicalIDs = Set<UUID>()
        private var creditedIDs = Set<UUID>()
        var progressWrites = 0
        var profileReads = 0
        var streakReads = 0
        let profileID = UUID()
        var profile: UserProfile
        var streak = Streak(
            currentStreak: 2, longestStreak: 20,
            lastWorkoutDate: Calendar.current.date(byAdding: .day, value: -1, to: Date())
        )

        func reconnect() {
            hasProfile = true
            hasSavedStreak = true
        }

        let writes = AsyncStream<(String, Int)>.makeStream()

        init(workouts: [Workout], hasSavedStreak: Bool, hasProfile: Bool) {
            profile = UserProfile(id: profileID, username: "Test", longestStreak: 15, totalWorkouts: 40)
            self.hasProfile = hasProfile
            self.hasSavedStreak = hasSavedStreak
            self.workouts = workouts
        }

        func saveWorkout(_ workout: Workout) async throws {
            if failure == "rejected" { throw URLError(.notConnectedToInternet) }
            lock.withLock {
                workouts.removeAll { $0.id == workout.id }
                workouts.append(workout)
            }
            saved.continuation.yield(workout.id)
            if failure == "uploadReplyLost" { throw URLError(.timedOut) }
        }
        func getWorkouts() async throws -> [Workout] {
            if let startupGate { for await _ in startupGate { break } }
            return lock.withLock { workouts }
        }
        func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] {
            lock.withLock { workouts }
        }
        func deleteWorkout(_ workoutId: UUID) async throws {
            lock.withLock { workouts.removeAll { $0.id == workoutId } }
        }
        func saveTemplate(_ template: WorkoutTemplate) async throws {}
        func getTemplates() async throws -> [WorkoutTemplate] { [] }
        func deleteTemplate(_ templateId: UUID) async throws {}
        func savePlan(_ plan: TrainingPlan) async throws {}
        func getActivePlan() async throws -> TrainingPlan? { nil }
        func getPlans() async throws -> [TrainingPlan] { [] }
        func deletePlan(_ planId: UUID) async throws {}
        func creditWorkouts(_ ids: Set<UUID>, pending: Set<UUID>, profile: UserProfile) async throws -> Int {
            if failure == "profileWrite" { throw StubError.profileReadFailed }
            let owned = lock.withLock { ids.intersection(workouts.map(\.id)) }
            guard !owned.isEmpty else { return self.profile.totalWorkouts }
            var updated = profile
            let eligible = owned.subtracting(historicalIDs.subtracting(pending))
            updated.totalWorkouts = self.profile.totalWorkouts + eligible.subtracting(creditedIDs).count
            creditedIDs.formUnion(eligible)
            try await saveUserProfile(updated)
            return updated.totalWorkouts
        }
        func saveUserProfile(_ profile: UserProfile) async throws {
            if failure == "profileWrite" { throw StubError.profileReadFailed }
            progressWrites += 1
            self.profile = profile
            if failure == "lostReply" { throw StubError.profileReadFailed }
            writes.continuation.yield(("profile", profile.longestStreak))
        }
        func getUserProfile() async throws -> UserProfile? {
            profileReads += 1
            guard hasProfile else { throw StubError.profileReadFailed }
            return profile
        }
        let snapshotStarted = AsyncStream<Void>.makeStream()
        let resumeSnapshot = AsyncStream<Void>.makeStream()
        var delaySnapshot = false
        var recovery: BodyMapRecovery?
        func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {
            // Only the delayed-read fixture supplies a persistent recovery baseline.
            lock.withLock {
                if self.recovery != nil { self.recovery = recovery }
            }
            writes.continuation.yield(("recovery", 1))
        }
        func getBodyMapRecovery() async throws -> BodyMapRecovery? {
            let snapshot = lock.withLock { recovery }
            if delaySnapshot {
                snapshotStarted.continuation.yield(())
                _ = await resumeSnapshot.stream.first { true }
            }
            return snapshot
        }
        func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) async throws {
            if failure == "streakWrite" { throw StubError.streakReadFailed }
            progressWrites += 1
            streak = Streak(
                currentStreak: currentStreak, longestStreak: longestStreak, lastWorkoutDate: lastWorkoutDate
            )
            writes.continuation.yield(("streak", longestStreak))
        }
        func getStreakData() async throws -> (
            currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?
        ) {
            streakReads += 1
            guard hasSavedStreak else { throw StubError.streakReadFailed }
            return (streak.currentStreak, streak.longestStreak, streak.lastWorkoutDate)
        }
        func clearAllData() async throws {}
    }
}

// MARK: - Training credit

extension AsyncPersistenceLoadTests {
    @Test func emptyTrackedFinishCreatesNoPendingCreditDuringOutage() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: false, hasProfile: false)
        store.progressRoot = root
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.saved.continuation.finish()
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }
        let app = try await launch(store)
        let quick = Workout(name: "Quick workout", duration: 95, isCompleted: true, tracksSets: true)
        app.completeWorkout(quick, saveToHealthKit: false)
        let uploaded = await store.saved.stream.first { $0 == quick.id }
        try #require(uploaded != nil)
        let finished = await store.writes.stream.first { $0.0 == "recovery" }
        try #require(finished != nil)
        let file = try #require(store.progressFile)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(app.socialManager.getCurrentStreak() == 0)

        store.reconnect()
        let restored = try await launch(store)
        let history = restored.getWorkoutHistory()
        #expect(history.map(\.id) == [quick.id])
        #expect(WeeklyTargetsSummary(workouts: history).workoutsDone == 0)
        #expect(restored.socialManager.getUserProfile().totalWorkouts == 40)
        #expect(restored.socialManager.getCurrentStreak() == 2)
        #expect(restored.socialManager.getLongestStreak() == 20)
    }

    @Test(arguments: [true, false])
    func sameIDReplacementCreditsOnlyTheFirstLoggedFinish(rejectFirstEdit: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        var app = try await launch(store)
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }
        var workout = remoteWorkout()
        workout.exercises[0].sets[0].isCompleted = false
        let stale = workout
        let unlogged = try await finish(workout, app: app, store: store)
        #expect(unlogged.isEmpty)
        #expect(app.bodyMapManager.getRecoveryStatus(for: .chest) == .recovered)
        workout.exercises[0].sets[0].isCompleted = true
        if rejectFirstEdit {
            store.failure = "rejected"
            let rejected = try await finish(workout, app: app, store: store)
            #expect(rejected.isEmpty)
            store.failure = nil
            app = try await launch(store)
            // An older remote row with this ID still has zero logged sets.
            #expect(store.progressWrites == 0)
            #expect(store.profile.totalWorkouts == 40)
        }
        for attempt in 1...2 {
            if attempt == 2 {
                app.completeWorkout(stale, saveToHealthKit: false)
                #expect(app.getWorkoutHistory().first?.completedSetCount == 1)
                #expect(!workout.completionAction(in: app.getWorkoutHistory()).writesHealthKit)
            }
            let rows = try await finish(workout, app: app, store: store)
            #expect(rows == (attempt == 1 ? ["profile", "streak"] : []))
            #expect(app.bodyMapManager.getRecoveryStatus(for: .chest) == .fatigued)
            #expect(store.profile.totalWorkouts == 41)
            #expect(store.streak.currentStreak == 3)
        }
        let restored = try await launch(store)
        let history = restored.getWorkoutHistory()
        #expect(history.map(\.id) == [workout.id])
        #expect(WeeklyTargetsSummary(workouts: history).workoutsDone == 1)
        #expect(restored.socialManager.getUserProfile().totalWorkouts == 41)
        #expect(store.progressWrites == 2)
    }
}

extension AsyncPersistenceLoadTests {
    @MainActor
    @Test func delayedRecoveryIncludesBothFinishesOnceAfterRestart() async throws {
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        var saved = BodyMapRecovery()
        saved.regions[.shoulders] = .slightlyFatigued
        store.recovery = saved
        store.delaySnapshot = true
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            store.snapshotStarted.continuation.finish()
            store.resumeSnapshot.continuation.finish()
            store.writes.continuation.finish()
        }
        defer { timeout.cancel() }
        func logged(_ group: MuscleGroup) -> Workout {
            let exercise = Exercise(name: "Synthetic", equipmentRequired: .dumbbell, muscleGroups: [group])
            let set = ExerciseSet(reps: 8, weight: 10, isCompleted: true)
            return Workout(name: "Synthetic", exercises: [WorkoutExercise(exercise: exercise, sets: [set])],
                           isCompleted: true, tracksSets: true)
        }
        let app = BetterFit(persistenceService: store)
        let started = await store.snapshotStarted.stream.first { true }
        try #require(started != nil)
        let first = logged(.chest)
        let second = logged(.back)
        #expect(app.completeWorkout(first, saveToHealthKit: false))
        store.resumeSnapshot.continuation.yield(())
        await app.initialLoad?.value
        store.delaySnapshot = false
        let write = await store.writes.stream.first { $0.0 == "recovery" }
        try #require(write != nil)
        #expect(app.bodyMapManager.getRecoveryStatus(for: .chest) == .fatigued)
        _ = try await finish(second, app: app, store: store)
        let next = BetterFit(persistenceService: store)
        await next.initialLoad?.value
        for instance in [app, next] {
            let history = instance.getWorkoutHistory()
            #expect(history.count == 2)
            #expect(Set(history.map(\.id)) == [first.id, second.id])
            #expect(instance.bodyMapManager.getRecoveryStatus(for: .shoulders) == .slightlyFatigued)
            #expect(instance.bodyMapManager.getRecoveryStatus(for: .chest) == .fatigued)
            #expect(instance.bodyMapManager.getRecoveryStatus(for: .back) == .fatigued)
        }
    }
}
// MARK: - Custom persistence

extension AsyncPersistenceLoadTests {
    @Test func customUploadStartsBeforeStartupHistoryReturns() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PartialPersistenceService(workouts: [], hasSavedStreak: true, hasProfile: true)
        store.progressRoot = root
        let gate = AsyncStream<Void>.makeStream()
        store.startupGate = gate.stream
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            store.saved.continuation.finish()
        }
        let app = BetterFit(persistenceService: store)
        let workout = remoteWorkout()
        #expect(app.completeWorkout(workout, saveToHealthKit: false))
        let saved = await store.saved.stream.first { _ in true }
        timeout.cancel()
        gate.continuation.finish()
        #expect(saved == workout.id)
        await app.initialLoad?.value
    }
}
