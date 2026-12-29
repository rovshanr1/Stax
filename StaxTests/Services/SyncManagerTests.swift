//
//  SyncManagerTests.swift
//  StaxTests
//

import XCTest
import CoreData
@testable import Stax

@MainActor
final class SyncManagerTests: XCTestCase {

    private var context: NSManagedObjectContext!
    private var workoutRepo: DataRepository<Workout>!
    private var exerciseRepo: DataRepository<WorkoutExercise>!
    private var setRepo: DataRepository<WorkoutSet>!
    private var definitionRepo: DataRepository<Exercise>!
    private var sut: SyncManager!

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        workoutRepo = DataRepository(context: context)
        exerciseRepo = DataRepository(context: context)
        setRepo = DataRepository(context: context)
        definitionRepo = DataRepository(context: context)
        sut = SyncManager(workoutRepo: workoutRepo, exerciseRepo: exerciseRepo,
                          setRepo: setRepo, exercise: definitionRepo)
    }

    override func tearDown() async throws {
        sut = nil
        definitionRepo = nil
        setRepo = nil
        exerciseRepo = nil
        workoutRepo = nil
        context = nil
        try await super.tearDown()
    }

    private func makeDefinition(name: String = "Bench Press") throws -> String {
        let definition = definitionRepo.create()
        let id = UUID()
        definition.id = id
        definition.name = name
        try context.save()
        return id.uuidString
    }

    func test_restore_savesWorkoutWithExercisesAndSets() throws {
        let definitionID = try makeDefinition()
        let cloud = Fixture.workout(name: "Push", duration: 900, volume: 640, description: "Note", exercises: [
            Fixture.exercise(definition: Fixture.definition(id: definitionID), notes: "Heavy",
                             sets: [Fixture.set(weight: 80, reps: 8, done: true, order: 0),
                                    Fixture.set(weight: 85, reps: 6, order: 1)])
        ])

        let result = try sut.restoreWorkouts([cloud])

        XCTAssertEqual(result.restoredWorkouts, 1)
        XCTAssertEqual(result.skippedWorkouts, 0)
        XCTAssertEqual(result.missingExerciseDefinitions, 0)
        XCTAssertFalse(context.hasChanges, "Restore must be saved")

        let local = workoutRepo.fetch(by: cloud.id)?.toDomain()
        XCTAssertEqual(local?.name, "Push")
        XCTAssertEqual(local?.duration, 900)
        XCTAssertEqual(local?.workoutDescription, "Note")
        XCTAssertEqual(local?.workoutExercises.first?.notes, "Heavy")
        XCTAssertEqual(local?.workoutExercises.first?.exercise?.name, "Bench Press")
        XCTAssertEqual(local?.workoutExercises.first?.workoutSets.map(\.weight), [80, 85])
        XCTAssertEqual(local?.workoutExercises.first?.workoutSets.map(\.isCompleted), [true, false])
    }

    func test_restore_twice_replacesInsteadOfDuplicating() throws {
        let id = UUID().uuidString
        let exercise = { Fixture.exercise(sets: [Fixture.set()]) }
        _ = try sut.restoreWorkouts([Fixture.workout(id: id, name: "Old", exercises: [exercise(), exercise()])])

        _ = try sut.restoreWorkouts([Fixture.workout(id: id, name: "New", exercises: [exercise()])])

        XCTAssertEqual(workoutRepo.fetch().map(\.name), ["New"])
        XCTAssertEqual(exerciseRepo.fetch().count, 1)
        XCTAssertEqual(setRepo.fetch().count, 1)
    }

    func test_restore_invalidIDs_skipsOnlyThoseWorkouts() throws {
        let valid = Fixture.workout(name: "Valid")
        let badWorkout = Fixture.workout(id: "not-a-uuid")
        let badExercise = Fixture.workout(exercises: [Fixture.exercise(id: "bad")])
        let badSet = Fixture.workout(exercises: [Fixture.exercise(sets: [Fixture.set(id: "bad")])])

        let result = try sut.restoreWorkouts([badWorkout, badExercise, valid, badSet])

        XCTAssertEqual(result.restoredWorkouts, 1)
        XCTAssertEqual(result.skippedWorkouts, 3)
        XCTAssertEqual(workoutRepo.fetch().map(\.name), ["Valid"])
    }

    func test_restore_missingDefinition_isCountedAndWorkoutKept() throws {
        let cloud = Fixture.workout(exercises: [Fixture.exercise(definition: Fixture.definition())])

        let result = try sut.restoreWorkouts([cloud])

        XCTAssertEqual(result.restoredWorkouts, 1)
        XCTAssertEqual(result.missingExerciseDefinitions, 1)
        XCTAssertEqual(exerciseRepo.fetch().count, 1)
        XCTAssertNil(exerciseRepo.fetch().first?.exercise)
    }

    func test_restore_saveFailure_throwsAndRollsBack() {
        // An exercise without its required workout makes the save fail validation
        _ = exerciseRepo.create()

        XCTAssertThrowsError(try sut.restoreWorkouts([Fixture.workout()]))

        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(workoutRepo.fetch().isEmpty)
    }
}
