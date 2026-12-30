//
//  DomainFixtures.swift
//  StaxTests
//

import Foundation
@testable import Stax

/// Builds domain models with sensible defaults, so a test states only what it cares about.
@MainActor
enum Fixture {
    static func set(id: String = UUID().uuidString,
                    weight: Double = 0,
                    reps: Int16 = 0,
                    done: Bool = false,
                    order: Int16 = 0,
                    rest: Double = 0,
                    previousWeight: Double? = nil,
                    previousReps: Int16? = nil) -> WorkoutSetDomainModel {
        WorkoutSetDomainModel(id: id, isCompleted: done, orderIndex: order, previous: "-",
                              reps: reps, restTime: rest, weight: weight,
                              previousWeight: previousWeight, previousReps: previousReps)
    }

    static func definition(id: String = UUID().uuidString,
                           name: String = "Bench Press",
                           muscle: MuscleGroup? = .chest,
                           type: ExerciseType = .weighted) -> ExerciseDomainModel {
        ExerciseDomainModel(id: id, name: name, targetMuscleGroups: muscle,
                            videoURL: nil, exerciseImage: nil, type: type)
    }

    static func exercise(id: String = UUID().uuidString,
                         definition: ExerciseDomainModel? = nil,
                         notes: String? = nil,
                         order: Int16 = 0,
                         sets: [WorkoutSetDomainModel] = []) -> WorkoutExerciseDomainModel {
        WorkoutExerciseDomainModel(id: id, notes: notes, orderIndex: order,
                                   exercise: definition, workoutSets: sets)
    }

    static func workout(id: String = UUID().uuidString,
                        name: String? = "Push Day",
                        duration: Double = 600,
                        volume: Double = 0,
                        description: String? = nil,
                        date: Date = Date(),
                        sets: Int16 = 0,
                        exercises: [WorkoutExerciseDomainModel] = []) -> WorkoutDomainModel {
        WorkoutDomainModel(id: id, name: name, duration: duration, volume: volume,
                           workoutDescription: description, date: date, caloriesBurned: 0,
                           sets: sets, workoutExercises: exercises)
    }

    static func templateExercise(id: String = UUID().uuidString,
                                 definition: ExerciseDomainModel? = nil,
                                 order: Int16 = 0,
                                 sets: Int16 = 3,
                                 rest: Double = 0) -> TemplateExerciseDomainModel {
        TemplateExerciseDomainModel(id: id, orderIndex: order, setCount: sets, restTime: rest, exercise: definition)
    }

    static func template(id: String = UUID().uuidString,
                         name: String = "Push Day",
                         createdAt: Date = Date(),
                         exercises: [TemplateExerciseDomainModel] = []) -> WorkoutTemplateDomainModel {
        WorkoutTemplateDomainModel(id: id, name: name, createdAt: createdAt, exercises: exercises)
    }
}

struct TestError: LocalizedError {
    var errorDescription: String? { "Test error" }
}
