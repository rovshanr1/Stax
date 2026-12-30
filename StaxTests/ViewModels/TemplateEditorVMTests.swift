//
//  TemplateEditorVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class TemplateEditorVMTests: XCTestCase {

    private var repo: MockWorkoutTemplateRepository!
    private var syncManager: MockSyncManager!
    private var cancellables = Set<AnyCancellable>()
    private var events: [String] = []

    private let stored = Fixture.template(id: "T", name: "Push Day", createdAt: Date(timeIntervalSince1970: 0), exercises: [
        Fixture.templateExercise(id: "A", definition: Fixture.definition(name: "Bench Press"), order: 0, sets: 4, rest: 90),
        Fixture.templateExercise(id: "B", definition: Fixture.definition(name: "Fly"), order: 1),
        Fixture.templateExercise(id: "C", definition: Fixture.definition(name: "Dip"), order: 2)
    ])

    override func setUp() async throws {
        try await super.setUp()
        repo = MockWorkoutTemplateRepository()
        syncManager = MockSyncManager()
        events = []
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        syncManager = nil
        repo = nil
        try await super.tearDown()
    }

    private func makeSUT(_ template: WorkoutTemplateDomainModel) -> TemplateEditorVM {
        let sut = TemplateEditorVM(template: template, templateRepo: repo, syncManager: syncManager)
        sut.output.closeEvent.sink { [weak self] in self?.events.append("close") }.store(in: &cancellables)
        sut.output.confirmDiscardEvent.sink { [weak self] in self?.events.append("confirm") }.store(in: &cancellables)
        sut.output.errorMessage.sink { [weak self] in self?.events.append($0) }.store(in: &cancellables)
        return sut
    }

    //MARK: - Create
    func test_new_needsNameAndExerciseToSave() {
        let sut = makeSUT(WorkoutTemplateDomainModel())
        XCTAssertEqual(sut.output.title, "New Template")
        XCTAssertFalse(sut.output.canSave.value)

        sut.input.changeName.send("Legs")
        XCTAssertFalse(sut.output.canSave.value, "No exercises")

        sut.input.addExercise.send(Fixture.definition())
        XCTAssertTrue(sut.output.canSave.value)

        sut.input.changeName.send("   ")
        XCTAssertFalse(sut.output.canSave.value, "Blank name")
        sut.input.didTapSave.send()
        XCTAssertTrue(repo.stored.isEmpty)
        XCTAssertTrue(events.isEmpty)
    }

    func test_save_storesUploadsAndCloses() async {
        let sut = makeSUT(WorkoutTemplateDomainModel())
        sut.input.changeName.send(" Legs ")
        sut.input.addExercise.send(Fixture.definition(name: "Squat"))
        let id = sut.output.exercises.value[0].id
        sut.input.changeSetCount.send((id, 5))
        sut.input.changeRestTime.send((id, 180))

        sut.input.didTapSave.send()

        XCTAssertEqual(repo.stored.map(\.name), ["Legs"])
        XCTAssertEqual(repo.stored.first?.exercises.map(\.setCount), [5])
        XCTAssertEqual(repo.stored.first?.exercises.map(\.restTime), [180])
        XCTAssertEqual(syncManager.marked, repo.stored.map { .template($0.id) })
        XCTAssertEqual(events, ["close"])
        await waitUntil { self.syncManager.log.calls == ["uploadPending"] }
    }

    func test_save_failure_keepsTheEditorOpen() {
        let sut = makeSUT(stored)
        repo.saveError = TestError()

        sut.input.didTapSave.send()

        XCTAssertEqual(events, ["Test error"])
        XCTAssertTrue(syncManager.marked.isEmpty)
    }

    //MARK: - Edit
    func test_edit_reordersAndRemoves_keepingIdentity() {
        repo.stored = [stored]
        let sut = makeSUT(stored)
        XCTAssertEqual(sut.output.title, "Edit Template")
        XCTAssertEqual(sut.output.initialName, "Push Day")

        sut.input.moveExercise.send(("A", -1))
        XCTAssertEqual(sut.output.exercises.value.map(\.id), ["A", "B", "C"], "Already first")
        sut.input.moveExercise.send(("C", -1))
        sut.input.removeExercise.send("A")
        XCTAssertEqual(sut.output.exercises.value.map(\.isFirst), [true, false])
        XCTAssertEqual(sut.output.exercises.value.map(\.isLast), [false, true])
        sut.input.didTapSave.send()

        XCTAssertEqual(repo.stored.count, 1)
        XCTAssertEqual(repo.stored.first?.id, "T")
        XCTAssertEqual(repo.stored.first?.createdAt, stored.createdAt)
        XCTAssertEqual(repo.stored.first?.exercises.map(\.id), ["C", "B"])
        XCTAssertEqual(repo.stored.first?.exercises.map(\.orderIndex), [0, 1])
    }

    func test_cancel_asksOnlyWhenSomethingChanged() {
        let sut = makeSUT(stored)

        sut.input.didTapCancel.send()
        XCTAssertEqual(events, ["close"])

        sut.input.changeSetCount.send(("A", 5))
        sut.input.didTapCancel.send()
        XCTAssertEqual(events, ["close", "confirm"])

        sut.input.changeSetCount.send(("A", 4))
        sut.input.didTapCancel.send()
        XCTAssertEqual(events, ["close", "confirm", "close"], "Changed back")
    }

    //MARK: - From a workout
    func test_fromWorkout_keepsOnlyCompletedSets() {
        let workout = Fixture.workout(name: "Leg Day", exercises: [
            Fixture.exercise(definition: Fixture.definition(name: "Leg Press"), order: 2, sets: [Fixture.set(done: true)]),
            Fixture.exercise(definition: Fixture.definition(name: "Skipped"), order: 1, sets: [Fixture.set()]),
            Fixture.exercise(definition: Fixture.definition(name: "Squat"), order: 0,
                             sets: [Fixture.set(done: true, rest: 90), Fixture.set(done: true, rest: 90), Fixture.set(rest: 90)]),
            Fixture.exercise(definition: nil, order: 3, sets: [Fixture.set(done: true)])
        ])

        let template = WorkoutTemplateDomainModel(workout: workout)

        XCTAssertNotEqual(template.id, workout.id)
        XCTAssertEqual(template.name, "Leg Day")
        XCTAssertEqual(template.exercises.map { $0.exercise?.name }, ["Squat", "Leg Press"])
        XCTAssertEqual(template.exercises.map(\.setCount), [2, 1])
        XCTAssertEqual(template.exercises.map(\.restTime), [90, 0])
        XCTAssertEqual(template.exercises.map(\.orderIndex), [0, 1])
    }
}
