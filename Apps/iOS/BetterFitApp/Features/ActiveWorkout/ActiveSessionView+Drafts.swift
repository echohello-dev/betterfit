import BetterFit
import SwiftUI

// MARK: - Drafts (keeps fields editable while typing)

extension ActiveSessionView {

    func draftKey(we: WorkoutExercise, index: Int, kind: String) -> String {
        "\(we.id.uuidString)-\(index)-\(kind)"
    }

    func syncDraftsFromModel(we: WorkoutExercise) {
        let total = setCount(for: we)
        for setIdx in 0..<total {
            let pair = setValues(for: we, index: setIdx)
            // Don't overwrite the field the user is actively typing in.
            if focusedField != .setLoad(setIdx) {
                draftLoad[draftKey(we: we, index: setIdx, kind: "load")] = displayLoad(pair.load)
            }
            if focusedField != .setReps(setIdx) {
                draftReps[draftKey(we: we, index: setIdx, kind: "reps")] = "\(pair.reps)"
            }
        }
        let current = setValues(for: we, index: session.setIndex)
        if focusedField != .headerLoad {
            draftLoad[draftKey(we: we, index: -1, kind: "load")] = displayLoad(current.load)
        }
        if focusedField != .headerReps {
            draftReps[draftKey(we: we, index: -1, kind: "reps")] = "\(current.reps)"
        }
    }

    func displayLoad(_ kilograms: Double) -> String {
        BFFormat.trimmed(weightUnit.convert(kilograms, from: .kg))
    }

    /// Converts the displayed unit back to the session's kilograms.
    func parseLoad(_ raw: String, fallback: Double?) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }
        let cleaned = trimmed.replacingOccurrences(of: ",", with: ".")
        guard cleaned.allSatisfy({ ("0"..."9").contains($0) || $0 == "." }),
              let value = Double(cleaned), value.isFinite, value >= 0 else { return fallback }
        let kilograms = WeightUnitSetting.kg.convert(value, from: weightUnit)
        // Whole-number displays use Int. Validate both units before formatting,
        // including a later switch from kilograms to pounds.
        guard WeightUnitSetting.allCases.allSatisfy({ unit in
            let displayed = unit.convert(kilograms, from: .kg)
            return displayed.isFinite && displayed >= 0 && displayed < Double(Int.max)
        }) else { return fallback }
        if let fallback, displayLoad(fallback) == trimmed { return fallback }
        return kilograms
    }

    func parseReps(_ raw: String, fallback: Int?) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.allSatisfy({ ("0"..."9").contains($0) }),
              let value = Int(trimmed), value > 0 else { return fallback }
        return value
    }

    // MARK: - Draft bindings

    func headerLoadDraft(for we: WorkoutExercise) -> Binding<String> {
        let key = draftKey(we: we, index: -1, kind: "load")
        return Binding(
            get: { draftLoad[key] ?? displayLoad(setValues(for: we, index: session.setIndex).load) },
            set: { draftLoad[key] = $0 }
        )
    }

    func headerRepsDraft(for we: WorkoutExercise) -> Binding<String> {
        let key = draftKey(we: we, index: -1, kind: "reps")
        return Binding(
            get: { draftReps[key] ?? "\(setValues(for: we, index: session.setIndex).reps)" },
            set: { draftReps[key] = $0 }
        )
    }

    func setLoadDraft(we: WorkoutExercise, index: Int) -> Binding<String> {
        let key = draftKey(we: we, index: index, kind: "load")
        return Binding(
            get: { draftLoad[key] ?? displayLoad(setValues(for: we, index: index).load) },
            set: { draftLoad[key] = $0 }
        )
    }

    func setRepsDraft(we: WorkoutExercise, index: Int) -> Binding<String> {
        let key = draftKey(we: we, index: index, kind: "reps")
        return Binding(
            get: { draftReps[key] ?? "\(setValues(for: we, index: index).reps)" },
            set: { draftReps[key] = $0 }
        )
    }

    // MARK: - Commit

    func commitHeaderLoad(we: WorkoutExercise) {
        let key = draftKey(we: we, index: -1, kind: "load")
        let raw = draftLoad[key] ?? ""
        let pair = setValues(for: we, index: session.setIndex)
        let load = parseLoad(raw, fallback: pair.load) ?? pair.load
        updateSet(we: we, index: session.setIndex, load: load, reps: pair.reps)
    }

    func commitHeaderReps(we: WorkoutExercise) {
        let key = draftKey(we: we, index: -1, kind: "reps")
        let raw = draftReps[key] ?? ""
        let pair = setValues(for: we, index: session.setIndex)
        let value = parseReps(raw, fallback: pair.reps) ?? pair.reps
        updateSet(we: we, index: session.setIndex, load: pair.load, reps: value)
    }

    func commitSetLoad(we: WorkoutExercise, index: Int) {
        let key = draftKey(we: we, index: index, kind: "load")
        let raw = draftLoad[key] ?? ""
        let pair = setValues(for: we, index: index)
        let load = parseLoad(raw, fallback: pair.load) ?? pair.load
        updateSet(we: we, index: index, load: load, reps: pair.reps)
    }

    func commitSetReps(we: WorkoutExercise, index: Int) {
        let key = draftKey(we: we, index: index, kind: "reps")
        let raw = draftReps[key] ?? ""
        let pair = setValues(for: we, index: index)
        let value = parseReps(raw, fallback: pair.reps) ?? pair.reps
        updateSet(we: we, index: index, load: pair.load, reps: value)
    }

    func commitFocusedField() {
        guard let we = current else { return }
        switch focusedField {
        case .headerLoad: commitHeaderLoad(we: we)
        case .headerReps: commitHeaderReps(we: we)
        case .setLoad(let setIdx): commitSetLoad(we: we, index: setIdx)
        case .setReps(let setIdx): commitSetReps(we: we, index: setIdx)
        case .none: break
        }
    }
}
