//
//  SettingsVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class SettingsVMTests: XCTestCase {

    private var auth: MockAuthService!
    private var health: MockHealthKitService!
    private var preferences: MockPreferencesService!
    private var wipe: MockUserDataWipeService!
    private var syncManager: MockSyncManager!
    private var userManager: UserManager!
    private var log: CallLog!
    private var sut: SettingsVM!
    private var cancellables = Set<AnyCancellable>()

    override func setUp() async throws {
        try await super.setUp()
        log = CallLog()
        auth = MockAuthService()
        health = MockHealthKitService()
        preferences = MockPreferencesService()
        wipe = MockUserDataWipeService()
        syncManager = MockSyncManager()
        syncManager.log = log
        auth.log = log
        wipe.log = log
        userManager = UserManager()
        userManager.updateUser(UserModel(id: "U", name: "Name", email: "a@b.co"))
        sut = SettingsVM(userService: MockUserService(), userManager: userManager, syncManager: syncManager, healthKitManager: health,
                         preferancesService: preferences, authService: auth, wipeService: wipe)
        sut.output.logoutCompleted.sink { [log] in log?.add("completed") }.store(in: &cancellables)
        sut.output.unsyncedWorkoutsFound.sink { [log] in log?.add("unsynced \($0)") }.store(in: &cancellables)
        sut.output.errorMessage.sink { [log] in log?.add("error \($0)") }.store(in: &cancellables)
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        userManager = nil
        syncManager = nil
        wipe = nil
        preferences = nil
        health = nil
        auth = nil
        log = nil
        try await super.tearDown()
    }

    private var healthSwitch: Bool? {
        for case .toggle(.healthKit, _, _, let isOn, _) in sut.output.settingData.value.flatMap(\.1) { return isOn }
        return nil
    }

    func test_load_showsSectionsAndStoredHealthPreference() {
        preferences.isHealthKitSyncEnabled = true

        sut.input.viewDidLoad.send()

        XCTAssertEqual(sut.output.settingData.value.map(\.0), [.account, .preferences, .logout])
        XCTAssertEqual(healthSwitch, true)
    }

    func test_accountItems_openTheirScreens() {
        var events: [AccountEvent] = []
        sut.output.preferencesOnTapped.sink { events.append($0) }.store(in: &cancellables)
        sut.input.viewDidLoad.send()

        sut.output.settingData.value.first?.1.forEach { sut.input.itemTapped.send($0) }

        XCTAssertEqual(events, [.editProfile, .editAccount])
    }

    func test_logout_uploadsWaitingWorkoutsBeforeWiping() async {
        sut.input.logoutTapped.send()
        await waitUntil { self.log.calls.contains("completed") && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["uploadPending", "wipeLocal", "signOut", "completed"])
        XCTAssertNil(userManager.currentUser)
    }

    func test_logout_unsyncedWorkouts_asksInsteadOfWiping() async {
        syncManager.pendingCount = 2

        sut.input.logoutTapped.send()
        await waitUntil { !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["uploadPending", "unsynced 2"])
        XCTAssertNotNil(userManager.currentUser)
    }

    func test_logout_confirmedWithoutUpload_wipesAndSignsOut() async {
        syncManager.pendingCount = 2

        sut.input.logoutWithoutUploadConfirmed.send()
        await waitUntil { self.log.calls.contains("completed") }

        XCTAssertEqual(log.calls, ["wipeLocal", "signOut", "completed"])
    }

    func test_logout_tappedTwice_runsOnce() async {
        sut.input.logoutTapped.send()
        sut.input.logoutTapped.send()
        await waitUntil { self.log.calls.contains("completed") && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls.filter { $0 == "wipeLocal" }.count, 1)
    }

    /// The screen disappears on completion, so a later value could never hide the loading overlay
    func test_logout_stopsLoadingBeforeCompleting() async {
        var isLoadingAtCompletion: Bool?
        sut.output.logoutCompleted
            .sink { [weak self] in isLoadingAtCompletion = self?.sut.output.isLoading.value }
            .store(in: &cancellables)

        sut.input.logoutTapped.send()
        await waitUntil { isLoadingAtCompletion != nil }

        XCTAssertEqual(isLoadingAtCompletion, false)
    }

    func test_logout_wipeFailure_keepsUserSignedIn() async {
        wipe.wipeError = TestError()

        sut.input.logoutTapped.send()
        await waitUntil { self.log.calls.count == 3 && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["uploadPending", "wipeLocal", "error Test error"])
        XCTAssertNotNil(userManager.currentUser)
    }

    func test_health_granted_isStoredAndStaysOn() async {
        sut.input.toggleHealthKit.send(true)
        await waitUntil { self.healthSwitch != nil }

        XCTAssertEqual(healthSwitch, true)
        XCTAssertTrue(preferences.isHealthKitSyncEnabled)
    }

    func test_health_off_isStored() {
        preferences.isHealthKitSyncEnabled = true

        sut.input.toggleHealthKit.send(false)

        XCTAssertFalse(preferences.isHealthKitSyncEnabled)
    }

    func test_health_denied_showsErrorAndSwitchesBack() async {
        health.authorizationGranted = false

        sut.input.toggleHealthKit.send(true)
        await waitUntil { self.healthSwitch != nil }

        XCTAssertEqual(log.calls, ["error HealthKit access denied"])
        XCTAssertEqual(healthSwitch, false)
        XCTAssertFalse(preferences.isHealthKitSyncEnabled)
    }
}
