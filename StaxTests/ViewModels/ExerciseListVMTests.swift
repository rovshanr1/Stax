//
//  ExerciseListVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class ExerciseListVMTests: XCTestCase {

    private var repository: MockExerciseRepository!
    private var sut: ExerciseListVM!
    private var cancellables = Set<AnyCancellable>()

    private let bench = Fixture.definition(name: "Bench Press")
    private let squat = Fixture.definition(name: "Squat")

    override func setUp() async throws {
        try await super.setUp()
        repository = MockExerciseRepository()
        repository.allExercises = [bench, squat]
        repository.searchResults = [squat]
        sut = ExerciseListVM(repository: repository)
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        repository = nil
        try await super.tearDown()
    }

    func test_load_showsAllExercises() async {
        sut.input.viewDidLoad.send()

        await waitUntil { self.sut.output.exerciseList.value == [self.bench, self.squat] }
    }

    func test_search_isDebouncedToLastQuery() async {
        ["s", "sq", "squ"].forEach { sut.input.searchTrigger.send($0) }

        await waitUntil { self.sut.output.exerciseList.value == [self.squat] }

        XCTAssertEqual(repository.searchQueries, ["squ"])
    }

    func test_clearedSearch_showsAllAgain() async {
        sut.input.searchTrigger.send("squ")
        await waitUntil { self.sut.output.exerciseList.value == [self.squat] }

        sut.input.searchTrigger.send("")

        await waitUntil { self.sut.output.exerciseList.value == [self.bench, self.squat] }
    }

    func test_repositoryFailure_showsEmptyList() async {
        sut.input.viewDidLoad.send()
        await waitUntil { self.sut.output.exerciseList.value.count == 2 }
        repository.error = TestError()

        sut.input.viewDidLoad.send()

        await waitUntil { self.sut.output.exerciseList.value.isEmpty }
    }

    func test_selectRow_sendsVisibleExercise_andIgnoresInvalidIndex() {
        sut.output.exerciseList.send([bench, squat])
        var selected: [String?] = []
        sut.output.navigationEvent
            .sink { if case .exerciseSelected(let exercise) = $0 { selected.append(exercise.name) } }
            .store(in: &cancellables)

        sut.input.didSelectRow.send(1)
        sut.input.didSelectRow.send(2)

        XCTAssertEqual(selected, ["Squat"])
    }
}
