//
//  WorkoutRepositoryTests.swift
//  StaxTests
//

import XCTest
import CoreData
import Combine
@testable import Stax

@MainActor
final class WorkoutRepositoryTests: XCTestCase {

    private var context: NSManagedObjectContext!
    private var genericRepo: DataRepository<Workout>!
    private var sut: WorkoutRepository!

    private let stats = WorkoutStats(duration: 1800, volume: 640, totalSets: 4, caloriesBurned: 180.7)

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        genericRepo = DataRepository(context: context)
        sut = WorkoutRepository(genericRepository: genericRepo)
    }

    override func tearDown() async throws {
        sut = nil
        genericRepo = nil
        context = nil
        try await super.tearDown()
    }

    @discardableResult
    private func seed(name: String?, duration: Double = 600, daysAgo: Double = 0) throws -> String {
        let workout = genericRepo.create()
        let id = UUID()
        workout.id = id
        workout.name = name
        workout.duration = duration
        workout.date = Date().addingTimeInterval(-daysAgo * 86_400)
        try context.save()
        return id.uuidString
    }

    //MARK: - Finalize
    func test_finalize_savesAllFields() async throws {
        let id = try seed(name: nil, duration: 0)

        let result = try await sut.finalizeWorkout(id: id, title: "Push", description: "Note", stats: stats)

        XCTAssertFalse(context.hasChanges)
        let stored = genericRepo.fetch(by: id)?.toDomain()
        XCTAssertEqual(stored, result)
        XCTAssertEqual(stored?.name, "Push")
        XCTAssertEqual(stored?.workoutDescription, "Note")
        XCTAssertEqual(stored?.duration, 1800)
        XCTAssertEqual(stored?.volume, 640)
        XCTAssertEqual(stored?.sets, 4)
        XCTAssertEqual(stored?.caloriesBurned, 180)
    }

    func test_finalize_emptyTitle_keepsName() async throws {
        let id = try seed(name: "Leg Day")

        let result = try await sut.finalizeWorkout(id: id, title: "", description: "", stats: stats)

        XCTAssertEqual(result.name, "Leg Day")
    }

    func test_finalize_unknownID_throws() async {
        do {
            _ = try await sut.finalizeWorkout(id: UUID().uuidString, title: "X", description: "", stats: stats)
            XCTFail("Expected an error")
        } catch {
            guard case WorkoutFinalizationError.workoutNotFound = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    //MARK: - History
    func test_fetchWorkouts_publishesFinishedWorkoutsNewestFirst() throws {
        try seed(name: "Old", daysAgo: 5)
        try seed(name: "New", daysAgo: 1)
        try seed(name: "Unfinished", duration: 0)

        sut.fetchWorkouts()

        XCTAssertEqual(sut.workoutPublisher.value?.map(\.name), ["New", "Old"])
    }

    func test_deleteWorkout_removesItAndUpdatesHistory() async throws {
        let id = try seed(name: "Delete me")
        try seed(name: "Keep")
        sut.fetchWorkouts()
        XCTAssertNotNil(sut.getWorkout(by: id))

        sut.deleteWorkout(by: id)
        await waitUntil { self.sut.workoutPublisher.value?.count == 1 }

        XCTAssertEqual(sut.workoutPublisher.value?.map(\.name), ["Keep"])
        XCTAssertNil(genericRepo.fetch(by: id))
    }
}
