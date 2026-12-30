import Foundation
import XCTest

@testable import BetterFit

final class StreakHydrationTests: XCTestCase {
    @MainActor
    func testDelayedCloudStreakPreservesAcceptedFinishesAfterRelaunch() async throws {
        let stub = SupabaseStub()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let owner = UUID()
        func service() async throws -> SupabasePersistenceService {
            SupabasePersistenceService(supabaseClient: try await stub.client(userID: owner), storageRoot: root)
        }
        func waitForWrites(_ count: Int) async throws {
            for _ in 0..<200 {
                if stub.finishedWrites >= count { return }
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTFail("Recovery save should follow progress writes")
        }
        let date = Date()
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: date))
        let cloud = try await service()
        try await cloud.saveUserProfile(UserProfile(
            username: "Synthetic", currentStreak: 2, longestStreak: 8, totalWorkouts: 40))
        try await cloud.saveStreakData(currentStreak: 2, longestStreak: 8, lastWorkoutDate: yesterday)
        stub.holdNextRead("streak_data")
        defer { stub.resumeHeldRead() }
        let app = BetterFit(persistenceService: cloud)
        let captured = await Task.detached { stub.waitForRead() }.value
        XCTAssertTrue(captured)
        let exercise = Exercise(name: "Synthetic", equipmentRequired: .dumbbell, muscleGroups: [.chest])
        func workout(_ date: Date) -> Workout {
            Workout(name: "Synthetic", exercises: [WorkoutExercise(
                exercise: exercise, sets: [ExerciseSet(reps: 8, weight: 10, isCompleted: true)])],
                date: date, isCompleted: true)
        }
        XCTAssertTrue(app.completeWorkout(workout(date), saveToHealthKit: false))
        stub.resumeHeldRead()
        await app.initialLoad?.value
        try await waitForWrites(1)
        XCTAssertEqual(app.socialManager.getCurrentStreak(), 3, "A stale nonempty streak must not erase today's finish")
        XCTAssertEqual(app.socialManager.getLongestStreak(), 8)
        XCTAssertEqual(
            try XCTUnwrap(app.socialManager.getLastWorkoutDate()).timeIntervalSince1970,
            date.timeIntervalSince1970, accuracy: 0.01)
        XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 41)
        let secondDate = date.addingTimeInterval(1)
        XCTAssertTrue(app.completeWorkout(workout(secondDate), saveToHealthKit: false))
        try await waitForWrites(2)
        let relaunched = BetterFit(persistenceService: try await service())
        await relaunched.initialLoad?.value
        for instance in [app, relaunched] {
            XCTAssertEqual(instance.socialManager.getCurrentStreak(), 3)
            XCTAssertEqual(instance.socialManager.getLongestStreak(), 8)
            XCTAssertEqual(instance.socialManager.getUserProfile().totalWorkouts, 42)
            XCTAssertEqual(
                try XCTUnwrap(instance.socialManager.getLastWorkoutDate()).timeIntervalSince1970,
                secondDate.timeIntervalSince1970, accuracy: 0.01)
            XCTAssertEqual(instance.getWorkoutHistory().count, 2)
        }
    }
}
