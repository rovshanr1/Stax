//
//  WorkoutSummaryVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class WorkoutSummaryVMTests: XCTestCase {

    private var repository: MockWorkoutRepository!
    private var session: MockSessionService!
    private var preferences: MockPreferencesService!
    private var health: MockHealthKitService!
    private var syncManager: MockSyncManager!
    private var sut: WorkoutSummaryViewModel!

    private var cancellables = Set<AnyCancellable>()
    private var finishedCount = 0
    private var warnings: [String] = []

    override func setUp() async throws {
        try await super.setUp()
        repository = MockWorkoutRepository()
        session = MockSessionService()
        preferences = MockPreferencesService()
        health = MockHealthKitService()
        syncManager = MockSyncManager()
        finishedCount = 0
        warnings = []
        makeSUT()
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        syncManager = nil
        health = nil
        preferences = nil
        session = nil
        repository = nil
        try await super.tearDown()
    }

    private func makeSUT() {
        cancellables.removeAll()
        sut = WorkoutSummaryViewModel(
            workoutID: "W1",
            workoutRepository: repository,
            sessionService: session,
            syncManager: syncManager,
            stats: WorkoutStats(duration: 3600, volume: 1500, totalSets: 9, caloriesBurned: 360),
            preferancesService: preferences,
            healthKitService: health
        )
        sut.output.finished.sink { [weak self] in self?.finishedCount += 1 }.store(in: &cancellables)
        sut.output.syncWarning.sink { [weak self] in self?.warnings.append($0) }.store(in: &cancellables)
    }

    //MARK: - Initial data
    func test_viewDidLoad_publishesStatsAndDefaultTitle() {
        var presentation: WorkoutSummaryPresentation?
        sut.output.workoutStats.sink { presentation = $0 }.store(in: &cancellables)

        sut.input.viewDidLoad.send()

        XCTAssertEqual(presentation?.duration, "01h 00m 00s")
        XCTAssertEqual(presentation?.volume, "1.5k")
        XCTAssertEqual(presentation?.sets, 9)
        XCTAssertTrue(sut.output.defaultTitle.value.contains("Workout"))
    }

    func test_viewDidLoad_existingWorkout_showsItsName() {
        repository.stubbedWorkoutDetails = Fixture.workout(name: "Leg Day")
        makeSUT()

        sut.input.viewDidLoad.send()

        XCTAssertEqual(sut.output.defaultTitle.value, "Leg Day")
    }

    //MARK: - Save
    func test_save_trimsText_uploadsAndFinishes() async {
        sut.input.updateTitle.send("  Push Day \n")
        sut.input.updateDescription.send(" Good ")

        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 }

        XCTAssertEqual(repository.finalizeCalls.map(\.id), ["W1"])
        XCTAssertEqual(repository.finalizeCalls.first?.title, "Push Day")
        XCTAssertEqual(repository.finalizeCalls.first?.description, "Good")
        await waitUntil { self.syncManager.log.calls == ["uploadPending"] }
        XCTAssertTrue(health.savedDurations.isEmpty, "Apple Health sync is off")
        XCTAssertTrue(warnings.isEmpty)
    }

    func test_save_blankTitle_usesDefaultTitle() async {
        sut.input.viewDidLoad.send()
        sut.input.updateTitle.send("   ")

        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 }

        XCTAssertEqual(repository.finalizeCalls.first?.title, sut.output.defaultTitle.value)
        XCTAssertFalse(sut.output.defaultTitle.value.isEmpty)
    }

    func test_save_localFailure_warnsAndStops() async {
        repository.finalizeError = TestError()
        preferences.isHealthKitSyncEnabled = true

        sut.input.saveWorkout.send()
        await waitUntil { !self.warnings.isEmpty }

        XCTAssertTrue(syncManager.log.calls.isEmpty)
        XCTAssertTrue(syncManager.heldIDs.isEmpty)
        XCTAssertTrue(health.savedDurations.isEmpty)
        XCTAssertEqual(finishedCount, 0)
    }

    func test_save_doesNotWaitForUpload() async {
        syncManager.uploadDelay = 60

        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 && self.syncManager.log.calls == ["uploadPending"] }

        XCTAssertEqual(syncManager.marked, [.workout("W1")])
        XCTAssertEqual(syncManager.heldIDs, [nil], "The saved workout may be uploaded now")
        XCTAssertTrue(warnings.isEmpty)
    }

    /// Health needs the start time, and the ID lets it replace the entry when the workout is edited
    func test_save_health_receivesIDAndStartDate() async {
        let workout = Fixture.workout()
        repository.stubbedWorkoutDetails = workout
        preferences.isHealthKitSyncEnabled = true
        makeSUT()

        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 }

        XCTAssertEqual(health.savedIDs, ["W1"])
        XCTAssertEqual(health.savedStartDates, [workout.date])
    }

    func test_save_healthFailure_warnsButFinishes() async {
        health.saveError = TestError()
        preferences.isHealthKitSyncEnabled = true

        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 }

        XCTAssertEqual(warnings.count, 1)
        XCTAssertEqual(syncManager.marked, [.workout("W1")])
    }

    /// Only the session knows whether to delete a new workout or restore an edited one
    func test_discard_leavesDecisionToSession() {
        sut.input.discardWorkout.send()

        XCTAssertEqual(session.cancelCallCount, 1)
        XCTAssertNil(repository.capturedDeletedWorkoutID)
    }

    //MARK: - Apple Health switch
    func test_healthSwitch_granted_isStored() async {
        sut.input.toggleHealthKitSync.send(true)
        await waitUntil { self.sut.output.isHealthKitSyncEnabled.value }

        XCTAssertTrue(preferences.isHealthKitSyncEnabled)
    }

    func test_healthSwitch_denied_staysOff() async {
        health.authorizationGranted = false
        var published: [Bool] = []
        sut.output.isHealthKitSyncEnabled.dropFirst().sink { published.append($0) }.store(in: &cancellables)

        sut.input.toggleHealthKitSync.send(true)
        await waitUntil { !published.isEmpty }

        XCTAssertEqual(published, [false])
        XCTAssertFalse(preferences.isHealthKitSyncEnabled)
    }

    func test_healthSwitch_off_needsNoAuthorization() {
        preferences.isHealthKitSyncEnabled = true

        sut.input.toggleHealthKitSync.send(false)

        XCTAssertFalse(preferences.isHealthKitSyncEnabled)
        XCTAssertEqual(health.authorizationRequestCount, 0)
    }

    //MARK: - Editing an existing workout
    func test_save_existingWorkout_keepsUntouchedDescription() async {
        repository.stubbedWorkoutDetails = Fixture.workout(name: "Leg Day", description: "Felt strong")
        makeSUT()
        XCTAssertEqual(sut.output.defaultDescription.value, "Felt strong")

        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 }

        XCTAssertEqual(repository.finalizeCalls.first?.title, "Leg Day")
        XCTAssertEqual(repository.finalizeCalls.first?.description, "Felt strong")
    }

    func test_save_existingWorkout_canClearDescription() async {
        repository.stubbedWorkoutDetails = Fixture.workout(description: "Felt strong")
        makeSUT()

        sut.input.updateDescription.send("")
        sut.input.saveWorkout.send()
        await waitUntil { self.finishedCount == 1 }

        XCTAssertEqual(repository.finalizeCalls.first?.description, "")
    }
}
