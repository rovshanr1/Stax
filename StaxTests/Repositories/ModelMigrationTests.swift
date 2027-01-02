//
//  ModelMigrationTests.swift
//  StaxTests
//

import XCTest
import CoreData
@testable import Stax

/// Opens a store written by an earlier model version the way the app does after an update.
@MainActor
final class ModelMigrationTests: XCTestCase {

    private var folder: URL!

    override func setUp() async throws {
        try await super.setUp()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try FileManager.default.removeItem(at: folder)
        folder = nil
        try await super.tearDown()
    }

    private func open(_ model: NSManagedObjectModel) throws -> NSPersistentContainer {
        let container = NSPersistentContainer(name: "Stax", managedObjectModel: model)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: folder.appendingPathComponent("Stax.sqlite"))]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        return container
    }

    private func close(_ container: NSPersistentContainer) throws {
        for store in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(store)
        }
    }

    private func loadModel(_ version: String) throws -> NSManagedObjectModel {
        let url = try XCTUnwrap(Bundle.main.url(forResource: version, withExtension: "mom", subdirectory: "Stax.momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: url))
        XCTAssertNil(model.entitiesByName["Routine"], "This must be an old model")
        // The generated classes may belong to one model only, or Core Data mixes up their entities
        model.entities.forEach { $0.managedObjectClassName = "NSManagedObject" }
        return model
    }

    /// Writes a store with one workout, and lets the caller add to it
    private func writeOldStore(_ version: String, adding: (NSManagedObjectContext, NSManagedObject) -> Void = { _, _ in }) throws {
        let old = try open(loadModel(version))
        let insert = { NSEntityDescription.insertNewObject(forEntityName: $0, into: old.viewContext) }
        let definition = insert("Exercise"), workout = insert("Workout"), exercise = insert("WorkoutExercise"), set = insert("WorkoutSet")
        definition.setValue("Squat", forKey: "name")
        workout.setValue(UUID(), forKey: "id")
        workout.setValue("Leg Day", forKey: "name")
        exercise.setValue(workout, forKey: "workout")
        exercise.setValue(definition, forKey: "exercise")
        set.setValue(UUID(), forKey: "id")
        set.setValue(120.0, forKey: "weight")
        set.setValue(exercise, forKey: "workoutExercise")
        adding(old.viewContext, definition)
        try old.viewContext.save()
        try close(old)
    }

    private func assertWorkoutSurvived(in context: NSManagedObjectContext) {
        let migrated = DataRepository<Workout>(context: context).fetch().map { $0.toDomain() }
        XCTAssertEqual(migrated.map(\.name), ["Leg Day"])
        XCTAssertEqual(migrated.first?.workoutExercises.first?.exercise?.name, "Squat")
        XCTAssertEqual(migrated.first?.workoutExercises.first?.workoutSets.map(\.weight), [120])
    }

    func test_version1Store_keepsWorkoutsAndAcceptsRoutines() throws {
        try writeOldStore("Stax")

        let new = try open(PersistenceController.sharedModel)
        assertWorkoutSurvived(in: new.viewContext)
        DataRepository<Routine>(context: new.viewContext).create().name = "Legs"
        XCTAssertNoThrow(try new.viewContext.save())
        try close(new)
    }

    /// Version 2 called them templates
    func test_version2Store_keepsTemplatesAsRoutines() throws {
        try writeOldStore("Stax 2") { context, definition in
            let template = NSEntityDescription.insertNewObject(forEntityName: "WorkoutTemplate", into: context)
            template.setValue(UUID(), forKey: "id")
            template.setValue("Legs", forKey: "name")
            let exercise = NSEntityDescription.insertNewObject(forEntityName: "TemplateExercise", into: context)
            exercise.setValue(4, forKey: "setCount")
            exercise.setValue(90.0, forKey: "restTime")
            exercise.setValue(definition, forKey: "exercise")
            exercise.setValue(template, forKey: "template")
        }

        let new = try open(PersistenceController.sharedModel)
        assertWorkoutSurvived(in: new.viewContext)
        let routine = DataRepository<Routine>(context: new.viewContext).fetch().first?.toDomain()
        XCTAssertEqual(routine?.name, "Legs")
        XCTAssertEqual(routine?.exercises.map(\.setCount), [4])
        XCTAssertEqual(routine?.exercises.map(\.restTime), [90])
        XCTAssertEqual(routine?.exercises.first?.exercise?.name, "Squat")
        try close(new)
    }
}
