//
//  ProfileVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

/// Profile and Edit Profile.
@MainActor
final class ProfileVMTests: XCTestCase {

    private var users: MockUserService!
    private var workouts: MockWorkoutRepository!
    private var cloud: MockFirebaseSyncService!
    private var syncManager: MockSyncManager!
    private var images: MockImageKitService!
    private var share: MockWorkoutShareService!
    private var userManager: UserManager!
    private var cancellables = Set<AnyCancellable>()

    private let user = UserModel(id: "U", name: "Name", email: "a@b.co", profileImage: "old.jpg", bio: "Bio")

    override func setUp() async throws {
        try await super.setUp()
        users = MockUserService()
        workouts = MockWorkoutRepository()
        cloud = MockFirebaseSyncService()
        syncManager = MockSyncManager()
        images = MockImageKitService()
        share = MockWorkoutShareService()
        userManager = UserManager()
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        userManager = nil
        share = nil
        images = nil
        syncManager = nil
        cloud = nil
        workouts = nil
        users = nil
        try await super.tearDown()
    }

    //MARK: - Profile
    private func makeProfile() -> ProfileVM {
        ProfileVM(userService: users, workoutRepo: workouts, shareService: share,
                  syncManager: syncManager, syncService: cloud, userManger: userManager)
    }

    func test_profile_load_publishesUserAndFetchesWorkouts() async {
        users.getUserResult = .success(user)
        let sut = makeProfile()

        sut.input.viewDidLoad.send()
        XCTAssertTrue(sut.output.isLoading.value)
        await waitUntil { sut.output.userInfo.value != nil }

        XCTAssertEqual(sut.output.userInfo.value, user)
        XCTAssertEqual(userManager.currentUser, user)
        XCTAssertTrue(workouts.isFetchWorkoutCalled)
        XCTAssertFalse(sut.output.isLoading.value)
    }

    func test_profile_saveAsTemplate_opensEditorWithTheWorkout() {
        workouts.stubbedWorkoutToReturn = Fixture.workout(name: "Leg Day")
        let sut = makeProfile()
        var names: [String] = []
        sut.output.showTemplateEditor.sink { names.append($0.name) }.store(in: &cancellables)

        sut.input.saveAsTemplate.send("W")

        XCTAssertEqual(names, ["Leg Day"])
    }

    func test_profile_loadFailure_showsError() async {
        let sut = makeProfile()
        var errors: [String] = []
        sut.output.errorMessage.sink { errors.append($0) }.store(in: &cancellables)

        sut.input.viewDidLoad.send()
        await waitUntil { !errors.isEmpty }

        XCTAssertEqual(errors, ["Test error"])
        XCTAssertFalse(sut.output.isLoading.value)
    }

    func test_profile_totalsCoverAllWorkouts_listShowsFiveNewest() async {
        let sut = makeProfile()
        let all = (0..<7).map { day in
            Fixture.workout(name: "\(day)", duration: 60, volume: 100,
                            date: Date().addingTimeInterval(-Double(day) * 86_400))
        }

        workouts.workoutPublisher.send(all.reversed())
        await waitUntil { sut.output.userStats.value.workouts == 7 }

        XCTAssertEqual(sut.output.userStats.value.volume, 700)
        XCTAssertEqual(sut.output.userStats.value.duration, 420)
        XCTAssertEqual(sut.output.profileWorkouts.value.map(\.name), ["0", "1", "2", "3", "4"])
        XCTAssertEqual(sut.output.chartData.value.count, 7)
    }

    func test_profile_delete_removesLocalAndCloudCopy() async {
        let sut = makeProfile()

        sut.input.deleteWorkout.send("W1")
        await waitUntil { !self.cloud.deletedWorkoutIDs.isEmpty }

        XCTAssertEqual(workouts.capturedDeletedWorkoutID, "W1")
        XCTAssertEqual(cloud.deletedWorkoutIDs, ["W1"])
        XCTAssertEqual(syncManager.cancelled, [.workout("W1")])
    }

    func test_profile_share_publishesText() {
        workouts.stubbedWorkoutToReturn = Fixture.workout(id: "W1")
        share.stubbedShareText = "Text"
        let sut = makeProfile()
        var shared: [String] = []
        sut.output.showShareSheet.sink { shared.append($0) }.store(in: &cancellables)

        sut.input.shareWorkout.send("W1")

        XCTAssertEqual(shared, ["Text"])
        XCTAssertEqual(share.capturedWorkoutToShare?.id, "W1")
    }

    //MARK: - Edit profile
    private func makeEdit() -> EditProfileVM {
        userManager.updateUser(user)
        return EditProfileVM(userService: users, imageService: images, userManager: userManager)
    }

    private func save(_ sut: EditProfileVM) async -> [String] {
        let log = CallLog()
        sut.output.saveCompleted.sink { log.add("saved") }.store(in: &cancellables)
        sut.output.errorMessage.sink { log.add("error \($0)") }.store(in: &cancellables)
        sut.input.saveButtonTapped.send()
        await waitUntil { !log.calls.isEmpty && !sut.output.isLoading.value }
        return log.calls
    }

    func test_edit_saveButton_needsRealChangeAndName() {
        let sut = makeEdit()
        for (name, enabled) in [("Name", false), (" Name ", false), ("", false), ("New", true)] {
            sut.input.nameChanged.send(name)
            XCTAssertEqual(sut.output.isSaveEnabled.value, enabled, name)
        }
        sut.input.nameChanged.send("Name")
        sut.input.bioChanged.send("New bio")
        XCTAssertTrue(sut.output.isSaveEnabled.value)
    }

    func test_edit_saveWithoutPhoto_keepsOldPhoto() async {
        let sut = makeEdit()
        sut.input.nameChanged.send("New")
        sut.input.bioChanged.send("New bio")

        let result = await save(sut)

        XCTAssertEqual(result, ["saved"])
        XCTAssertTrue(images.uploads.isEmpty)
        XCTAssertEqual(users.profileUpdates, [["New", "New bio", "old.jpg"]])
        XCTAssertEqual(userManager.currentUser?.name, "New")
        XCTAssertEqual(userManager.currentUser?.bio, "New bio")
        XCTAssertEqual(userManager.currentUser?.profileImage, "old.jpg")
    }

    func test_edit_save_sendsTrimmedTextToCloud() async {
        let sut = makeEdit()
        sut.input.nameChanged.send(" New ")
        sut.input.bioChanged.send(" New bio\n")

        _ = await save(sut)

        XCTAssertEqual(users.profileUpdates, [["New", "New bio", "old.jpg"]])
    }

    func test_edit_saveWithPhoto_storesUploadedURL() async {
        let sut = makeEdit()
        sut.input.profileItemSelected.send(Data([1]))
        XCTAssertTrue(sut.output.isSaveEnabled.value)

        let result = await save(sut)

        XCTAssertEqual(result, ["saved"])
        XCTAssertEqual(images.uploads, [Data([1])])
        XCTAssertEqual(userManager.currentUser?.profileImage, "https://example.com/new.jpg")
    }

    func test_edit_uploadFailure_changesNothing() async {
        images.uploadResult = .failure(TestError())
        let sut = makeEdit()
        sut.input.nameChanged.send("New")
        sut.input.profileItemSelected.send(Data([1]))

        let result = await save(sut)

        XCTAssertEqual(result, ["error Test error"])
        XCTAssertTrue(users.profileUpdates.isEmpty)
        XCTAssertEqual(userManager.currentUser, user)
    }
}
