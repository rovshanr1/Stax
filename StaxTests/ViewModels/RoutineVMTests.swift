//
//  RoutineVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

/// The routine list on the Workout tab and the routine preview.
@MainActor
final class RoutineVMTests: XCTestCase {

    private var repo: MockRoutineRepository!
    private var syncManager: MockSyncManager!
    private var cloud: MockFirebaseSyncService!
    private var cancellables = Set<AnyCancellable>()

    private let push = Fixture.routine(id: "PUSH", name: "Push Day", exercises: [
        Fixture.routineExercise(id: "A", definition: Fixture.definition(name: "Bench Press"), sets: 4, rest: 90),
        Fixture.routineExercise(id: "B", definition: nil, order: 1, sets: 1)
    ])

    override func setUp() async throws {
        try await super.setUp()
        repo = MockRoutineRepository()
        repo.stored = [push, Fixture.routine(id: "LEGS", name: "Leg Day")]
        syncManager = MockSyncManager()
        cloud = MockFirebaseSyncService()
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        cloud = nil
        syncManager = nil
        repo = nil
        try await super.tearDown()
    }

    private func makeDetail() -> RoutineDetailVM {
        repo.fetchRoutines()
        return RoutineDetailVM(routineID: "PUSH", routineRepo: repo, syncManager: syncManager, syncService: cloud)
    }

    //MARK: - List
    func test_list_showsRoutinesAfterLoading() {
        let sut = WorkoutViewModel(routineRepo: repo)
        XCTAssertNil(sut.output.routines.value, "Unknown is not the same as empty")

        sut.input.viewDidLoad.send()

        XCTAssertEqual(sut.output.routines.value, [
            RoutinePresentationItem(id: "PUSH", name: "Push Day", exerciseNames: "Bench Press, Unknown Exercise",
                                     countsText: "2 exercises · 5 sets"),
            RoutinePresentationItem(id: "LEGS", name: "Leg Day", exerciseNames: "", countsText: "0 exercises · 0 sets")
        ])
    }

    //MARK: - Preview
    func test_detail_showsTheRoutineAndItsLaterChanges() throws {
        let sut = makeDetail()
        XCTAssertEqual(sut.output.title.value, "Push Day")
        XCTAssertEqual(sut.output.countsText.value, "2 exercises · 5 sets")
        XCTAssertEqual(sut.output.exercises.value, [
            RoutineExercisePresentationItem(id: "A", exerciseName: "Bench Press", imageURL: nil,
                                             setsText: "4 sets", restText: "Rest 01m 30s"),
            RoutineExercisePresentationItem(id: "B", exerciseName: "Unknown Exercise", imageURL: nil,
                                             setsText: "1 set", restText: nil)
        ])

        try repo.saveRoutine(Fixture.routine(id: "PUSH", name: "Renamed"))

        XCTAssertEqual(sut.output.title.value, "Renamed")
    }

    func test_detail_start_sendsTheRoutine() {
        let sut = makeDetail()
        var started: [RoutineDomainModel] = []
        sut.output.startWorkoutEvent.sink { started.append($0) }.store(in: &cancellables)

        sut.input.didTapStart.send()

        XCTAssertEqual(started, [push])
    }

    func test_detail_edit_sendsTheRoutine() {
        let sut = makeDetail()
        var edited: [RoutineDomainModel] = []
        sut.output.editRoutineEvent.sink { edited.append($0) }.store(in: &cancellables)

        sut.input.didTapEdit.send()

        XCTAssertEqual(edited, [push])
    }

    func test_detail_delete_removesLocalAndCloudCopy() async {
        let sut = makeDetail()
        var deletedCount = 0
        sut.output.routineDeletedEvent.sink { deletedCount += 1 }.store(in: &cancellables)

        sut.input.deleteRoutine.send()

        XCTAssertEqual(deletedCount, 1)
        XCTAssertEqual(repo.stored.map(\.id), ["LEGS"])
        XCTAssertEqual(syncManager.cancelled, [.routine("PUSH")])
        await waitUntil { self.cloud.deletedRoutineIDs == ["PUSH"] }
    }

    func test_detail_deleteFails_keepsEverything() {
        let sut = makeDetail()
        repo.deleteError = TestError()
        var messages: [String] = []
        sut.output.errorMessage.sink { messages.append($0) }.store(in: &cancellables)
        sut.output.routineDeletedEvent.sink { XCTFail("Nothing was deleted") }.store(in: &cancellables)

        sut.input.deleteRoutine.send()

        XCTAssertEqual(messages, ["Test error"])
        XCTAssertTrue(syncManager.cancelled.isEmpty)
        XCTAssertTrue(cloud.deletedRoutineIDs.isEmpty)
    }
}
