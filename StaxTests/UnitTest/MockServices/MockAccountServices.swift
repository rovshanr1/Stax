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

    private(set) var loginCredentials: [[String]] = []
    private(set) var registerDetails: [[String]] = []

    func register(name: String, email: String, password: String, profileImage: String?, completion: @escaping (Result<UserModel, Error>) -> Void) {
        registerDetails.append([name, email, password])
        completion(registerResult)
    }
    func login(email: String, password: String, profileImage: String?, completion: @escaping (Result<UserModel, Error>) -> Void) {
        loginCredentials.append([email, password])
        completion(loginResult)
    }
    func signOut(completion: @escaping (Result<Void, Error>) -> Void) { completion(.success(())) }

    func changePassword(currentPassword: String, newPassword: String) async throws {}
    func changeEmail(email: String) async throws {}
    func changeUserName(newName: String) async throws {}
    func reauthenticateUser(currentPassword: String) async throws {}
    func deleteAccount() async throws {}
}

@MainActor
final class MockUserService: UserServiceProtocol {
    var saveResult: Result<Void, Error> = .success(())
    private(set) var savedUsers: [UserModel] = []

    func saveUser(user: UserModel, completion: @escaping (Result<Void, Error>) -> Void) {
        savedUsers.append(user)
        completion(saveResult)
    }
    func getUser(completion: @escaping (Result<UserModel, Error>) -> Void) { completion(.failure(TestError())) }
    func updateUserProfile(name: String, bio: String, imageURL: String?) async throws {}
    func updateEmail(email: String) async throws {}
    func updateUserName(name: String) async throws {}
}
