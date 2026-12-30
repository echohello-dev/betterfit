import Foundation

/// Remote stores supply a stable account ID and an application-private storage root.
protocol WorkoutProgressOwner {
    var progressAccountID: UUID? { get }
    var progressRoot: URL? { get }
    func creditWorkouts(_ ids: Set<UUID>, pending: Set<UUID>, profile: UserProfile) async throws -> Int
}

extension WorkoutProgressOwner {
    var progressFile: URL? {
        guard let owner = progressAccountID else { return nil }
        return progressRoot?.appendingPathComponent("BetterFit/Progress/\(owner).json")
    }
}

/// Accessed under BetterFit's progress lock. No exercises or profile data are copied.
struct WorkoutProgressJournal {
    private struct Entry: Codable {
        let date: Date
        var needsProfile = true
        var needsStreak = true
        // Older journals have no confirmation. Require a history match before replay.
        var uploaded: Bool?
        // Missing on legacy entries only. A prior absolute write may have
        // committed despite a lost reply. Retain that evidence for reconciliation.
        var targetTotal: Int?
        var usesIDCredit: Bool? = true
    }

    private let file: URL?
    private var entries: [UUID: Entry] = [:]

    init(store: PersistenceProtocol) {
        file = (store as? WorkoutProgressOwner)?.progressFile
        if let file, FileManager.default.fileExists(atPath: file.path) {
            do {
                entries = try JSONDecoder().decode([UUID: Entry].self, from: Data(contentsOf: file))
            } catch {
                print("Could not read pending workout progress: \(error)")
            }
        }
    }

    private var confirmed: [UUID: Entry] { entries.filter { $0.value.uploaded == true } }

    func awaitsUpload(_ id: UUID) -> Bool {
        entries[id].map { $0.uploaded != true } ?? false
    }

    @discardableResult
    mutating func confirmUpload(_ id: UUID) -> Bool {
        guard awaitsUpload(id) else { return false }
        entries[id]?.uploaded = true
        persist()
        return true
    }

    var profileIDs: Set<UUID> {
        Set(confirmed.filter { $0.value.needsProfile && $0.value.targetTotal == nil }.keys)
    }

    var legacyPendingIDs: Set<UUID> {
        profileIDs.filter { entries[$0]?.usesIDCredit == nil }
    }

    var streakIDs: Set<UUID> { Set(confirmed.filter { $0.value.needsStreak }.keys) }
    var streakDates: [Date] { confirmed.values.filter(\.needsStreak).map(\.date).sorted() }

    /// Only a durable entry can take over credit intent from a staged workout.
    @discardableResult
    mutating func record(_ workout: Workout) -> Bool {
        if entries[workout.id] == nil {
            entries[workout.id] = Entry(date: workout.date)
        }
        return persist()
    }

    // Replaying an acknowledged ID refreshes mirrored streaks without incrementing the total.
    mutating func refreshProfileCounters() {
        for id in streakIDs where entries[id]?.needsProfile == false {
            entries[id]?.usesIDCredit = true
            entries[id]?.needsProfile = true
        }
    }

    enum Row { case profile, streak }

    mutating func acknowledge(_ row: Row, ids: Set<UUID>) {
        for id in ids {
            guard var entry = entries[id] else { continue }
            switch row {
            case .profile: entry.needsProfile = false
            case .streak: entry.needsStreak = false
            }
            entries[id] = entry.needsProfile || entry.needsStreak ? entry : nil
        }
        persist()
    }

    @discardableResult
    private func persist() -> Bool {
        guard let file else { return false }
        do {
            if entries.isEmpty {
                if FileManager.default.fileExists(atPath: file.path) {
                    try FileManager.default.removeItem(at: file)
                }
            } else {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try JSONEncoder().encode(entries).write(to: file, options: .atomic)
            }
            return true
        } catch {
            print("Could not persist pending workout progress: \(error)")
            return false
        }
    }
}
