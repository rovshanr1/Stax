//
//  AuthVMTests.swift
//  StaxTests
//

import XCTest
import Combine
@testable import Stax

@MainActor
final class AuthVMTests: XCTestCase {

    private var auth: MockAuthService!
    private var users: MockUserService!
    private var cancellables = Set<AnyCancellable>()
    private var storedUID: String?

    private let user = UserModel(id: "TEST-UID", name: "Test", email: "a@b.co")

    override func setUp() async throws {
        try await super.setUp()
        auth = MockAuthService()
        users = MockUserService()
        // The view models write to the real keychain, so its value is put back in tearDown
        storedUID = KeychainHelper.shared.read()
        KeychainHelper.shared.delete()
    }

    override func tearDown() async throws {
        KeychainHelper.shared.delete()
        if let storedUID { KeychainHelper.shared.save(storedUID) }
        cancellables.removeAll()
        users = nil
        auth = nil
        try await super.tearDown()
    }

    /// Records everything a view model publishes, in order
    private final class Log { var events: [String] = [] }

    private func record(loading: PassthroughSubject<Bool, Never>,
                        error: PassthroughSubject<String, Never>,
                        success: PassthroughSubject<Bool, Never>) -> Log {
        let log = Log()
        loading.sink { log.events.append("loading \($0)") }.store(in: &cancellables)
        error.sink { log.events.append("error \($0)") }.store(in: &cancellables)
        success.sink { log.events.append("success \($0)") }.store(in: &cancellables)
        return log
    }

    //MARK: - Login
    func test_login_button_needsValidEmailAndPassword() {
        let sut = LoginVM(authService: auth)
        XCTAssertFalse(sut.output.buttonIsEnabled.value)

        sut.input.updateEmail.send("a@b.co")
        sut.input.updatePassword.send("12345")
        XCTAssertFalse(sut.output.buttonIsEnabled.value)

        sut.input.updatePassword.send("123456")
        XCTAssertTrue(sut.output.buttonIsEnabled.value)

        sut.input.updateEmail.send("invalid")
        XCTAssertFalse(sut.output.buttonIsEnabled.value)
    }

    func test_login_success_storesUserID() {
        auth.loginResult = .success(user)
        let sut = LoginVM(authService: auth)
        let log = record(loading: sut.output.isLoading, error: sut.output.errorMessage, success: sut.output.success)
        sut.input.updateEmail.send("a@b.co")
        sut.input.updatePassword.send("123456")

        sut.input.didTapLogin.send()

        XCTAssertEqual(auth.loginCredentials, [["a@b.co", "123456"]])
        XCTAssertEqual(log.events, ["loading true", "loading false", "success true"])
        XCTAssertEqual(KeychainHelper.shared.read(), "TEST-UID")
    }

    func test_login_failure_showsErrorAndStoresNothing() {
        let sut = LoginVM(authService: auth)
        let log = record(loading: sut.output.isLoading, error: sut.output.errorMessage, success: sut.output.success)

        sut.input.didTapLogin.send()

        XCTAssertEqual(log.events, ["loading true", "loading false", "error Test error"])
        XCTAssertNil(KeychainHelper.shared.read())
    }

    //MARK: - Sign up
    private func makeSignUp() -> SignUpVM {
        SignUpVM(authService: auth, userService: users)
    }

    func test_signUp_button_alsoNeedsName() {
        let sut = makeSignUp()
        sut.input.updateEmail.send("a@b.co")
        sut.input.updatePassword.send("123456")
        XCTAssertFalse(sut.output.buttonIsEnabled.value)

        sut.input.updateName.send("Test")
        XCTAssertTrue(sut.output.buttonIsEnabled.value)
    }

    func test_signUp_success_savesProfileAndUserID() {
        auth.registerResult = .success(user)
        let sut = makeSignUp()
        let log = record(loading: sut.output.isLoading, error: sut.output.errorMessage, success: sut.output.success)
        sut.input.updateName.send("Test")
        sut.input.updateEmail.send("a@b.co")
        sut.input.updatePassword.send("123456")

        sut.input.didTapSignUp.send()

        XCTAssertEqual(auth.registerDetails, [["Test", "a@b.co", "123456"]])
        XCTAssertEqual(users.savedUsers, [user])
        XCTAssertEqual(log.events.last, "success true")
        XCTAssertEqual(KeychainHelper.shared.read(), "TEST-UID")
    }

    func test_signUp_registerFailure_doesNotSaveProfile() {
        let sut = makeSignUp()
        let log = record(loading: sut.output.isLoading, error: sut.output.errorMessage, success: sut.output.success)

        sut.input.didTapSignUp.send()

        XCTAssertEqual(log.events, ["loading true", "loading false", "error Test error"])
        XCTAssertTrue(users.savedUsers.isEmpty)
    }

    func test_signUp_profileFailure_reportsErrorAndStoresNothing() {
        auth.registerResult = .success(user)
        users.saveResult = .failure(TestError())
        let sut = makeSignUp()
        let log = record(loading: sut.output.isLoading, error: sut.output.errorMessage, success: sut.output.success)

        sut.input.didTapSignUp.send()

        XCTAssertEqual(log.events.last, "error Test error")
        XCTAssertFalse(log.events.contains("success true"))
        XCTAssertNil(KeychainHelper.shared.read())
    }
}
