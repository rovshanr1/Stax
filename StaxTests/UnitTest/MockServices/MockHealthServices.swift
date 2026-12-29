//
//  MockHealthServices.swift
//  StaxTests
//

import Foundation
@testable import Stax

@MainActor
final class MockHealthKitService: HealthKitServiceInterface {
    var isAvailable = true
    var authorizationGranted = true
    var saveError: Error?

    private(set) var authorizationRequestCount = 0
    private(set) var savedDurations: [TimeInterval] = []

    func requestAuthorization() async -> Bool {
        authorizationRequestCount += 1
        return authorizationGranted
    }
    func saveWorkout(duration: TimeInterval, volume: Double, sets: Int, calories: Double, date: Date) async throws {
        savedDurations.append(duration)
        if let saveError { throw saveError }
    }
}

@MainActor
final class MockPreferencesService: AppPreferencesServiceInterface {
    var isHealthKitSyncEnabled = false
}
