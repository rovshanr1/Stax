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
        auth.log = log
        wipe.log = log
        userManager = UserManager()
        userManager.updateUser(UserModel(id: "U", name: "Name", email: "a@b.co"))
        sut = SettingsVM(userService: MockUserService(), userManager: userManager, healthKitManager: health,
                         preferancesService: preferences, authService: auth, wipeService: wipe)
        sut.output.logoutCompleted.sink { [log] in log?.add("completed") }.store(in: &cancellables)
        sut.output.errorMessage.sink { [log] in log?.add("error \($0)") }.store(in: &cancellables)
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        userManager = nil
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

    func test_logout_wipesDataSignsOutAndClearsUser() async {
        sut.input.logoutTapped.send()
        await waitUntil { self.log.calls.contains("completed") && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["wipeLocal", "signOut", "completed"])
        XCTAssertNil(userManager.currentUser)
    }

    func test_logout_wipeFailure_keepsUserSignedIn() async {
        wipe.wipeError = TestError()

        sut.input.logoutTapped.send()
        await waitUntil { self.log.calls.count == 2 && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["wipeLocal", "error Test error"])
        XCTAssertNotNil(userManager.currentUser)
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
