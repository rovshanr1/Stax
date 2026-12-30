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

    private var context: NSManagedObjectContext!
    private var workoutRepo: DataRepository<Workout>!
    private var cloud: MockFirebaseSyncService!
    private var syncManager: MockSyncManager!
    private var seeder: SpySeeder!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        workoutRepo = DataRepository(context: context)
        cloud = MockFirebaseSyncService()
        syncManager = MockSyncManager()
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
        cloud.fetchResult = .success(CloudFetchResult(workouts: [workout], templates: [], undecodableCount: 0))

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
        cloud.fetchResult = .success(CloudFetchResult(workouts: [], templates: [], undecodableCount: 1))
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Undecodable documents")

        cloud.fetchResult = .success(CloudFetchResult(workouts: [], templates: [], undecodableCount: 0))
        syncManager.restoreResult = SyncRestoreResult(restoredWorkouts: 1, skippedWorkouts: 0, missingExerciseDefinitions: 1)
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Missing exercise definitions")

        syncManager.restoreError = TestError()
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Restore failed")
        XCTAssertEqual(syncManager.restored.count, 3)
    }

    func test_start_restoresTemplates() async {
        let template = Fixture.template()
        cloud.fetchResult = .success(CloudFetchResult(workouts: [], templates: [template], undecodableCount: 0))

        syncManager.missingTemplateDefinitions = 1
        await runToCompletion()
        XCTAssertFalse(isSeeded, "Missing exercise definitions")

        syncManager.missingTemplateDefinitions = 0
        await runToCompletion()
        XCTAssertTrue(isSeeded)
        XCTAssertEqual(syncManager.restoredTemplates, [template, template])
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

    //MARK: - Waiting uploads
    /// Restoring first would overwrite local changes with the older cloud version
    func test_start_uploadsWaitingWorkoutsBeforeRestoring() async {
        var order: [String] = []
        syncManager.onUploadPending = { order.append("upload") }
        cloud.onFetch = { order.append("fetch") }

        await runToCompletion()

        XCTAssertEqual(order, ["upload", "fetch"])
        XCTAssertTrue(isSeeded)
    }

    func test_start_uploadStillWaiting_doesNotRestoreOverLocalChanges() async {
        syncManager.pendingCount = 1

        await runToCompletion()

        XCTAssertEqual(syncManager.log.calls, ["uploadPending"])
        XCTAssertTrue(syncManager.restored.isEmpty)
        XCTAssertFalse(isSeeded)
    }

    func test_start_alreadyRestored_stillRetriesUploads() async {
        defaults.set(true, forKey: UserDefaultsKeys.isSeededFromFirebase)

        await runToCompletion()
        await waitUntil { self.syncManager.log.calls == ["uploadPending"] }
    }

    //MARK: - Interrupted edit
    private func storeInterruptedEdit() throws -> WorkoutDomainModel {
        let original = Fixture.workout(name: "Before")
        defaults.set(try JSONEncoder().encode(original), forKey: UserDefaultsKeys.workoutBeforeEditing)
        defaults.set(true, forKey: UserDefaultsKeys.isSeededFromFirebase)
        return original
    }

    func test_start_interruptedEdit_isRolledBackAfterSeeding() async throws {
        let original = try storeInterruptedEdit()
        var restoredAtSeeding: Int?
        seeder.onSeed = { restoredAtSeeding = self.syncManager.restored.count }

        await runToCompletion()

        XCTAssertEqual(restoredAtSeeding, 0, "Restored sets link to the seeded catalogue")
        XCTAssertEqual(syncManager.restored, [[original]])
        XCTAssertNil(defaults.data(forKey: UserDefaultsKeys.workoutBeforeEditing))
    }

    func test_start_interruptedEdit_restoreFailure_isRetriedNextLaunch() async throws {
        _ = try storeInterruptedEdit()
        syncManager.restoreError = TestError()

        await runToCompletion()

        XCTAssertEqual(syncManager.restored.count, 1)
        XCTAssertNotNil(defaults.data(forKey: UserDefaultsKeys.workoutBeforeEditing))
    }
}
