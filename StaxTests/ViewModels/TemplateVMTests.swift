//
//  TemplateVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

/// The template list on the Workout tab and the template preview.
@MainActor
final class TemplateVMTests: XCTestCase {

    private var repo: MockWorkoutTemplateRepository!
    private var syncManager: MockSyncManager!
    private var cloud: MockFirebaseSyncService!
    private var cancellables = Set<AnyCancellable>()

    private let push = Fixture.template(id: "PUSH", name: "Push Day", exercises: [
        Fixture.templateExercise(id: "A", definition: Fixture.definition(name: "Bench Press"), sets: 4, rest: 90),
        Fixture.templateExercise(id: "B", definition: nil, order: 1, sets: 1)
    ])

    override func setUp() async throws {
        try await super.setUp()
        repo = MockWorkoutTemplateRepository()
        repo.stored = [push, Fixture.template(id: "LEGS", name: "Leg Day")]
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

    private func makeDetail() -> TemplateDetailVM {
        repo.fetchTemplates()
        return TemplateDetailVM(templateID: "PUSH", templateRepo: repo, syncManager: syncManager, syncService: cloud)
    }

    //MARK: - List
    func test_list_showsTemplatesAfterLoading() {
        let sut = WorkoutViewModel(templateRepo: repo)
        XCTAssertNil(sut.output.templates.value, "Unknown is not the same as empty")

        sut.input.viewDidLoad.send()

        XCTAssertEqual(sut.output.templates.value, [
            TemplatePresentationItem(id: "PUSH", name: "Push Day", exerciseNames: "Bench Press, Unknown Exercise",
                                     countsText: "2 exercises · 5 sets"),
            TemplatePresentationItem(id: "LEGS", name: "Leg Day", exerciseNames: "", countsText: "0 exercises · 0 sets")
        ])
    }

    //MARK: - Preview
    func test_detail_showsTheTemplateAndItsLaterChanges() throws {
        let sut = makeDetail()
        XCTAssertEqual(sut.output.title.value, "Push Day")
        XCTAssertEqual(sut.output.countsText.value, "2 exercises · 5 sets")
        XCTAssertEqual(sut.output.exercises.value, [
            TemplateExercisePresentationItem(id: "A", exerciseName: "Bench Press", imageURL: nil,
                                             setsText: "4 sets", restText: "Rest 01m 30s"),
            TemplateExercisePresentationItem(id: "B", exerciseName: "Unknown Exercise", imageURL: nil,
                                             setsText: "1 set", restText: nil)
        ])

        try repo.saveTemplate(Fixture.template(id: "PUSH", name: "Renamed"))

        XCTAssertEqual(sut.output.title.value, "Renamed")
    }

    func test_detail_start_sendsTheTemplate() {
        let sut = makeDetail()
        var started: [WorkoutTemplateDomainModel] = []
        sut.output.startWorkoutEvent.sink { started.append($0) }.store(in: &cancellables)

        sut.input.didTapStart.send()

        XCTAssertEqual(started, [push])
    }

    func test_detail_edit_sendsTheTemplate() {
        let sut = makeDetail()
        var edited: [WorkoutTemplateDomainModel] = []
        sut.output.editTemplateEvent.sink { edited.append($0) }.store(in: &cancellables)

        sut.input.didTapEdit.send()

        XCTAssertEqual(edited, [push])
    }

    func test_detail_delete_removesLocalAndCloudCopy() async {
        let sut = makeDetail()
        var deletedCount = 0
        sut.output.templateDeletedEvent.sink { deletedCount += 1 }.store(in: &cancellables)

        sut.input.deleteTemplate.send()

        XCTAssertEqual(deletedCount, 1)
        XCTAssertEqual(repo.stored.map(\.id), ["LEGS"])
        XCTAssertEqual(syncManager.cancelled, [.template("PUSH")])
        await waitUntil { self.cloud.deletedTemplateIDs == ["PUSH"] }
    }

    func test_detail_deleteFails_keepsEverything() {
        let sut = makeDetail()
        repo.deleteError = TestError()
        var messages: [String] = []
        sut.output.errorMessage.sink { messages.append($0) }.store(in: &cancellables)
        sut.output.templateDeletedEvent.sink { XCTFail("Nothing was deleted") }.store(in: &cancellables)

        sut.input.deleteTemplate.send()

        XCTAssertEqual(messages, ["Test error"])
        XCTAssertTrue(syncManager.cancelled.isEmpty)
        XCTAssertTrue(cloud.deletedTemplateIDs.isEmpty)
    }
}
