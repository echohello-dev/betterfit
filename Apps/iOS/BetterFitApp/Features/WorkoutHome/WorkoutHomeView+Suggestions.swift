import BetterFit
import SwiftUI

// MARK: - Suggested & Frequent Session Builders

extension WorkoutHomeView {
    private struct SuggestionCandidate {
        let type: WorkoutType
        let name: String
        let dayLabel: String?
        var savedExercises: [PlannedExercise]?
    }

    private struct DemoSessionRow {
        let name: String
        let meta: String
        let dim: Bool
    }

    var recordedWorkoutHistory: [Workout] {
        _ = historyRevision
        return betterFit.getWorkoutHistory()
    }

    func buildSuggestedSessions() -> [HomeSessionOption] {
        if isDemoModeActive {
            return demoSuggestedSessions()
        }

        let availableEquipment = gymProfiles.active.equipment
        guard !availableEquipment.isEmpty else { return [] }

        var options: [HomeSessionOption] = []
        for candidate in suggestionCandidates() {
            let compatible = compatibleExercises(
                for: candidate.type,
                equipment: availableEquipment,
                savedExercises: candidate.savedExercises
            )
            guard !compatible.isEmpty else { continue }
            options.append(makeSuggestedOption(candidate: candidate, exercises: compatible))
            if options.count == 3 { break }
        }
        return options
    }

    func buildFrequentSessions() -> [HomeSessionOption] {
        if isDemoModeActive {
            return demoFrequentSessions()
        }

        let entries = FrequentWorkoutEntry.from(workouts: recordedWorkoutHistory)
        return entries.map { entry in
            let planned = entry.lastWorkout.toPlannedExercises()
            let loggedMinutes: Int = {
                if let target = planManager?.configuredDurationMinutes { return target }
                if let duration = entry.lastWorkout.duration, duration.isFinite, duration > 0 {
                    return max(1, Int((duration / 60.0).rounded()))
                }
                return sessionMinutes(exerciseCount: planned.count)
            }()
            let preview = WorkoutPreview(
                name: entry.name,
                eyebrow: "Previous workout",
                duration: loggedMinutes,
                exercises: planned
            )
            return HomeSessionOption(
                id: "frequent-\(entry.id)",
                name: entry.name,
                meta: entry.metaText,
                dim: false,
                preview: preview
            )
        }
    }

    func compatibleExercises(
        for type: WorkoutType,
        equipment: Set<Equipment>,
        savedExercises: [PlannedExercise]? = nil
    ) -> [PlannedExercise] {
        guard !equipment.isEmpty, let manager = planManager else { return [] }
        let planned = savedExercises ?? manager.exercises(for: type)
        return planned.filter { equipment.contains($0.equipmentRequired) }
    }

    // MARK: - Private Builders

    private func suggestionCandidates() -> [SuggestionCandidate] {
        var candidates: [SuggestionCandidate] = []
        var seenTypes: Set<WorkoutType> = []

        if let todayType = workoutType, !exercises.isEmpty {
            seenTypes.insert(todayType)
        }

        if let manager = planManager {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
               let endDate = calendar.date(byAdding: .day, value: 6, to: today) {
                for day in manager.getPlanDays(from: tomorrow, to: endDate) {
                    guard !day.isRest, let type = day.workoutType, !seenTypes.contains(type) else {
                        continue
                    }
                    seenTypes.insert(type)
                    candidates.append(
                        SuggestionCandidate(
                            type: type,
                            name: day.name ?? "\(type.rawValue) Day",
                            dayLabel: day.dayOfWeek,
                            savedExercises: day.exercises
                        )
                    )
                }
            }
        }

        let fallbackTypes: [WorkoutType] = [.fullBody, .upper, .lower, .push, .pull, .legs]
        for type in fallbackTypes where !seenTypes.contains(type) {
            seenTypes.insert(type)
            candidates.append(
                SuggestionCandidate(type: type, name: "\(type.rawValue) Day", dayLabel: nil)
            )
        }
        return candidates
    }

    private func makeSuggestedOption(
        candidate: SuggestionCandidate,
        exercises compatible: [PlannedExercise]
    ) -> HomeSessionOption {
        let minutes = sessionMinutes(exerciseCount: compatible.count)
        let muscles = summarizedMuscles(for: compatible)
        let recovering = isSessionRecovering(compatible)

        var metaParts: [String] = [
            candidate.dayLabel.map { "Up next \($0)" } ?? "\(minutes) min",
            "\(compatible.count) exercises"
        ]
        if !muscles.isEmpty {
            metaParts.append(muscles)
        }
        if recovering {
            metaParts.append("Recovering")
        }

        let preview = WorkoutPreview(
            name: candidate.name,
            eyebrow: "Suggested workout",
            duration: minutes,
            exercises: compatible
        )
        return HomeSessionOption(
            id: "suggested-\(candidate.type.rawValue.lowercased())",
            name: candidate.name,
            meta: metaParts.joined(separator: " · "),
            dim: recovering,
            preview: preview
        )
    }

    private func summarizedMuscles(for planned: [PlannedExercise]) -> String {
        var unique: [String] = []
        for group in planned.flatMap(\.muscleGroups) where !unique.contains(group) {
            unique.append(group)
        }
        switch unique.count {
        case 0:
            return ""
        case 1:
            return unique[0].lowercased()
        case 2:
            return "\(unique[0].lowercased()) and \(unique[1].lowercased())"
        default:
            return unique.prefix(3).map { $0.lowercased() }.joined(separator: ", ")
        }
    }

    private func isSessionRecovering(_ planned: [PlannedExercise]) -> Bool {
        let regions: Set<BodyRegion> = Set(
            planned
                .flatMap(\.muscleGroups)
                .compactMap { groupName in
                    guard let muscle = MuscleGroup(rawValue: groupName.lowercased()) else {
                        return nil
                    }
                    return BodyRegion(rawValue: muscle.bodyMapRegion)
                }
        )
        guard !regions.isEmpty else { return false }
        let recoveringCount = regions.filter { region in
            let status = betterFit.bodyMapManager.getRecoveryStatus(for: region)
            return status == .sore || status == .fatigued
        }.count
        return recoveringCount * 2 >= regions.count
    }

    private func demoSuggestedSessions() -> [HomeSessionOption] {
        let items = [
            DemoSessionRow(
                name: sessionName,
                meta: "Recommended · \(plannedMinutes) min · based on recovery",
                dim: false
            ),
            DemoSessionRow(name: "Legs A", meta: "52 min · quads and glutes", dim: false),
            DemoSessionRow(name: "Push B", meta: "44 min · chest and shoulders", dim: true)
        ]
        return items.compactMap { item in
            guard let preview = previewForName(item.name) else { return nil }
            return HomeSessionOption(
                id: "demo-suggested-\(item.name)",
                name: item.name,
                meta: item.meta,
                dim: item.dim,
                preview: preview
            )
        }
    }

    private func demoFrequentSessions() -> [HomeSessionOption] {
        let items = [
            DemoSessionRow(name: "Pull B", meta: "Done 14 times · last Tuesday", dim: false),
            DemoSessionRow(name: "Push A", meta: "Done 12 times · last Monday", dim: false),
            DemoSessionRow(name: "Legs A", meta: "Done 9 times · last Thursday", dim: false),
            DemoSessionRow(name: "Conditioning", meta: "Done 6 times · last Saturday", dim: false)
        ]
        return items.compactMap { item in
            guard let preview = previewForName(item.name) else { return nil }
            return HomeSessionOption(
                id: "demo-frequent-\(item.name)",
                name: item.name,
                meta: item.meta,
                dim: item.dim,
                preview: preview
            )
        }
    }
}
