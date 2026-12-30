//
//  SyncManagerTests.swift
//  StaxTests
//

import XCTest
import CoreData
import Combine
@testable import Stax

@MainActor
final class SyncManagerTests: XCTestCase {

    private var context: NSManagedObjectContext!
    private var workoutRepo: DataRepository<Workout>!
    private var exerciseRepo: DataRepository<WorkoutExercise>!
    private var setRepo: DataRepository<WorkoutSet>!
    private var definitionRepo: DataRepository<Exercise>!
    private var templateRepo: WorkoutTemplateRepository!
    private var cloud: MockFirebaseSyncService!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var sut: SyncManager!

    override func setUp() async throws {
        try await super.setUp()
        context = TestCoreData.makeContext()
        workoutRepo = DataRepository(context: context)
        exerciseRepo = DataRepository(context: context)
        setRepo = DataRepository(context: context)
        definitionRepo = DataRepository(context: context)
        templateRepo = WorkoutTemplateRepository(templateRepo: DataRepository(context: context),
                                                 templateExerciseRepo: DataRepository(context: context),
                                                 exerciseDefRepo: definitionRepo)
        cloud = MockFirebaseSyncService()
        suiteName = "SyncManagerTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        sut = makeSUT()
    }

    private func makeSUT(uploadTimeout: TimeInterval = 5) -> SyncManager {
        SyncManager(workoutRepo: workoutRepo, exerciseRepo: exerciseRepo,
                    setRepo: setRepo, exercise: definitionRepo, templateRepo: templateRepo,
                    firebaseSyncService: cloud, userDefaults: defaults, uploadTimeout: uploadTimeout)
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        cloud = nil
        templateRepo = nil
        definitionRepo = nil
        setRepo = nil
        exerciseRepo = nil
        workoutRepo = nil
        context = nil
        try await super.tearDown()
    }

    private func makeDefinition(name: String = "Bench Press") throws -> String {
        let definition = definitionRepo.create()
        let id = UUID()
        definition.id = id
        definition.name = name
        try context.save()
        return id.uuidString
    }

    func test_restore_savesWorkoutWithExercisesAndSets() throws {
        let definitionID = try makeDefinition()
        let cloud = Fixture.workout(name: "Push", duration: 900, volume: 640, description: "Note", exercises: [
            Fixture.exercise(definition: Fixture.definition(id: definitionID), notes: "Heavy",
                             sets: [Fixture.set(weight: 80, reps: 8, done: true, order: 0),
                                    Fixture.set(weight: 85, reps: 6, order: 1)])
        ])

        let result = try sut.restoreWorkouts([cloud])

        XCTAssertEqual(result.restoredWorkouts, 1)
        XCTAssertEqual(result.skippedWorkouts, 0)
        XCTAssertEqual(result.missingExerciseDefinitions, 0)
        XCTAssertFalse(context.hasChanges, "Restore must be saved")

        let local = workoutRepo.fetch(by: cloud.id)?.toDomain()
        XCTAssertEqual(local?.name, "Push")
        XCTAssertEqual(local?.duration, 900)
        XCTAssertEqual(local?.workoutDescription, "Note")
        XCTAssertEqual(local?.workoutExercises.first?.notes, "Heavy")
        XCTAssertEqual(local?.workoutExercises.first?.exercise?.name, "Bench Press")
        XCTAssertEqual(local?.workoutExercises.first?.workoutSets.map(\.weight), [80, 85])
        XCTAssertEqual(local?.workoutExercises.first?.workoutSets.map(\.isCompleted), [true, false])
    }

    func test_restore_twice_replacesInsteadOfDuplicating() throws {
        let id = UUID().uuidString
        let exercise = { Fixture.exercise(sets: [Fixture.set()]) }
        _ = try sut.restoreWorkouts([Fixture.workout(id: id, name: "Old", exercises: [exercise(), exercise()])])

        _ = try sut.restoreWorkouts([Fixture.workout(id: id, name: "New", exercises: [exercise()])])

        XCTAssertEqual(workoutRepo.fetch().map(\.name), ["New"])
        XCTAssertEqual(exerciseRepo.fetch().count, 1)
        XCTAssertEqual(setRepo.fetch().count, 1)
    }

    func test_restore_invalidIDs_skipsOnlyThoseWorkouts() throws {
        let valid = Fixture.workout(name: "Valid")
        let badWorkout = Fixture.workout(id: "not-a-uuid")
        let badExercise = Fixture.workout(exercises: [Fixture.exercise(id: "bad")])
        let badSet = Fixture.workout(exercises: [Fixture.exercise(sets: [Fixture.set(id: "bad")])])

        let result = try sut.restoreWorkouts([badWorkout, badExercise, valid, badSet])

        XCTAssertEqual(result.restoredWorkouts, 1)
        XCTAssertEqual(result.skippedWorkouts, 3)
        XCTAssertEqual(workoutRepo.fetch().map(\.name), ["Valid"])
    }

    func test_restore_missingDefinition_isCountedAndWorkoutKept() throws {
        let cloud = Fixture.workout(exercises: [Fixture.exercise(definition: Fixture.definition())])

        let result = try sut.restoreWorkouts([cloud])

        XCTAssertEqual(result.restoredWorkouts, 1)
        XCTAssertEqual(result.missingExerciseDefinitions, 1)
        XCTAssertEqual(exerciseRepo.fetch().count, 1)
        XCTAssertNil(exerciseRepo.fetch().first?.exercise)
    }

    func test_restore_saveFailure_throwsAndRollsBack() {
        // An exercise without its required workout makes the save fail validation
        _ = exerciseRepo.create()

        XCTAssertThrowsError(try sut.restoreWorkouts([Fixture.workout()]))

        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(workoutRepo.fetch().isEmpty)
    }

    //MARK: - Upload
    @discardableResult
    private func saveLocally(_ name: String) throws -> WorkoutDomainModel {
        let workout = Fixture.workout(name: name)
        _ = try sut.restoreWorkouts([workout])
        return workout
    }

    private var statuses: [UploadStatus] = []
    private var cancellables = Set<AnyCancellable>()

    private func recordStatuses() {
        statuses = []
        sut.uploadStatusPublisher.sink { [weak self] in self?.statuses.append($0) }.store(in: &cancellables)
    }

    func test_upload_success_leavesNothingWaiting() async throws {
        sut.markForUpload(.workout(try saveLocally("Push").id))
        recordStatuses()

        _ = await sut.uploadPending()
        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 0)
        XCTAssertEqual(cloud.syncedWorkouts.map(\.name), ["Push"], "It must not be uploaded again")
        XCTAssertEqual(statuses, [.idle, .uploading, .idle])
    }

    func test_upload_failure_isRetriedAfterRelaunch() async throws {
        sut.markForUpload(.workout(try saveLocally("Push").id))
        cloud.syncError = TestError()
        recordStatuses()
        let waitingWhileFailing = await sut.uploadPending()
        XCTAssertEqual(waitingWhileFailing, 1)
        XCTAssertEqual(statuses, [.idle, .uploading, .waiting(1)])

        cloud.syncError = nil
        sut = makeSUT()
        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 0)
        XCTAssertEqual(cloud.syncedWorkouts.count, 2)
    }

    /// The upload in progress carries the old version, so its success must not hide the new one
    func test_upload_workoutChangedMeanwhile_isUploadedAgain() async throws {
        let id = try saveLocally("Old").id
        cloud.syncDelay = 0.1
        sut.markForUpload(.workout(id))
        async let waiting = sut.uploadPending()
        await waitUntil { self.cloud.syncedWorkouts.count == 1 }

        workoutRepo.fetch(by: id)?.name = "New"
        sut.markForUpload(.workout(id))

        let left = await waiting
        XCTAssertEqual(left, 0)
        XCTAssertEqual(cloud.syncedWorkouts.map(\.name), ["Old", "New"])
    }

    func test_upload_calledTwice_runsOnce() async throws {
        sut.markForUpload(.workout(try saveLocally("Push").id))
        cloud.syncDelay = 0.05

        async let first = sut.uploadPending()
        async let second = sut.uploadPending()
        let results = await [first, second]

        XCTAssertEqual(results, [0, 0])
        XCTAssertEqual(cloud.syncedWorkouts.count, 1)
    }

    /// The open session may still change or be discarded
    func test_upload_heldWorkout_waitsUntilReleased() async throws {
        let id = try saveLocally("Open").id
        sut.markForUpload(.workout(id))
        sut.holdUpload(of: id)

        let whileOpen = await sut.uploadPending()
        XCTAssertEqual(whileOpen, 1)
        XCTAssertTrue(cloud.syncedWorkouts.isEmpty)

        sut.holdUpload(of: nil)
        let afterwards = await sut.uploadPending()
        XCTAssertEqual(afterwards, 0)
        XCTAssertEqual(cloud.syncedWorkouts.map(\.name), ["Open"])
    }

    /// Firestore sends queued writes by itself once the connection is back
    func test_upload_answerAfterTimeout_clearsTheWarning() async throws {
        sut = makeSUT(uploadTimeout: 0.05)
        cloud.syncDelay = 0.3
        sut.markForUpload(.workout(try saveLocally("Push").id))
        recordStatuses()

        let waiting = await sut.uploadPending()
        XCTAssertEqual(waiting, 1)
        await waitUntil { self.statuses.last == .idle }

        XCTAssertEqual(statuses, [.idle, .uploading, .waiting(1), .idle])
    }

    func test_cancelUpload_clearsTheWarning() async throws {
        let id = try saveLocally("Push").id
        cloud.syncError = TestError()
        sut.markForUpload(.workout(id))
        _ = await sut.uploadPending()
        recordStatuses()

        sut.cancelUpload(.workout(id))

        XCTAssertEqual(statuses, [.waiting(1), .idle])
    }

    func test_uploadPending_oneFailure_stillTriesTheOthers() async throws {
        let first = try saveLocally("First"), second = try saveLocally("Second")
        sut.markForUpload(.workout(first.id))
        sut.markForUpload(.workout(second.id))
        cloud.failingWorkoutIDs = [first.id]

        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 1)
        XCTAssertEqual(cloud.syncedWorkouts.map(\.name), ["First", "Second"])
    }

    func test_uploadPending_deletedWorkout_isForgotten() async {
        sut.markForUpload(.workout(UUID().uuidString))

        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 0)
        XCTAssertTrue(cloud.syncedWorkouts.isEmpty)
    }

    /// Firestore gives no answer while offline. Waiting once is enough to know that
    func test_uploadPending_noAnswer_stopsAfterOneTimeout() async throws {
        sut = makeSUT(uploadTimeout: 0.05)
        cloud.syncDelay = 1
        sut.markForUpload(.workout(try saveLocally("First").id))
        sut.markForUpload(.workout(try saveLocally("Second").id))

        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 2)
        XCTAssertEqual(cloud.syncedWorkouts.count, 1)
    }

    //MARK: - Templates
    func test_restoreTemplates_countsMissingDefinitionsAndSkipsInvalidIDs() throws {
        let known = Fixture.definition(id: try makeDefinition())
        let complete = Fixture.template(name: "Complete", exercises: [Fixture.templateExercise(definition: known)])
        let incomplete = Fixture.template(name: "Incomplete", exercises: [
            Fixture.templateExercise(definition: known), Fixture.templateExercise(definition: Fixture.definition(), order: 1)
        ])

        let missing = try sut.restoreTemplates([Fixture.template(id: "bad"), complete, incomplete])

        XCTAssertEqual(missing, 1)
        templateRepo.fetchTemplates()
        XCTAssertEqual(Set(templateRepo.templatePublisher.value?.map(\.name) ?? []), ["Complete", "Incomplete"])
    }

    func test_upload_template_isRetriedAfterRelaunchTogetherWithWorkouts() async throws {
        let template = Fixture.template()
        try templateRepo.saveTemplate(template)
        sut.markForUpload(.template(template.id))
        sut.markForUpload(.workout(try saveLocally("Push").id))
        cloud.syncError = TestError()
        let waitingWhileFailing = await sut.uploadPending()
        XCTAssertEqual(waitingWhileFailing, 2)

        cloud.syncError = nil
        sut = makeSUT()
        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 0)
        XCTAssertEqual(cloud.syncedTemplates, [template, template])
        XCTAssertEqual(cloud.syncedWorkouts.count, 2)
    }

    func test_upload_deletedTemplate_isForgotten() async throws {
        let template = Fixture.template()
        try templateRepo.saveTemplate(template)
        sut.markForUpload(.template(template.id))
        try templateRepo.deleteTemplate(by: template.id)

        let waiting = await sut.uploadPending()

        XCTAssertEqual(waiting, 0)
        XCTAssertTrue(cloud.syncedTemplates.isEmpty)
    }
}
