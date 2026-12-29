//
//  AccountVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

/// Change email, password and name, and the account menu.
@MainActor
final class AccountVMTests: XCTestCase {

    private var auth: MockAuthService!
    private var users: MockUserService!
    private var userManager: UserManager!
    private var cancellables = Set<AnyCancellable>()

    override func setUp() async throws {
        try await super.setUp()
        auth = MockAuthService()
        users = MockUserService()
        userManager = UserManager()
        userManager.updateUser(UserModel(id: "U", name: "Old Name", email: "old@b.co"))
    }

    override func tearDown() async throws {
        cancellables.removeAll()
        userManager = nil
        users = nil
        auth = nil
        try await super.tearDown()
    }

    private func record(saved: PassthroughSubject<Void, Never>, error: PassthroughSubject<String, Never>) -> CallLog {
        let log = CallLog()
        saved.sink { log.add("saved") }.store(in: &cancellables)
        error.sink { log.add("error \($0)") }.store(in: &cancellables)
        return log
    }

    //MARK: - Email
    private func makeEmail() -> ChangeEmailVM {
        ChangeEmailVM(authService: auth, userService: users, userManager: userManager)
    }

    func test_email_button_needsNewValidAddress() {
        let sut = makeEmail()
        for (email, enabled) in [("old@b.co", false), ("invalid", false), ("  ", false), ("new@b.co", true)] {
            sut.input.emailChanged.send(email)
            XCTAssertEqual(sut.output.isUpdateButtonEnabled.value, enabled, email)
        }
    }

    func test_email_save_updatesAuthCloudAndLocalUser() async {
        let sut = makeEmail()
        let log = record(saved: sut.output.saveCompletion, error: sut.output.errorMessage)
        sut.input.emailChanged.send(" new@b.co ")

        sut.input.updateButtonTapped.send()
        await waitUntil { !log.calls.isEmpty }

        XCTAssertEqual(log.calls, ["saved"])
        XCTAssertEqual(auth.emailChanges, ["new@b.co"])
        XCTAssertEqual(users.emailUpdates, ["new@b.co"])
        XCTAssertEqual(userManager.currentUser?.email, "new@b.co")
        XCTAssertFalse(sut.output.isLoading.value)
    }

    func test_email_authFailure_keepsOldAddress() async {
        auth.updateError = TestError()
        let sut = makeEmail()
        let log = record(saved: sut.output.saveCompletion, error: sut.output.errorMessage)
        sut.input.emailChanged.send("new@b.co")

        sut.input.updateButtonTapped.send()
        await waitUntil { !log.calls.isEmpty }

        XCTAssertEqual(log.calls, ["error Test error"])
        XCTAssertTrue(users.emailUpdates.isEmpty)
        XCTAssertEqual(userManager.currentUser?.email, "old@b.co")
        XCTAssertFalse(sut.output.isLoading.value)
    }

    //MARK: - Name
    private func makeName() -> ChangeUserNameVM {
        ChangeUserNameVM(authService: auth, userService: users, userManager: userManager)
    }

    func test_name_button_needsDifferentNonEmptyName() {
        let sut = makeName()
        for (name, enabled) in [("Old Name", false), (" Old Name ", false), ("  ", false), ("New", true)] {
            sut.input.changeUserName.send(name)
            XCTAssertEqual(sut.output.isUpdateButtonEnabled.value, enabled, name)
        }
    }

    func test_name_save_updatesAuthCloudAndLocalUser() async {
        let sut = makeName()
        let log = record(saved: sut.output.saveCompletion, error: sut.output.errorMessage)
        sut.input.changeUserName.send(" New ")

        sut.input.updateButtonTapped.send()
        await waitUntil { !log.calls.isEmpty }

        XCTAssertEqual(log.calls, ["saved"])
        XCTAssertEqual(auth.nameChanges, ["New"])
        XCTAssertEqual(users.nameUpdates, ["New"])
        XCTAssertEqual(userManager.currentUser?.name, "New")
    }

    func test_name_cloudFailure_keepsLocalName() async {
        users.updateError = TestError()
        let sut = makeName()
        let log = record(saved: sut.output.saveCompletion, error: sut.output.errorMessage)
        sut.input.changeUserName.send("New")

        sut.input.updateButtonTapped.send()
        await waitUntil { !log.calls.isEmpty }

        XCTAssertEqual(log.calls, ["error Test error"])
        XCTAssertEqual(userManager.currentUser?.name, "Old Name")
        XCTAssertFalse(sut.output.isLoading.value)
    }

    //MARK: - Password
    func test_password_button_needsEightCharactersWithLetterAndDigit() {
        let sut = ChangePasswordVM(authService: auth)
        sut.input.currentPassword.send("current")
        for (password, enabled) in [("abc1234", false), ("abcdefgh", false), ("12345678", false), ("abcd1234", true)] {
            sut.input.passwordChanged.send(password)
            XCTAssertEqual(sut.output.isUpdateButtonEnabled.value, enabled, password)
        }
    }

    func test_password_button_needsCurrentPassword() {
        let sut = ChangePasswordVM(authService: auth)

        sut.input.passwordChanged.send("abcd1234")

        XCTAssertFalse(sut.output.isUpdateButtonEnabled.value)
    }

    func test_password_button_updatesWhenCurrentPasswordIsTypedLast() {
        let sut = ChangePasswordVM(authService: auth)

        sut.input.passwordChanged.send("abcd1234")
        sut.input.currentPassword.send("current")
        XCTAssertTrue(sut.output.isUpdateButtonEnabled.value)

        sut.input.currentPassword.send("")
        XCTAssertFalse(sut.output.isUpdateButtonEnabled.value)
    }

    func test_password_save_sendsBothPasswords() async {
        let sut = ChangePasswordVM(authService: auth)
        let log = record(saved: sut.output.saveCompletion, error: sut.output.errorMessage)
        sut.input.currentPassword.send("current")
        sut.input.passwordChanged.send("abcd1234")

        sut.input.updateButtonTapped.send()
        await waitUntil { !log.calls.isEmpty }

        XCTAssertEqual(log.calls, ["saved"])
        XCTAssertEqual(auth.passwordChanges, [["current", "abcd1234"]])
    }

    func test_password_failure_showsError() async {
        auth.updateError = TestError()
        let sut = ChangePasswordVM(authService: auth)
        let log = record(saved: sut.output.saveCompletion, error: sut.output.errorMessage)

        sut.input.updateButtonTapped.send()
        await waitUntil { !log.calls.isEmpty }

        XCTAssertEqual(log.calls, ["error Test error"])
        XCTAssertFalse(sut.output.isLoading.value)
    }

    //MARK: - Account menu
    func test_menu_everyItemOpensItsScreen() {
        let sut = EditAccountVM(userManager: userManager)
        var events: [EditAccountEvent] = []
        sut.output.itemsOnTapped.sink { events.append($0) }.store(in: &cancellables)

        sut.input.viewDidLoad.send()
        let sections = sut.output.editAccountData.value
        sections.flatMap(\.1).forEach { sut.input.itemTapped.send($0) }

        XCTAssertEqual(sections.map(\.0), [.main, .deleteAccount])
        XCTAssertEqual(events, [.changeUsername, .changeEmail, .changePassword, .deleteAccount])
    }
}
