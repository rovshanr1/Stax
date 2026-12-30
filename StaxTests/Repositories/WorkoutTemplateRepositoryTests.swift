//
//  WorkoutTemplateRepositoryTests.swift
//  StaxTests
//

import XCTest
import CoreData
import Combine
@testable import Stax

@MainActor
final class WorkoutTemplateRepositoryTests: XCTestCase {

    private var context: NSManagedObjectContext!
    private var definitionRepo: DataRepository<Exercise>!
    private var templateExerciseRepo: DataRepository<TemplateExercise>!
    private var sut: WorkoutTemplateRepository!

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        definitionRepo = DataRepository(context: context)
        templateExerciseRepo = DataRepository(context: context)
        sut = WorkoutTemplateRepository(templateRepo: DataRepository(context: context),
                                        templateExerciseRepo: templateExerciseRepo,
                                        exerciseDefRepo: definitionRepo)
        sut.fetchTemplates()
    }

    override func tearDown() async throws {
        sut = nil
        templateExerciseRepo = nil
        definitionRepo = nil
        context = nil
        try await super.tearDown()
    }

    private var published: [WorkoutTemplateDomainModel] { sut.templatePublisher.value ?? [] }

    private func makeDefinition(_ name: String) throws -> ExerciseDomainModel {
        let definition = definitionRepo.create()
        definition.id = UUID()
        definition.name = name
        try context.save()
        return definition.toDomain()
    }

    func test_save_storesAndPublishesTheWholeTemplate() throws {
        let template = Fixture.template(exercises: [
            Fixture.templateExercise(definition: try makeDefinition("Bench Press"), order: 0, sets: 4, rest: 90),
            Fixture.templateExercise(definition: try makeDefinition("Squat"), order: 1, sets: 3)
        ])

        try sut.saveTemplate(template)

        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(sut.getTemplate(by: template.id), template)
        XCTAssertEqual(published, [template])
    }

    func test_save_sameID_replacesInsteadOfDuplicating() throws {
        let bench = try makeDefinition("Bench Press"), squat = try makeDefinition("Squat")
        let id = UUID().uuidString
        let old = Fixture.template(id: id, name: "Old", exercises: [Fixture.templateExercise(definition: bench),
                                                                   Fixture.templateExercise(definition: squat, order: 1)])
        let new = Fixture.template(id: id, name: "New", exercises: [Fixture.templateExercise(definition: squat, sets: 5)])
        try sut.saveTemplate(old)

        try sut.saveTemplate(new)

        XCTAssertEqual(published, [new])
        XCTAssertEqual(templateExerciseRepo.fetch().count, 1, "No orphaned exercises")
    }

    func test_publisher_sortsNewestFirst() throws {
        try sut.saveTemplate(Fixture.template(name: "Old", createdAt: Date().addingTimeInterval(-60)))
        try sut.saveTemplate(Fixture.template(name: "New"))

        XCTAssertEqual(published.map(\.name), ["New", "Old"])
    }

    func test_delete_removesTemplateButKeepsTheCatalogue() throws {
        let template = Fixture.template(exercises: [Fixture.templateExercise(definition: try makeDefinition("Squat"))])
        try sut.saveTemplate(template)

        try sut.deleteTemplate(by: template.id)

        XCTAssertTrue(published.isEmpty)
        XCTAssertTrue(templateExerciseRepo.fetch().isEmpty)
        XCTAssertEqual(definitionRepo.fetch().count, 1)
    }

    func test_save_invalidID_throwsAndStoresNothing() {
        XCTAssertThrowsError(try sut.saveTemplate(Fixture.template(id: "bad")))
        XCTAssertThrowsError(try sut.saveTemplate(Fixture.template(exercises: [Fixture.templateExercise(id: "bad")])))

        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(published.isEmpty)
    }
}
