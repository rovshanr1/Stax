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
    var missingTemplateDefinitions = 0
    let uploadStatus = CurrentValueSubject<UploadStatus, Never>(.idle)
    var uploadStatusPublisher: AnyPublisher<UploadStatus, Never> { uploadStatus.eraseToAnyPublisher() }
    var pendingCount = 0
    var onUploadPending: (() -> Void)?
    var log = CallLog()

    private(set) var restoredTemplates: [WorkoutTemplateDomainModel] = []
    private(set) var restored: [[WorkoutDomainModel]] = []
    private(set) var marked: [UploadItem] = []
    private(set) var cancelled: [UploadItem] = []
    private(set) var heldIDs: [String?] = []
    var uploadDelay: TimeInterval = 0

    func restoreWorkouts(_ cloudWorkouts: [WorkoutDomainModel]) throws -> SyncRestoreResult {
        restored.append(cloudWorkouts)
        if let restoreError { throw restoreError }
        return restoreResult
    }

    func restoreTemplates(_ cloudTemplates: [WorkoutTemplateDomainModel]) throws -> Int {
        restoredTemplates.append(contentsOf: cloudTemplates)
        return missingTemplateDefinitions
    }

    func markForUpload(_ item: UploadItem) { marked.append(item) }
    func cancelUpload(_ item: UploadItem) { cancelled.append(item) }
    func holdUpload(of workoutID: String?) { heldIDs.append(workoutID) }

    func uploadPending() async -> Int {
        log.add("uploadPending")
        onUploadPending?()
        if uploadDelay > 0 { try? await Task.sleep(for: .seconds(uploadDelay)) }
        return pendingCount
    }
}
