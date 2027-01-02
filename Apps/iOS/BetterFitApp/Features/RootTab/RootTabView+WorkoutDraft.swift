import BetterFit
import SwiftUI

extension RootTabView {

    // MARK: - Isolation

    var draftScope: String? {
        guard let owner = WorkoutDraftStore.ownerScope(
            isGuest: isGuest, userID: user?.id,
            usesLocalPersistence: betterFit.persistenceService is LocalPersistenceService
        ) else { return nil }
        let process = ProcessInfo.processInfo
        if process.arguments.contains("UI_TESTING") {
            guard let testID = process.environment["BETTERFIT_UI_TEST_DRAFT_ID"],
                  UUID(uuidString: testID) != nil else { return nil }
            return "ui-test:\(testID):\(owner)"
        }
        let mode = process.arguments.contains("DEMO_MODE") ? "demo" : "normal"
        return "\(mode):\(owner)"
    }

    var draftStore: WorkoutDraftStore? {
        guard let scope = draftScope,
              let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return WorkoutDraftStore(directory: directory.appendingPathComponent("WorkoutDrafts"), scope: scope)
    }

    // MARK: - Checkpointing

    func checkpointActiveSession() {
        guard !isRestoringSession, !isFinishingSession,
              let store = draftStore, let workout = checkpointWorkout() else { return }
        do {
            try store.save(WorkoutDraft(
                workout: workout, exerciseIndex: activeSession.exerciseIndex,
                setIndex: activeSession.setIndex, restDeadline: activeSession.restDeadline
            ))
        } catch {
            sessionStorageError = "Your latest workout changes could not be saved. "
                + "Please try again before closing the app."
        }
    }

    private func checkpointWorkout() -> Workout? {
        guard var workout = betterFit.getActiveWorkout() else { return nil }
        for index in workout.exercises.indices {
            let exercise = workout.exercises[index]
            guard let pairs = activeSession.setOverrides[exercise.id] else { continue }
            workout.exercises[index].sets = pairs.enumerated().map { offset, pair in
                var set = exercise.sets.indices.contains(offset)
                    ? exercise.sets[offset] : ExerciseSet(reps: pair.reps, weight: pair.load)
                set.reps = pair.reps
                set.weight = pair.load
                return set
            }
        }
        return workout
    }

    // MARK: - Restoration

    @MainActor
    func restoreActiveSession() async {
        if loadedDraftScope != draftScope {
            isRestoringSession = false
            if loadedDraftScope != nil {
                betterFit.cancelWorkout()
                summaryData = nil
                activeWorkoutId = nil
                hasUnrestoredDraft = false
                showActiveSession = false
                activeSession = ActiveSessionState()
            }
            loadedDraftScope = draftScope
        }
        guard let store = draftStore, betterFit.getActiveWorkout() == nil else { return }
        let scope = draftScope
        isRestoringSession = true
        defer { if loadedDraftScope == scope { isRestoringSession = false } }
        do {
            hasUnrestoredDraft = true
            let persistence = betterFit.persistenceService
            let cloud = persistence as? SupabasePersistenceService
            let ownerID = user?.id
            let restored = try await store.loadForRestoration(
                localCompletedWorkoutIDs: {
                    var ids = Set(betterFit.getWorkoutHistory().filter(\.isCompleted).map(\.id))
                    if let cloud {
                        guard let ownerID else { throw SupabasePersistenceService.PersistenceError.notAuthenticated }
                        guard let scope else { throw SupabasePersistenceService.PersistenceError.notAuthenticated }
                        ids.formUnion(try cloud.locallyCompletedWorkoutIDs(for: ownerID, draftScope: scope))
                    }
                    return ids
                },
                allowOfflineResume: cloud != nil,
                fetchHistory: { try await persistence.getWorkouts() }
            )
            guard !Task.isCancelled, loadedDraftScope == scope, draftScope == scope else { return }
            guard let draft = restored else {
                acknowledgeClearedDraft(scope: scope)
                hasUnrestoredDraft = false
                sessionStorageError = nil
                return
            }
            let state = ActiveSessionState()
            state.exerciseIndex = min(draft.exerciseIndex, max(0, draft.workout.exercises.count - 1))
            let sets = draft.workout.exercises.indices.contains(state.exerciseIndex)
                ? draft.workout.exercises[state.exerciseIndex].sets.count : 0
            state.setIndex = min(draft.setIndex, sets)
            state.restDeadline = draft.restDeadline.flatMap { $0 > .now ? $0 : nil }
            activeSession = state
            betterFit.startWorkout(draft.workout)
            activeWorkoutId = draft.workout.id
            hasUnrestoredDraft = false
            sessionStorageError = nil
            // The existing Resume workout control offers explicit resumption.
        } catch {
            guard !Task.isCancelled, loadedDraftScope == scope else { return }
            hasUnrestoredDraft = true
            sessionStorageError = "Your unfinished workout could not be restored. Its saved progress has been kept."
        }
    }

    // MARK: - Completion

    func finishActiveSession() {
        guard !isFinishingSession else { return }
        guard !hasUnrestoredDraft, loadedDraftScope == draftScope,
              WorkoutDraftStore.ownerScope(
                isGuest: isGuest, userID: user?.id,
                usesLocalPersistence: betterFit.persistenceService is LocalPersistenceService
              ) != nil,
              var workout = checkpointWorkout() else {
            summaryData = nil
            return
        }
        checkpointActiveSession()
        workout.isCompleted = true
        workout.duration = Date.now.timeIntervalSince(workout.date)
        let store = draftStore
        isFinishingSession = true
        defer { isFinishingSession = false }
        // Staging is synchronous. Clear any queued success summary before
        // returning on failure, while retaining the active session and draft.
        guard betterFit.completeWorkout(workout, workoutDraftScope: store == nil ? nil : draftScope) else {
            summaryData = nil
            sessionStorageError = "Your workout could not be saved. Your session is still open. Please try again."
            return
        }
        planManager.markDayCompleted(for: workout)
        // Summary and Log describe the same successfully saved snapshot.
        summaryData?.duration = workout.duration ?? 0
        summaryData?.volume = workout.completedVolumeKilograms
        activeWorkoutId = nil
        sessionStorageError = nil
        showActiveSession = false
        NotificationCenter.default.post(name: .workoutCompleted, object: nil)
        do {
            try store?.clear()
            acknowledgeClearedDraft(scope: draftScope)
        } catch {
            sessionStorageError = "Your workout was saved, but its recovery checkpoint could not be removed."
        }
    }

    func acknowledgeClearedDraft(scope: String?) {
        guard let scope, let cloud = betterFit.persistenceService as? SupabasePersistenceService else { return }
        // Once the checkpoint is absent, marker cleanup can retry on the next launch.
        guard let user else { return }
        try? cloud.acknowledgeWorkoutDraftCleared(for: user.id, draftScope: scope)
    }
}

struct WorkoutProgressAlert: ViewModifier {
    @Binding var message: String?
    let enabled: Bool

    func body(content: Content) -> some View {
        content.alert("Workout progress", isPresented: Binding(
            get: { enabled && message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }
}
