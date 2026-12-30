//
//  WorkoutSessionVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class WorkoutSessionVMTests: XCTestCase {

    private var session: MockSessionService!
    private var timer: MockWorkoutTimerService!
    private var restTimer: MockRestTimerService!
    private var sut: WorkoutSessionViewModel!
    private var cancellables = Set<AnyCancellable>()

    override func setUp() async throws {
        try await super.setUp()
        session = MockSessionService()
        timer = MockWorkoutTimerService()
        restTimer = MockRestTimerService()
        sut = makeSUT()
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        restTimer = nil
        timer = nil
        session = nil
        try await super.tearDown()
    }

    private func makeSUT(workoutID: String? = nil) -> WorkoutSessionViewModel {
        WorkoutSessionViewModel(sessionService: session, timerService: timer,
                                restTimerService: restTimer, workoutId: workoutID)
    }

    /// One exercise "E" with sets "S1", "S2", ...
    private func showExercise(type: ExerciseType = .weighted, sets: [WorkoutSetDomainModel]) {
        session.exercises.send([Fixture.exercise(id: "E", definition: Fixture.definition(type: type), sets: sets)])
    }

    //MARK: - Lifecycle
    func test_viewDidLoad_existingWorkout_continuesSavedDuration() {
        session.initialDuration = 1800
        sut = makeSUT(workoutID: "EXISTING")

        sut.input.viewDidLoad.send()

        XCTAssertEqual(session.setupWorkoutIDs, ["EXISTING"])
        XCTAssertEqual(timer.secondsElapsed, 1800)
    }

    func test_viewDidLoad_withTemplate_startsFromIt() {
        let template = Fixture.template()
        sut = WorkoutSessionViewModel(sessionService: session, timerService: timer,
                                      restTimerService: restTimer, template: template)

        sut.input.viewDidLoad.send()

        XCTAssertEqual(session.startedTemplates, [template])
        XCTAssertTrue(session.setupWorkoutIDs.isEmpty)
    }

    func test_finish_stopsTimer_savesAndPublishesStats() {
        var event: (String, WorkoutStats)?
        sut.output.finishWorkoutEvent.sink { event = $0 }.store(in: &cancellables)
        sut.input.viewDidAppear.send()
        XCTAssertTrue(timer.isRunning)
        session.stats.send((volume: 640, sets: 3))
        timer.secondsElapsed = 600

        sut.input.didTapFinish.send()

        XCTAssertFalse(timer.isRunning)
        XCTAssertEqual(session.finishedDurations, [600])
        XCTAssertEqual(event?.0, "WORKOUT")
        XCTAssertEqual(event?.1.duration, 600)
        XCTAssertEqual(event?.1.volume, 640)
        XCTAssertEqual(event?.1.totalSets, 3)
        XCTAssertEqual(event?.1.caloriesBurned, 60)
    }

    func test_finish_withoutCompletedSet_keepsSessionRunning() {
        var finishCount = 0
        var errors: [String] = []
        sut.output.finishValidationError.sink { errors.append($0) }.store(in: &cancellables)
        sut.output.finishWorkoutEvent.sink { _ in finishCount += 1 }.store(in: &cancellables)
        sut.input.viewDidAppear.send()
        showExercise(sets: [Fixture.set(id: "S1", weight: 80, reps: 8)])

        sut.input.didTapFinish.send()

        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(finishCount, 0)
        XCTAssertTrue(session.finishedDurations.isEmpty, "Saving the duration would add the workout to Home")
        XCTAssertTrue(timer.isRunning)
    }

    func test_finish_withoutActiveWorkout_doesNothing() {
        var eventCount = 0
        sut.output.finishWorkoutEvent.sink { _ in eventCount += 1 }.store(in: &cancellables)
        session.currentWorkoutID = nil
        session.stats.send((volume: 640, sets: 3))

        sut.input.didTapFinish.send()

        XCTAssertTrue(session.finishedDurations.isEmpty)
        XCTAssertEqual(eventCount, 0)
    }

    func test_cancel_cancelsSessionAndNotifies() {
        var eventCount = 0
        sut.output.cancelWorkoutEvent.sink { eventCount += 1 }.store(in: &cancellables)

        sut.input.didTapCancel.send()

        XCTAssertEqual(session.cancelCallCount, 1)
        XCTAssertEqual(eventCount, 1)
    }

    //MARK: - Sets
    func test_completeSet_emptyFields_usePreviousValues() {
        showExercise(sets: [Fixture.set(id: "S1", previousWeight: 80, previousReps: 8)])

        sut.input.updateSet.send(("S1", 0, 0, true))

        XCTAssertEqual(session.setUpdates, [.init(setID: "S1", weight: 80, reps: 8, isDone: true)])
    }

    func test_completeSet_missingValues_reportsErrorWithoutSaving() {
        showExercise(sets: [Fixture.set(id: "S1")])
        var errors: [String] = []
        sut.output.setValidationError.sink { errors.append($0) }.store(in: &cancellables)

        sut.input.updateSet.send(("S1", 0, 5, true))

        XCTAssertEqual(errors, ["S1"])
        XCTAssertTrue(session.setUpdates.isEmpty)
    }

    func test_completeSet_bodyweight_needsNoWeight() {
        showExercise(type: .bodyweight, sets: [Fixture.set(id: "S1")])

        sut.input.updateSet.send(("S1", 0, 12, true))

        XCTAssertEqual(session.setUpdates, [.init(setID: "S1", weight: 0, reps: 12, isDone: true)])
    }

    func test_exerciseNote_isDebounced() async {
        sut.input.updateExerciseNote.send(("E", "H"))
        sut.input.updateExerciseNote.send(("E", "Heavy"))

        await waitUntil { !self.session.noteUpdates.isEmpty }

        XCTAssertEqual(session.noteUpdates, ["Heavy"])
    }

    //MARK: - Rest timer
    func test_completeSet_startsRestTimer() {
        showExercise(sets: [Fixture.set(id: "S1"), Fixture.set(id: "S2")])
        sut.input.setRestDuration.send(("E", 90))

        sut.input.updateSet.send(("S1", 80, 8, true))

        XCTAssertEqual(restTimer.startedDurations, [90])
    }

    func test_completeSet_withoutRestDuration_doesNotStartTimer() {
        showExercise(sets: [Fixture.set(id: "S1"), Fixture.set(id: "S2")])

        sut.input.updateSet.send(("S1", 80, 8, true))

        XCTAssertEqual(session.setUpdates.count, 1)
        XCTAssertTrue(restTimer.startedDurations.isEmpty)
    }

    func test_completeLastSet_stopsRestTimerInsteadOfStarting() {
        showExercise(sets: [Fixture.set(id: "S1"), Fixture.set(id: "S2")])
        sut.input.setRestDuration.send(("E", 90))
        sut.input.updateSet.send(("S1", 80, 8, true))

        sut.input.updateSet.send(("S2", 80, 8, true))

        XCTAssertEqual(restTimer.startedDurations, [90])
        XCTAssertEqual(restTimer.stopCallCount, 1)
    }

    func test_editCompletedSet_doesNotRestartRestTimer() {
        showExercise(sets: [Fixture.set(id: "S1", weight: 80, reps: 8, done: true), Fixture.set(id: "S2")])
        sut.input.setRestDuration.send(("E", 90))

        sut.input.updateSet.send(("S1", 85, 8, true))

        XCTAssertEqual(session.setUpdates.count, 1)
        XCTAssertTrue(restTimer.startedDurations.isEmpty)
    }

    func test_undoSet_stopsOnlyItsOwnRestTimer() {
        let sets = [Fixture.set(id: "S1", done: true), Fixture.set(id: "S2"), Fixture.set(id: "S3")]
        showExercise(sets: sets)
        sut.input.setRestDuration.send(("E", 90))
        sut.input.updateSet.send(("S2", 80, 8, true))

        sut.input.updateSet.send(("S1", 80, 8, false))
        XCTAssertEqual(restTimer.stopCallCount, 0)

        showExercise(sets: [sets[0], Fixture.set(id: "S2", weight: 80, reps: 8, done: true), sets[2]])
        sut.input.updateSet.send(("S2", 80, 8, false))
        XCTAssertEqual(restTimer.stopCallCount, 1)
    }

    func test_setRestDuration_isStoredWithTheWorkout() {
        sut.input.setRestDuration.send(("E", 90))
        XCTAssertEqual(session.restUpdates, ["E": 90])

        sut.input.setRestDuration.send(("E", 0))
        XCTAssertEqual(session.restUpdates, ["E": 0])
    }

    func test_viewDidLoad_showsStoredRestDurations() {
        session.exercises.send([Fixture.exercise(id: "E", sets: [Fixture.set(rest: 90)]),
                                Fixture.exercise(id: "OFF", sets: [Fixture.set()])])

        sut.input.viewDidLoad.send()

        XCTAssertEqual(sut.output.restDurations.value, ["E": 90])
    }

    func test_removeRestDuration_stopsActiveTimer() {
        showExercise(sets: [Fixture.set(id: "S1"), Fixture.set(id: "S2")])
        sut.input.setRestDuration.send(("E", 90))
        sut.input.updateSet.send(("S1", 80, 8, true))

        sut.input.setRestDuration.send(("E", 0))

        XCTAssertNil(sut.restDuration(for: "E"))
        XCTAssertEqual(restTimer.stopCallCount, 1)
    }
}
