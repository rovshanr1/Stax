//
//  RoutineRepositoryTests.swift
//  StaxTests
//

import XCTest
import CoreData
import Combine
@testable import Stax

@MainActor
final class RoutineRepositoryTests: XCTestCase {

    private var context: NSManagedObjectContext!
    private var definitionRepo: DataRepository<Exercise>!
    private var routineExerciseRepo: DataRepository<RoutineExercise>!
    private var sut: RoutineRepository!

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        definitionRepo = DataRepository(context: context)
        routineExerciseRepo = DataRepository(context: context)
        sut = RoutineRepository(routineRepo: DataRepository(context: context),
                                        routineExerciseRepo: routineExerciseRepo,
                                        exerciseDefRepo: definitionRepo)
        sut.fetchRoutines()
    }

    override func tearDown() async throws {
        sut = nil
        routineExerciseRepo = nil
        definitionRepo = nil
        context = nil
        try await super.tearDown()
    }

    private var published: [RoutineDomainModel] { sut.routinePublisher.value ?? [] }

    private func makeDefinition(_ name: String) throws -> ExerciseDomainModel {
        let definition = definitionRepo.create()
        definition.id = UUID()
        definition.name = name
        try context.save()
        return definition.toDomain()
    }

    func test_save_storesAndPublishesTheWholeRoutine() throws {
        let routine = Fixture.routine(exercises: [
            Fixture.routineExercise(definition: try makeDefinition("Bench Press"), order: 0, sets: 4, rest: 90),
            Fixture.routineExercise(definition: try makeDefinition("Squat"), order: 1, sets: 3)
        ])

        try sut.saveRoutine(routine)

        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(sut.getRoutine(by: routine.id), routine)
        XCTAssertEqual(published, [routine])
    }

    func test_save_sameID_replacesInsteadOfDuplicating() throws {
        let bench = try makeDefinition("Bench Press"), squat = try makeDefinition("Squat")
        let id = UUID().uuidString
        let old = Fixture.routine(id: id, name: "Old", exercises: [Fixture.routineExercise(definition: bench),
                                                                   Fixture.routineExercise(definition: squat, order: 1)])
        let new = Fixture.routine(id: id, name: "New", exercises: [Fixture.routineExercise(definition: squat, sets: 5)])
        try sut.saveRoutine(old)

        try sut.saveRoutine(new)

        XCTAssertEqual(published, [new])
        XCTAssertEqual(routineExerciseRepo.fetch().count, 1, "No orphaned exercises")
    }

    func test_publisher_sortsNewestFirst() throws {
        try sut.saveRoutine(Fixture.routine(name: "Old", createdAt: Date().addingTimeInterval(-60)))
        try sut.saveRoutine(Fixture.routine(name: "New"))

        XCTAssertEqual(published.map(\.name), ["New", "Old"])
    }

    func test_delete_removesRoutineButKeepsTheCatalogue() throws {
        let routine = Fixture.routine(exercises: [Fixture.routineExercise(definition: try makeDefinition("Squat"))])
        try sut.saveRoutine(routine)

        try sut.deleteRoutine(by: routine.id)

        XCTAssertTrue(published.isEmpty)
        XCTAssertTrue(routineExerciseRepo.fetch().isEmpty)
        XCTAssertEqual(definitionRepo.fetch().count, 1)
    }

    func test_save_invalidID_throwsAndStoresNothing() {
        XCTAssertThrowsError(try sut.saveRoutine(Fixture.routine(id: "bad")))
        XCTAssertThrowsError(try sut.saveRoutine(Fixture.routine(exercises: [Fixture.routineExercise(id: "bad")])))

        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(published.isEmpty)
    }
}
