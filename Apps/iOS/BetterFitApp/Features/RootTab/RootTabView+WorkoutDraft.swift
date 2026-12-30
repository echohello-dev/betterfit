import BetterFit
import SwiftUI

extension RootTabView {

    // MARK: - Isolation

    var draftScope: String? {
        // During sign-in, wait for the account's persistence instance to replace
        // guest persistence before attempting to restore that account's draft.
        guard isGuest || !(betterFit.persistenceService is LocalPersistenceService) else { return nil }
        let owner: String
        if isGuest {
            owner = "guest"
        } else if let user {
            owner = user.id.uuidString
        } else {
            return nil
        }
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
            if loadedDraftScope != nil {
                finishSessionTask?.cancel()
                betterFit.cancelWorkout()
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
            guard try store.load() != nil else {
                hasUnrestoredDraft = false
                return
            }
            hasUnrestoredDraft = true
            let history = try await betterFit.persistenceService.getWorkouts()
            guard !Task.isCancelled, loadedDraftScope == scope else { return }
            // A process may terminate after history is saved but before clearing
            // its checkpoint. Never offer that workout for completion again.
            let completedIDs = Set(history.filter(\.isCompleted).map(\.id))
            guard let draft = try store.load(completedWorkoutIDs: completedIDs) else {
                hasUnrestoredDraft = false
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
            // The existing Resume workout control offers explicit resumption.
        } catch {
            guard !Task.isCancelled, loadedDraftScope == scope else { return }
            hasUnrestoredDraft = true
            sessionStorageError = "Your unfinished workout could not be restored. Its saved progress has been kept."
        }
    }

    // MARK: - Completion

    func finishActiveSession() {
        guard !isFinishingSession, var workout = checkpointWorkout() else { return }
        checkpointActiveSession()
        workout.isCompleted = true
        workout.duration = Date.now.timeIntervalSince(workout.date)
        let store = draftStore
        let scope = draftScope
        isFinishingSession = true
        finishSessionTask = Task { @MainActor in
            defer { isFinishingSession = false }
            do {
                guard !Task.isCancelled else { return }
                guard !Task.isCancelled, loadedDraftScope == scope,
                      betterFit.getActiveWorkout()?.id == workout.id else { return }
                // Completion stages the workout before changing session state.
                // A failed stage must leave both the session and draft intact.
                guard betterFit.completeWorkout(workout) else {
                    sessionStorageError = "Your workout could not be saved. Your session is still open. Please try again."
                    return
                }
                activeWorkoutId = nil
                showActiveSession = false
                NotificationCenter.default.post(name: .workoutCompleted, object: nil)
                try store?.clear()
            } catch {
                sessionStorageError = "Your workout could not be fully saved. Please try again."
            }
        }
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
