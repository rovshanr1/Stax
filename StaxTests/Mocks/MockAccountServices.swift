//
//  MockAccountServices.swift
//  StaxTests
//

import Foundation
@testable import Stax

@MainActor
final class MockAuthService: AuthServiceProtocol {
    var loginResult: Result<UserModel, Error> = .failure(TestError())
    var registerResult: Result<UserModel, Error> = .failure(TestError())
    var signOutResult: Result<Void, Error> = .success(())
    var reauthenticateError: Error?
    var updateError: Error?
    var log = CallLog()

    private(set) var loginCredentials: [[String]] = []
    private(set) var registerDetails: [[String]] = []
    private(set) var passwordChanges: [[String]] = []
    private(set) var emailChanges: [String] = []
    private(set) var nameChanges: [String] = []
    private(set) var passwordResets: [String] = []
    private(set) var reauthenticationPasswords: [String] = []

    func register(name: String, email: String, password: String, profileImage: String?, completion: @escaping (Result<UserModel, Error>) -> Void) {
        registerDetails.append([name, email, password])
        completion(registerResult)
    }
    func login(email: String, password: String, profileImage: String?, completion: @escaping (Result<UserModel, Error>) -> Void) {
        loginCredentials.append([email, password])
        completion(loginResult)
    }
    func signOut(completion: @escaping (Result<Void, Error>) -> Void) {
        log.add("signOut")
        completion(signOutResult)
    }

    func changePassword(currentPassword: String, newPassword: String) async throws {
        passwordChanges.append([currentPassword, newPassword])
        if let updateError { throw updateError }
    }
    func changeEmail(email: String) async throws {
        emailChanges.append(email)
        if let updateError { throw updateError }
    }
    func sendPasswordReset(email: String) async throws {
        passwordResets.append(email)
        if let updateError { throw updateError }
    }
    func changeUserName(newName: String) async throws {
        nameChanges.append(newName)
        if let updateError { throw updateError }
    }
    func reauthenticateUser(currentPassword: String) async throws {
        log.add("reauthenticate")
        reauthenticationPasswords.append(currentPassword)
        if let reauthenticateError { throw reauthenticateError }
    }
    func deleteAccount() async throws { log.add("deleteAccount") }
}

@MainActor
final class MockUserService: UserServiceProtocol {
    var saveResult: Result<Void, Error> = .success(())
    var getUserResult: Result<UserModel, Error> = .failure(TestError())
    var updateError: Error?

    private(set) var savedUsers: [UserModel] = []
    private(set) var profileUpdates: [[String?]] = []
    private(set) var nameUpdates: [String] = []

    func saveUser(user: UserModel, completion: @escaping (Result<Void, Error>) -> Void) {
        savedUsers.append(user)
        completion(saveResult)
    }
    func getUser(completion: @escaping (Result<UserModel, Error>) -> Void) { completion(getUserResult) }

    func updateUserProfile(name: String, bio: String, imageURL: String?) async throws {
        profileUpdates.append([name, bio, imageURL])
        if let updateError { throw updateError }
    }
    func updateUserName(name: String) async throws {
        nameUpdates.append(name)
        if let updateError { throw updateError }
    }
}

@MainActor
final class MockUserDataWipeService: UserDataWipeServiceProtocol {
    var wipeError: Error?
    var log = CallLog()
    private(set) var pending = false

    func setDeletionPending(_ pending: Bool) { self.pending = pending }
    func isDeletionPending() -> Bool { pending }
    func wipeAllLocalData() async throws {
        log.add("wipeLocal")
        if let wipeError { throw wipeError }
    }
}

@MainActor
final class MockImageKitService: ImageKitServiceProtocol {
    var uploadResult: Result<String, Error> = .success("https://example.com/new.jpg")
    private(set) var uploads: [Data] = []

    func fetchAuthenticationParameters(completion: @escaping (Result<ImageKitAuthResponse, Error>) -> Void) {
        completion(.failure(TestError()))
    }
    func uploadProfileImage(image: Data, completion: @escaping (Result<String, Error>) -> Void) {
        uploads.append(image)
        completion(uploadResult)
    }
}
