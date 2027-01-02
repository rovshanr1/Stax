//
//  MockFirebaseSyncService.swift
//  StaxTests
//

import Foundation
@testable import Stax

@MainActor
final class MockFirebaseSyncService: FirebaseSyncServiceInterface {
    var syncError: Error?
    var failingWorkoutIDs: Set<String> = []
    var syncDelay: TimeInterval = 0
    var fetchResult: Result<CloudFetchResult, Error> = .success(CloudFetchResult(workouts: [], routines: [], undecodableCount: 0))
    var fetchDelay: TimeInterval = 0
    var onFetch: (() -> Void)?
    var deleteDatabaseError: Error?
    var log = CallLog()

    private(set) var syncedWorkouts: [WorkoutDomainModel] = []
    private(set) var deletedWorkoutIDs: [String] = []
    private(set) var syncedRoutines: [RoutineDomainModel] = []
    private(set) var deletedRoutineIDs: [String] = []
    private(set) var fetchCallCount = 0

    func syncWorkoutToCloud(workout: WorkoutDomainModel) async throws {
        syncedWorkouts.append(workout)
        if syncDelay > 0 {
            try await Task.sleep(for: .seconds(syncDelay))
        }
        if let syncError { throw syncError }
        if failingWorkoutIDs.contains(workout.id) { throw TestError() }
    }

    func syncRoutineToCloud(routine: RoutineDomainModel) async throws {
        syncedRoutines.append(routine)
        if let syncError { throw syncError }
    }

    func deleteRoutineFromCloud(routineId: String) async throws {
        deletedRoutineIDs.append(routineId)
    }

    func deleteWorkoutFromCloud(workoutId: String) async throws {
        deletedWorkoutIDs.append(workoutId)
    }

    func fetchInitialDataFromCloud() async throws -> CloudFetchResult {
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
