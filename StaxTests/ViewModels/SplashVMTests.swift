//
//  SplashVMTests.swift
//  StaxTests
//

import XCTest
import CoreData
import Combine
@testable import Stax

@MainActor
final class SplashVMTests: XCTestCase {

    private final class SpySeeder: DataSeederProtocol {
        var onSeed: (() -> Void)?
        func seedExercise() async { onSeed?() }
    }

    private final class SpySyncManager: SyncManagerInterface {
        var result = SyncRestoreResult(restoredWorkouts: 0, skippedWorkouts: 0, missingExerciseDefinitions: 0)
        var error: Error?
        var restored: [[WorkoutDomainModel]] = []

        func restoreWorkouts(_ cloudWorkouts: [WorkoutDomainModel]) throws -> SyncRestoreResult {
            restored.append(cloudWorkouts)
            if let error { throw error }
            return result
        }
    }

    private var context: NSManagedObjectContext!
    private var workoutRepo: DataRepository<Workout>!
    private var cloud: MockFirebaseSyncService!
    private var syncManager: SpySyncManager!
    private var seeder: SpySeeder!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        workoutRepo = DataRepository(context: context)
        cloud = MockFirebaseSyncService()
        syncManager = SpySyncManager()
        seeder = SpySeeder()
        suiteName = "SplashVMTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        seeder = nil
        syncManager = nil
        cloud = nil
        workoutRepo = nil
        context = nil
        try await super.tearDown()
    }

    private var isSeeded: Bool { defaults.bool(forKey: UserDefaultsKeys.isSeededFromFirebase) }

    private func runToCompletion(timeout: TimeInterval = 5,
                                 file: StaticString = #filePath, line: UInt = #line) async {
        let sut = SplashVM(firebaseSyncService: cloud, syncManager: syncManager, workoutRepo: workoutRepo,
                           dataSeeder: seeder, userDefaults: defaults, cloudFetchTimeout: timeout)
        XCTAssertFalse(sut.output.syncCompleted.value, file: file, line: line)
        sut.start()
        await waitUntil(file: file, line: line) { sut.output.syncCompleted.value }
    }

    func test_start_seedsBeforeFetching_andMarksRestoreDone() async {
        var order: [String] = []
        seeder.onSeed = { order.append("seed") }
        cloud.onFetch = { order.append("fetch") }
        let workout = Fixture.workout()
        cloud.fetchResult = .success(CloudFetchResult(workouts: [workout], undecodableCount: 0))

        await runToCompletion()

        XCTAssertEqual(order, ["seed", "fetch"])
        XCTAssertEqual(syncManager.restored, [[workout]])
        XCTAssertTrue(isSeeded)
    }

    func test_start_alreadyRestored_skipsCloud() async {
        defaults.set(true, forKey: UserDefaultsKeys.isSeededFromFirebase)

        await runToCompletion()

        XCTAssertEqual(cloud.fetchCallCount, 0)
        XCTAssertTrue(syncManager.restored.isEmpty)
    }

    func test_start_fetchFailure_completesAndRetriesNextTime() async {
        cloud.fetchResult = .failure(TestError())

        await runToCompletion()

        XCTAssertTrue(syncManager.restored.isEmpty)
        XCTAssertFalse(isSeeded)
    }

    func test_start_slowFetch_timesOut() async {
        cloud.fetchDelay = 30

        await runToCompletion(timeout: 0.05)

        XCTAssertEqual(cloud.fetchCallCount, 1)
        XCTAssertTrue(syncManager.restored.isEmpty)
        XCTAssertFalse(isSeeded)
    }

    func test_start_incompleteRestore_isNotMarkedDone() async {
        cloud.fetchResult = .success(CloudFetchResult(workouts: [], undecodableCount: 1))
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Undecodable documents")

        cloud.fetchResult = .success(CloudFetchResult(workouts: [], undecodableCount: 0))
        syncManager.result = SyncRestoreResult(restoredWorkouts: 1, skippedWorkouts: 0, missingExerciseDefinitions: 1)
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Missing exercise definitions")

        syncManager.error = TestError()
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Restore failed")
        XCTAssertEqual(syncManager.restored.count, 3)
    }

    func test_start_deletesOnlyAbandonedWorkouts() async throws {
        for (name, duration) in [(nil, 0), ("", 0), ("Named", 0), (nil, 600)] as [(String?, Double)] {
            let workout = workoutRepo.create()
            workout.name = name
            workout.duration = duration
        }
        try context.save()

        await runToCompletion()

        let remaining = workoutRepo.fetch()
        XCTAssertEqual(remaining.count, 2)
        XCTAssertTrue(remaining.contains { $0.name == "Named" })
        XCTAssertTrue(remaining.contains { $0.duration == 600 })
        XCTAssertFalse(context.hasChanges)
    }
}
