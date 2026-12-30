import Foundation

/// Remote stores supply a stable account ID and an application-private storage root.
protocol WorkoutProgressOwner {
    var progressAccountID: UUID? { get }
    var progressRoot: URL? { get }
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
        var targetTotal: Int?
        // Older journals have no confirmation. Require a history match before replay.
        var uploaded: Bool?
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

    var profileIDs: Set<UUID> { Set(confirmed.filter { $0.value.needsProfile }.keys) }
    var streakIDs: Set<UUID> { Set(confirmed.filter { $0.value.needsStreak }.keys) }
    var streakDates: [Date] { confirmed.values.filter(\.needsStreak).map(\.date).sorted() }

    mutating func record(_ workout: Workout) {
        guard entries[workout.id] == nil else { return }
        entries[workout.id] = Entry(date: workout.date)
        persist()
    }

    // A successful upsert can lose its reply. Reapply the absolute target in that
    // case, adding only finishes that have never been included in a write.
    func reconciledTotal(saved: Int) -> Int {
        let pending = confirmed.values.filter(\.needsProfile)
        let target = pending.compactMap(\.targetTotal).max() ?? 0
        return max(saved, target) + pending.filter { $0.targetTotal == nil }.count
    }

    mutating func prepareProfile(total: Int, ids: Set<UUID>) {
        for id in ids { entries[id]?.targetTotal = total }
        persist()
    }

    // The profile can have been credited while the streak was unavailable.
    // Refresh its mirrored streak counters without applying the count again.
    mutating func refreshProfileCounters(total: Int) {
        for id in streakIDs where entries[id]?.needsProfile == false {
            entries[id]?.needsProfile = true
            entries[id]?.targetTotal = total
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

    private func persist() {
        guard let file else { return }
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
        } catch {
            print("Could not persist pending workout progress: \(error)")
        }
    }
}
