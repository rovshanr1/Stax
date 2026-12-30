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

    func test_version1Store_keepsWorkoutsAndAcceptsTemplates() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Stax", withExtension: "mom", subdirectory: "Stax.momd"))
        let version1 = try XCTUnwrap(NSManagedObjectModel(contentsOf: url))
        XCTAssertNil(version1.entitiesByName["WorkoutTemplate"], "This must be the old model")
        // The generated classes may belong to one model only, or Core Data mixes up their entities
        version1.entities.forEach { $0.managedObjectClassName = "NSManagedObject" }

        let old = try open(version1)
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
        try old.viewContext.save()
        try close(old)

        let new = try open(PersistenceController.sharedModel)
        let migrated = DataRepository<Workout>(context: new.viewContext).fetch().map { $0.toDomain() }
        XCTAssertEqual(migrated.map(\.name), ["Leg Day"])
        XCTAssertEqual(migrated.first?.workoutExercises.first?.exercise?.name, "Squat")
        XCTAssertEqual(migrated.first?.workoutExercises.first?.workoutSets.map(\.weight), [120])

        let template = DataRepository<WorkoutTemplate>(context: new.viewContext).create()
        template.name = "Legs"
        XCTAssertNoThrow(try new.viewContext.save())
        try close(new)
    }
}
