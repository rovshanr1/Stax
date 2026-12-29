//
//  MockFirebaseSyncService.swift
//  StaxTests
//

import Foundation
@testable import Stax

@MainActor
final class MockFirebaseSyncService: FirebaseSyncServiceInterface {
    var syncError: Error?
    var fetchResult: Result<CloudFetchResult, Error> = .success(CloudFetchResult(workouts: [], undecodableCount: 0))
    var fetchDelay: TimeInterval = 0
    var onFetch: (() -> Void)?
    var deleteDatabaseError: Error?
    var log = CallLog()

    private(set) var syncedWorkouts: [WorkoutDomainModel] = []
    private(set) var deletedWorkoutIDs: [String] = []
    private(set) var fetchCallCount = 0

    func syncWorkoutToCloud(workout: WorkoutDomainModel) async throws {
        syncedWorkouts.append(workout)
        if let syncError { throw syncError }
    }

    func deleteWorkoutFromCloud(workoutId: String) async throws {
        deletedWorkoutIDs.append(workoutId)
    }

    func fetchInitialWorkoutsFromCloud() async throws -> CloudFetchResult {
        fetchCallCount += 1
        onFetch?()
        if fetchDelay > 0 {
            try await Task.sleep(for: .seconds(fetchDelay))
        }
        return try fetchResult.get()
    }

    func deleteDataBaseFromFirebase() async throws {
        log.add("deleteCloudData")
        if let deleteDatabaseError { throw deleteDatabaseError }
    }
}
