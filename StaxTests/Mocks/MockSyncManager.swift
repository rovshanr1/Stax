//
//  MockSyncManager.swift
//  StaxTests
//

import Foundation
import Combine
@testable import Stax

@MainActor
final class MockSyncManager: SyncManagerInterface {
    var restoreResult = SyncRestoreResult(restoredWorkouts: 0, skippedWorkouts: 0, missingExerciseDefinitions: 0)
    var restoreError: Error?
    let uploadStatus = CurrentValueSubject<UploadStatus, Never>(.idle)
    var uploadStatusPublisher: AnyPublisher<UploadStatus, Never> { uploadStatus.eraseToAnyPublisher() }
    var pendingCount = 0
    var onUploadPending: (() -> Void)?
    var log = CallLog()

    private(set) var restored: [[WorkoutDomainModel]] = []
    private(set) var markedIDs: [String] = []
    private(set) var cancelledIDs: [String] = []
    private(set) var heldIDs: [String?] = []
    var uploadDelay: TimeInterval = 0

    func restoreWorkouts(_ cloudWorkouts: [WorkoutDomainModel]) throws -> SyncRestoreResult {
        restored.append(cloudWorkouts)
        if let restoreError { throw restoreError }
        return restoreResult
    }

    func markForUpload(workoutID: String) { markedIDs.append(workoutID) }

    func cancelUpload(workoutID: String) { cancelledIDs.append(workoutID) }
    func holdUpload(of workoutID: String?) { heldIDs.append(workoutID) }

    func uploadPendingWorkouts() async -> Int {
        log.add("uploadPending")
        onUploadPending?()
        if uploadDelay > 0 { try? await Task.sleep(for: .seconds(uploadDelay)) }
        return pendingCount
    }
}
