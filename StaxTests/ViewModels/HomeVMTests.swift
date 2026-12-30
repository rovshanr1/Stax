//
//  HomeVMTests.swift
//  StaxTests
//
//  Created by Rovshan Rasulov on 12.06.26.
//

import XCTest
@testable import Stax
import Combine

@MainActor
final class HomeVMTests: XCTestCase {
    var sut: HomeVM!
    var mockWorkoutRepository: MockWorkoutRepository!
    var mockWorkoutShareService: MockWorkoutShareService!
    var mockFirebaseService: MockFirebaseSyncService!
    var mockSyncManager: MockSyncManager!
    
    var cancellables: Set<AnyCancellable>!
    
    var mockWorkoutDM = WorkoutDomainModel(id: "ABC-123",
                                           name: "x",
                                           duration: 0,
                                           volume: 0,
                                           workoutDescription: nil,
                                           date: Date(),
                                           caloriesBurned: 0,
                                           sets: 0,
                                           workoutExercises: [])
    
    override func setUp() async throws {
        try await super.setUp()
        mockWorkoutRepository = MockWorkoutRepository()
        mockWorkoutShareService = MockWorkoutShareService()
        mockFirebaseService = MockFirebaseSyncService()
        mockSyncManager = MockSyncManager()
        
        cancellables = []
        
        sut = HomeVM(workoutRepo: mockWorkoutRepository,
                     shareService: mockWorkoutShareService,
                     syncManager: mockSyncManager,
                     synService: mockFirebaseService)
        
        mockWorkoutRepository.stubbedWorkoutToReturn = mockWorkoutDM
        
        
        
    }
    
    override func tearDown() async throws {
        sut = nil
        mockWorkoutRepository = nil
        mockWorkoutShareService = nil
        mockFirebaseService = nil
        mockSyncManager = nil
        cancellables = nil
        try await super.tearDown()
    }
    
    func test_deleteWorkout_invokesRepositoryWithCorrectID(){
        let id: String = "ABC-123"
        
        sut.input.deleteWorkout.send(id)
        
        XCTAssertEqual(mockWorkoutRepository.capturedDeletedWorkoutID, id, "Repository should be called with the correct workout ID")
    }
    
    func test_saveAsTemplate_opensEditorWithTheWorkout() {
        mockWorkoutRepository.stubbedWorkoutToReturn = Fixture.workout(name: "Leg Day", exercises: [
            Fixture.exercise(definition: Fixture.definition(name: "Squat"), sets: [Fixture.set(done: true)])
        ])
        var template: WorkoutTemplateDomainModel?
        sut.output.showTemplateEditor.sink { template = $0 }.store(in: &cancellables)
        
        sut.input.saveAsTemplate.send("ABC-123")
        
        XCTAssertEqual(template?.name, "Leg Day")
        XCTAssertEqual(template?.exercises.map { $0.exercise?.name }, ["Squat"])
    }
    
    func test_deleteWorkout_cancelsItsUpload() {
        sut.input.deleteWorkout.send("ABC-123")
        
        XCTAssertEqual(mockSyncManager.cancelled, [.workout("ABC-123")])
    }
    
    func test_uploadStatus_isForwarded() {
        for status in [UploadStatus.uploading, .waiting(2), .idle] {
            mockSyncManager.uploadStatus.send(status)
            XCTAssertEqual(sut.output.uploadStatus.value, status)
        }
    }
    
    func test_retryUpload_triesWaitingWorkouts() async {
        sut.input.retryUpload.send()
        
        await waitUntil { self.mockSyncManager.log.calls == ["uploadPending"] }
    }
    
    func test_shareWorkout_invokesShareServiceWithCorrectID(){
        let expectedID: String = "ABC-123"
        
        sut.input.shareWorkout.send(expectedID)
        
        XCTAssertEqual(mockWorkoutShareService.capturedWorkoutToShare?.id, expectedID, "Share Service was called with the wrong training!")
    }
    
    func test_shareWorkout_publishesShareTextToOutput(){
        let expectedID: String = "ABC-123"
        let expectedShareText: String = "heute habe ich seher gut Sport gemacht"
        
        mockWorkoutShareService.stubbedShareText = expectedShareText
        
        let expectation = XCTestExpectation(description: "ViewModel should publish share text to output")
        
        var capturedOutputText: String?
        
        sut.output.showShareSheet
            .sink { text in
                capturedOutputText = text
                expectation.fulfill()
            }
            .store(in: &cancellables)
        
        sut.input.shareWorkout.send(expectedID)
        
        wait(for: [expectation], timeout: 1.0)
        
        XCTAssertEqual(capturedOutputText, expectedShareText, "ViewModel either threw out incorrect text or no text at all!")
        
    }

    func test_deleteWorkout_alsoDeletesCloudCopy() async {
        sut.input.deleteWorkout.send("ABC-123")

        await waitUntil { !self.mockFirebaseService.deletedWorkoutIDs.isEmpty }

        XCTAssertEqual(mockFirebaseService.deletedWorkoutIDs, ["ABC-123"])
    }

    func test_viewDidLoad_fetchesWorkouts() {
        XCTAssertFalse(mockWorkoutRepository.isFetchWorkoutCalled)

        sut.input.viewDidLoad.send()

        XCTAssertTrue(mockWorkoutRepository.isFetchWorkoutCalled)
    }

    func test_shareWorkout_unknownWorkout_publishesNothing() {
        mockWorkoutRepository.stubbedWorkoutToReturn = nil
        var published: [String] = []
        sut.output.showShareSheet.sink { published.append($0) }.store(in: &cancellables)

        sut.input.shareWorkout.send("missing")

        XCTAssertTrue(published.isEmpty)
        XCTAssertNil(mockWorkoutShareService.capturedWorkoutToShare)
    }

    func test_workouts_areMappedToPresentationItems() {
        let exercises = ["A", "B", "C", "D", "E"].map { name in
            Fixture.exercise(definition: Fixture.definition(name: name),
                             sets: [Fixture.set(), Fixture.set()])
        }
        let workout = Fixture.workout(id: "W1", name: nil, duration: 3600, volume: 1500,
                                      description: "Felt good", exercises: exercises)

        mockWorkoutRepository.workoutPublisher.send([workout])

        let item = sut.output.workouts.value?.first
        XCTAssertEqual(item?.id, "W1")
        XCTAssertEqual(item?.title, "Unknown Workout")
        XCTAssertEqual(item?.note, "Felt good")
        XCTAssertEqual(item?.time, "01h 00m 00s")
        XCTAssertEqual(item?.volume, "1.5k")
        XCTAssertEqual(item?.exerciseSummary.map(\.exerciseName),
                       ["2 sets of A", "2 sets of B", "2 sets of C"])
        XCTAssertEqual(item?.moreText, "+ 2 more exercises")
    }

    func test_workouts_withThreeExercises_hasNoMoreText() {
        let exercises = (0..<3).map { _ in Fixture.exercise(definition: Fixture.definition()) }

        mockWorkoutRepository.workoutPublisher.send([Fixture.workout(exercises: exercises)])

        XCTAssertEqual(sut.output.workouts.value?.count, 1)
        XCTAssertNil(sut.output.workouts.value?.first?.moreText)
    }
}
