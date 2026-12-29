//
//  WorkoutDetailVMTests.swift
//  StaxTests
//

import XCTest
@testable import Stax
import Combine

@MainActor
final class WorkoutDetailVMTests: XCTestCase {

    private var repository: MockWorkoutRepository!
    private var sut: WorkoutDetailVM!

    override func setUp() async throws {
        try await super.setUp()
        repository = MockWorkoutRepository()
        sut = WorkoutDetailVM(workoutID: "W1", workoutRepo: repository)
    }

    override func tearDown() async throws {
        sut = nil
        repository = nil
        try await super.tearDown()
    }

    func test_load_publishesSummarySplitAndExercises() {
        repository.stubbedWorkoutToReturn = Fixture.workout(
            id: "W1", name: "Push", duration: 3600, volume: 1500, description: "Note", sets: 1,
            exercises: [Fixture.exercise(id: "E1", definition: Fixture.definition(name: "Bench", muscle: .chest),
                                         notes: "Heavy",
                                         sets: [Fixture.set(id: "S2", weight: 90, reps: 5, order: 1),
                                                Fixture.set(id: "S1", weight: 80, reps: 8, done: true, order: 0)])]
        )

        sut.input.viewDidLoad.send()

        let summary = sut.output.summaryData.value
        XCTAssertEqual(summary?.workoutName, "Push")
        XCTAssertEqual(summary?.workoutDescription, "Note")
        XCTAssertEqual(summary?.durationString, "01h 00m 00s")
        XCTAssertEqual(summary?.volumeString, "1.5k")
        XCTAssertEqual(summary?.setsLabel, "1")
        XCTAssertEqual(sut.output.muscleSplitData.value?.muscleData, [MuscleData(muscleName: "Chest", percentage: 100)])

        let section = sut.output.exerciseData.value?.first
        XCTAssertEqual(section?.headerItem.id, "E1")
        XCTAssertEqual(section?.headerItem.exerciseName, "Bench")
        XCTAssertEqual(section?.headerItem.note, "Heavy")
        XCTAssertEqual(section?.items.map(\.id), ["S1", "S2"], "Sets are sorted by order index")
        XCTAssertEqual(section?.items.map(\.setIndex), [1, 2])
        XCTAssertEqual(section?.items.map(\.repsString), ["8", "5"])
    }

    func test_load_withoutCompletedSets_hidesMuscleSplit() {
        repository.stubbedWorkoutToReturn = Fixture.workout(exercises: [Fixture.exercise(sets: [Fixture.set()])])

        sut.input.viewDidLoad.send()

        XCTAssertNotNil(sut.output.summaryData.value)
        XCTAssertNil(sut.output.muscleSplitData.value)
    }

    func test_load_unknownWorkout_publishesNothing() {
        sut.input.viewDidLoad.send()

        XCTAssertNil(sut.output.summaryData.value)
        XCTAssertNil(sut.output.exerciseData.value)
    }
}
