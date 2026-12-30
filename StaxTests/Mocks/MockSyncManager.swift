//
//  MockSyncManager.swift
//  StaxTests
//

import Foundation
@testable import Stax

@MainActor
final class MockSyncManager: SyncManagerInterface {
    var restoreResult = SyncRestoreResult(restoredWorkouts: 0, skippedWorkouts: 0, missingExerciseDefinitions: 0)
    var restoreError: Error?
    var uploadError: Error?
    var pendingCount = 0
    var onUploadPending: (() -> Void)?
    var log = CallLog()

    private(set) var restored: [[WorkoutDomainModel]] = []
    private(set) var markedIDs: [String] = []
    private(set) var uploaded: [WorkoutDomainModel] = []

    func restoreWorkouts(_ cloudWorkouts: [WorkoutDomainModel]) throws -> SyncRestoreResult {
        restored.append(cloudWorkouts)
        if let restoreError { throw restoreError }
        return restoreResult
    }

    func markForUpload(workoutID: String) { markedIDs.append(workoutID) }

    func upload(_ workout: WorkoutDomainModel) async throws {
        uploaded.append(workout)
        if let uploadError { throw uploadError }
    }

    func uploadPendingWorkouts() async -> Int {
        log.add("uploadPending")
        onUploadPending?()
        return pendingCount
    }
}
