//
//  DeleteAccountVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class DeleteAccountVMTests: XCTestCase {

    private var auth: MockAuthService!
    private var cloud: MockFirebaseSyncService!
    private var wipe: MockUserDataWipeService!
    private var log: CallLog!
    private var sut: DeleteAccountVM!
    private var cancellables = Set<AnyCancellable>()

    override func setUp() async throws {
        try await super.setUp()
        log = CallLog()
        auth = MockAuthService()
        cloud = MockFirebaseSyncService()
        wipe = MockUserDataWipeService()
        auth.log = log
        cloud.log = log
        wipe.log = log
        sut = DeleteAccountVM(authService: auth, syncService: cloud, wipeService: wipe)
        sut.output.isDeleteSuccessful.sink { [log] in log?.add("success") }.store(in: &cancellables)
        sut.output.errorMessage.sink { [log] in log?.add("error \($0)") }.store(in: &cancellables)
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        sut = nil
        wipe = nil
        cloud = nil
        auth = nil
        log = nil
        try await super.tearDown()
    }

    func test_delete_removesRemoteDataBeforeAccountAndLocalData() async {
        sut.input.currentPassword.send(" secret ")

        sut.input.deleteButtonTapped.send()
        XCTAssertTrue(sut.output.isLoading.value)
        XCTAssertTrue(wipe.pending)
        await waitUntil { self.log.calls.contains("success") && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["reauthenticate", "deleteCloudData", "deleteAccount", "wipeLocal", "success"])
        XCTAssertEqual(auth.reauthenticationPasswords, ["secret"])
    }

    func test_delete_wrongPassword_deletesNothing() async {
        auth.reauthenticateError = TestError()

        sut.input.deleteButtonTapped.send()
        await waitUntil { self.log.calls.count == 2 && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["reauthenticate", "error Test error"])
    }

    func test_delete_cloudFailure_keepsAccountAndLocalData() async {
        cloud.deleteDatabaseError = TestError()

        sut.input.deleteButtonTapped.send()
        await waitUntil { self.log.calls.count == 3 && !self.sut.output.isLoading.value }

        XCTAssertEqual(log.calls, ["reauthenticate", "deleteCloudData", "error Test error"])
    }

    func test_button_needsPasswordAndFinishedCountdown() {
        sut.input.currentPassword.send("secret")
        XCTAssertFalse(sut.output.isDeleteButtonEnabled.value, "Countdown is not finished")

        // nil means the countdown is over; sending it avoids waiting ten seconds
        sut.output.countdownText.send(nil)
        XCTAssertTrue(sut.output.isDeleteButtonEnabled.value)

        sut.input.currentPassword.send("   ")
        XCTAssertFalse(sut.output.isDeleteButtonEnabled.value, "Password is blank")
    }

    func test_countdown_ticksWhileVisible() async {
        sut.input.viewDidAppear.send()
        XCTAssertEqual(sut.output.countdownText.value, "Wait 10")

        await waitUntil(timeout: 4) { self.sut.output.countdownText.value == "Wait 9" }
        sut.input.viewDidDisappear.send()
    }
}
