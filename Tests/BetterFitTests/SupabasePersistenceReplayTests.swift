@testable import BetterFit
import Foundation
import XCTest

final class SupabasePersistenceReplayTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let alice = UUID()

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private func service(_ stub: SupabaseStub, _ user: UUID) async throws -> SupabasePersistenceService {
        SupabasePersistenceService(supabaseClient: try await stub.client(userID: user), storageRoot: root)
    }

    func testNewestFirstPendingBatchExtendsStreakAcrossRelaunch() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let calendar = Calendar.current
        // Keep the saved streak active regardless of the day the test runs.
        let sunday = try XCTUnwrap(calendar.nextDate(
            after: Date(), matching: DateComponents(hour: 12, weekday: 1), matchingPolicy: .nextTime
        ))
        let monday = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: sunday))
        let tuesday = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: sunday))
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 40))
        try await cloud.saveStreakData(currentStreak: 3, longestStreak: 8, lastWorkoutDate: sunday)
        let older = Workout(name: "Monday", date: monday, duration: 90, isCompleted: true)
        let newer = Workout(name: "Tuesday", date: tuesday, duration: 90, isCompleted: true)
        try cloud.stage(newer, firstCredit: true)
        try cloud.stage(older, firstCredit: true)

        // Exercise the startup ordering directly, independent of filesystem enumeration.
        let newestFirst = cloud.pendingCompletions().sorted { $0.workout.date > $1.workout.date }
        XCTAssertEqual(newestFirst.map(\.workout.id), [newer.id, older.id])
        XCTAssertEqual(BetterFit.pendingInReplayOrder(newestFirst).map(\.workout.id), [older.id, newer.id])

        for _ in 0..<2 {
            let app = BetterFit(persistenceService: try await service(stub, alice))
            await app.initialLoad?.value
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
            XCTAssertEqual(stub.rows("workouts").compactMap { $0["name"] as? String }, ["Monday", "Tuesday"])
            let saved = try await cloud.getStreakData()
            XCTAssertEqual(saved.currentStreak, 5)
            XCTAssertEqual(saved.longestStreak, 8)
            XCTAssertEqual(saved.lastWorkoutDate, tuesday)
            let profile = try await cloud.getUserProfile()
            XCTAssertEqual(profile?.totalWorkouts, 42)
            XCTAssertEqual(app.socialManager.getCurrentStreak(), 5)
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 42)
        }
    }
}
