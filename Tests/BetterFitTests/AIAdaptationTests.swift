import XCTest
@testable import BetterFit

final class AIAdaptationTests: XCTestCase {
    
    func testAnalyzePerformanceLowCompletion() {
        let service = AIAdaptationService()
        
        let exercise = Exercise(
            name: "Test",
            equipmentRequired: .barbell,
            muscleGroups: [.chest]
        )
        
        let incompleteWorkouts = [
            Workout(
                name: "W1",
                exercises: [
                    WorkoutExercise(
                        exercise: exercise,
                        sets: [
                            ExerciseSet(reps: 10, isCompleted: false),
                            ExerciseSet(reps: 10, isCompleted: false)
                        ]
                    )
                ]
            )
        ]
        
        let plan = TrainingPlan(name: "Test", goal: .strength)
        let adaptations = service.analyzePerformance(
            workouts: incompleteWorkouts,
            currentPlan: plan
        )
        
        XCTAssertTrue(adaptations.contains { 
            if case .reduceVolume = $0 { return true }
            return false
        })
    }
    
    func testAnalyzePerformanceHighCompletion() {
        let service = AIAdaptationService()
        
        let exercise = Exercise(
            name: "Test",
            equipmentRequired: .barbell,
            muscleGroups: [.chest]
        )
        
        let completeWorkouts = [
            Workout(
                name: "W1",
                exercises: [
                    WorkoutExercise(
                        exercise: exercise,
                        sets: [
                            ExerciseSet(reps: 10, isCompleted: true),
                            ExerciseSet(reps: 10, isCompleted: true)
                        ]
                    )
                ]
            )
        ]
        
        let plan = TrainingPlan(name: "Test", goal: .strength)
        let adaptations = service.analyzePerformance(
            workouts: completeWorkouts,
            currentPlan: plan
        )
        
        XCTAssertTrue(adaptations.contains { 
            if case .increaseVolume = $0 { return true }
            return false
        })
    }
    
    func testAdaptationDescriptions() {
        let reduceAdaptation = Adaptation.reduceVolume(percentage: 15)
        XCTAssertEqual(reduceAdaptation.description, "Reduce training volume by 15%")
        
        let increaseAdaptation = Adaptation.increaseVolume(percentage: 10)
        XCTAssertEqual(increaseAdaptation.description, "Increase training volume by 10%")
    }

    func testProgressiveOverloadIncreasesWeightAtTopOfRepRange() {
        let service = AIAdaptationService()
        let bench = Exercise(name: "Bench Press", equipmentRequired: .barbell, muscleGroups: [.chest])
        let workout = Workout(
            name: "Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [
                        ExerciseSet(reps: 12, weight: 80, isCompleted: true),
                        ExerciseSet(reps: 12, weight: 80, isCompleted: true),
                        ExerciseSet(reps: 12, weight: 80, isCompleted: true)
                    ]
                )
            ]
        )

        let recommendation = service.recommendNextTarget(
            for: "bench press",
            in: [workout],
            goal: .hypertrophy,
            weightIncrementKg: 2.5
        )
        XCTAssertEqual(recommendation?.recommendedWeightKg, 82.5)
        XCTAssertEqual(recommendation?.recommendedReps, 6)
        XCTAssertEqual(recommendation?.recommendedSets, 3)
    }

    func testProgressiveOverloadAddsRepMidRange() {
        let service = AIAdaptationService()
        let squat = Exercise(name: "Back Squat", equipmentRequired: .barbell, muscleGroups: [.quads])
        let workout = Workout(
            name: "Legs",
            exercises: [
                WorkoutExercise(
                    exercise: squat,
                    sets: [
                        ExerciseSet(reps: 8, weight: 100, isCompleted: true),
                        ExerciseSet(reps: 8, weight: 100, isCompleted: true)
                    ]
                )
            ]
        )

        let recommendation = service.recommendNextTarget(
            for: "Back Squat",
            in: [workout],
            goal: .hypertrophy,
            weightIncrementKg: 2.5
        )
        XCTAssertEqual(recommendation?.recommendedWeightKg, 100)
        XCTAssertEqual(recommendation?.recommendedReps, 9)
    }

    func testProgressiveOverloadDeloadsAfterStall() {
        let service = AIAdaptationService()
        let press = Exercise(name: "Overhead Press", equipmentRequired: .barbell, muscleGroups: [.shoulders])
        let now = Date()
        let stalledWorkouts = (0..<3).map { offset in
            Workout(
                name: "Push \(offset)",
                exercises: [
                    WorkoutExercise(
                        exercise: press,
                        sets: [
                            ExerciseSet(reps: 5, weight: 50, isCompleted: true),
                            ExerciseSet(reps: 5, weight: 50, isCompleted: false)
                        ]
                    )
                ],
                date: now.addingTimeInterval(TimeInterval(offset * 86_400))
            )
        }

        let recommendation = service.recommendNextTarget(
            for: "Overhead Press",
            in: stalledWorkouts,
            goal: .strength,
            weightIncrementKg: 2.5
        )
        XCTAssertEqual(recommendation?.recommendedWeightKg, 45.0)
        XCTAssertEqual(recommendation?.recommendedReps, 1)
    }

    func testProgressiveOverloadSupportsBodyweightExercises() {
        let service = AIAdaptationService()
        let pushup = Exercise(name: "Push-up", equipmentRequired: .bodyweight, muscleGroups: [.chest])
        let workout = Workout(
            name: "Home",
            exercises: [
                WorkoutExercise(
                    exercise: pushup,
                    sets: [
                        ExerciseSet(reps: 15, weight: nil, isCompleted: true),
                        ExerciseSet(reps: 15, weight: nil, isCompleted: true)
                    ]
                )
            ]
        )

        let recommendation = service.recommendNextTarget(for: "Push-up", in: [workout])
        XCTAssertNil(recommendation?.recommendedWeightKg)
        XCTAssertEqual(recommendation?.recommendedReps, 16)
    }
}
