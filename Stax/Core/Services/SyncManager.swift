//
//  SyncManager.swift
//  Stax
//
//  Created by Rovshan Rasulov on 10.04.26.
//

import Foundation
import Combine
import CoreData

struct SyncRestoreResult{
    let restoredWorkouts: Int
    let skippedWorkouts: Int
    let missingExerciseDefinitions: Int
}

enum UploadItem: Hashable {
    case workout(String)
    case template(String)
}

enum UploadStatus: Equatable {
    case idle
    case uploading
    case waiting(Int)
}

protocol SyncManagerInterface{
    var uploadStatusPublisher: AnyPublisher<UploadStatus, Never> { get }
    
    func restoreWorkouts(_ cloudWorkouts: [WorkoutDomainModel]) throws -> SyncRestoreResult
    /// Returns how many exercise definitions were not found
    func restoreTemplates(_ cloudTemplates: [WorkoutTemplateDomainModel]) throws -> Int
    
    /// Remembers that the cloud does not have the current version of this item yet
    func markForUpload(_ item: UploadItem)
    func cancelUpload(_ item: UploadItem)
    /// Keeps the workout of the open session out of uploads, because it may still change or be discarded.
    /// Pass nil once it is saved or cancelled.
    func holdUpload(of workoutID: String?)
    /// Tries every waiting item again and returns how many are still waiting
    @discardableResult
    func uploadPending() async -> Int
}

final class SyncManager: SyncManagerInterface{
  
    private var workoutRepo: DataRepository<Workout>
    private let exerciseRepo: DataRepository<WorkoutExercise>
    private let setRepo: DataRepository<WorkoutSet>
    private let exerciseDefRepo: DataRepository<Exercise>
    private let templateRepo: WorkoutTemplateRepositoryProtocol
    private let firebaseSyncService: FirebaseSyncServiceInterface
    private let userDefaults: UserDefaults
    private let uploadTimeout: TimeInterval
    
    //Upload state
    private let uploadStatusSubject = CurrentValueSubject<UploadStatus, Never>(.idle)
    private var uploadTask: Task<Void, Never>?
    private var heldWorkoutID: String?
    /// Grows with every change, so an upload can tell whether it still carries the latest version
    private var revisions: [UploadItem: Int] = [:]
    
    var uploadStatusPublisher: AnyPublisher<UploadStatus, Never> {
        uploadStatusSubject.removeDuplicates().eraseToAnyPublisher()
    }
    
    private var cancellables: Set<AnyCancellable> = []
    
    init(workoutRepo: DataRepository<Workout>,
         exerciseRepo: DataRepository<WorkoutExercise>,
         setRepo: DataRepository<WorkoutSet>,
         exercise: DataRepository<Exercise>,
         templateRepo: WorkoutTemplateRepositoryProtocol,
         firebaseSyncService: FirebaseSyncServiceInterface,
         userDefaults: UserDefaults = .standard,
         uploadTimeout: TimeInterval = 8
    ) {
        
        self.workoutRepo = workoutRepo
        self.exerciseRepo = exerciseRepo
        self.setRepo = setRepo
        self.exerciseDefRepo = exercise
        self.templateRepo = templateRepo
        self.firebaseSyncService = firebaseSyncService
        self.userDefaults = userDefaults
        self.uploadTimeout = uploadTimeout
    }
    
    func restoreWorkouts(_ cloudWorkouts: [WorkoutDomainModel]) throws -> SyncRestoreResult {
           let definitions = Dictionary(
               exerciseDefRepo.fetch().compactMap { definition in
                   definition.id.map { ($0, definition) }
               },
               uniquingKeysWith: { first, _ in first }
           )
    
           var restored = 0
           var skipped = 0
           var missingDefinitions = 0
    
           for cloud in cloudWorkouts {
               guard self.hasValidIDs(cloud) else {
                   skipped += 1
                   print("SyncManager: skipped workout with invalid id: \(cloud.id)")
                   continue
               }
    
               missingDefinitions += apply(cloud, definitions: definitions)
               restored += 1
           }
    
           do {
               try workoutRepo.saveNow()
           } catch {
               workoutRepo.rollback()  
               throw error
           }
    
           return SyncRestoreResult(restoredWorkouts: restored,
                                    skippedWorkouts: skipped,
                                    missingExerciseDefinitions: missingDefinitions)
       }
    
    func restoreTemplates(_ cloudTemplates: [WorkoutTemplateDomainModel]) throws -> Int {
        var missingDefinitions = 0
        
        for cloud in cloudTemplates {
            do {
                try templateRepo.saveTemplate(cloud)
            } catch WorkoutTemplateError.invalidID {
                print("SyncManager: skipped template with invalid id: \(cloud.id)")
                continue
            }
            
            let linked = templateRepo.getTemplate(by: cloud.id)?.exercises.filter { $0.exercise != nil }.count ?? 0
            missingDefinitions += cloud.exercises.filter { $0.exercise != nil }.count - linked
        }
        
        return missingDefinitions
    }
    
    //MARK: - Upload
    private var pendingItems: [UploadItem] {
        pendingIDs(UserDefaultsKeys.workoutsPendingUpload).map(UploadItem.workout)
        + pendingIDs(UserDefaultsKeys.templatesPendingUpload).map(UploadItem.template)
    }
    
    private func pendingIDs(_ key: String) -> [String] {
        userDefaults.stringArray(forKey: key) ?? []
    }
    
    private func setPending(_ isPending: Bool, _ item: UploadItem) {
        let (key, id) = switch item {
        case .workout(let id): (UserDefaultsKeys.workoutsPendingUpload, id)
        case .template(let id): (UserDefaultsKeys.templatesPendingUpload, id)
        }
        
        let others = pendingIDs(key).filter { $0 != id }
        userDefaults.set(isPending ? others + [id] : others, forKey: key)
    }
    
    func markForUpload(_ item: UploadItem) {
        revisions[item, default: 0] += 1
        setPending(true, item)
    }
    
    func cancelUpload(_ item: UploadItem) {
        setPending(false, item)
        publishUploadStatus()
    }
    
    func holdUpload(of workoutID: String?) {
        heldWorkoutID = workoutID
    }
    
    func uploadPending() async -> Int {
        // A call during a running upload joins it. The loop also picks up items marked meanwhile
        let task = uploadTask ?? Task { await uploadAll() }
        uploadTask = task
        await task.value
        
        return pendingItems.count
    }
    
    private func uploadAll() async {
        let heldItem = { [self] in heldWorkoutID.map(UploadItem.workout) }
        var triedRevisions: [UploadItem: Int] = [:]
        
        while let item = pendingItems.first(where: {
            $0 != heldItem() && triedRevisions[$0] != revisions[$0, default: 0]
        }) {
            guard let send = makeUpload(for: item) else {
                // Deleted in the meantime
                setPending(false, item)
                continue
            }
            
            let revision = revisions[item, default: 0]
            triedRevisions[item] = revision
            uploadStatusSubject.send(.uploading)
            
            do {
                try await withTimeout(seconds: uploadTimeout) { [self] in
                    try await send()
                    // Runs even after the timeout: Firestore answers once the connection is back
                    confirmUpload(of: item, revision: revision)
                }
            } catch is TimeoutError {
                print("SyncManager: no answer from the cloud, uploads will be retried later")
                break
            } catch {
                print("SyncManager: upload of \(item) failed: \(error)")
            }
        }
        
        uploadTask = nil
        publishUploadStatus()
    }
    
    /// Reads the item now, so the upload carries the version its revision stands for
    private func makeUpload(for item: UploadItem) -> (() async throws -> Void)? {
        switch item {
        case .workout(let id):
            guard let workout = workoutRepo.fetch(by: id)?.toDomain() else { return nil }
            return { [firebaseSyncService] in try await firebaseSyncService.syncWorkoutToCloud(workout: workout) }
        case .template(let id):
            guard let template = templateRepo.getTemplate(by: id) else { return nil }
            return { [firebaseSyncService] in try await firebaseSyncService.syncTemplateToCloud(template: template) }
        }
    }
    
    private func confirmUpload(of item: UploadItem, revision: Int) {
        guard revisions[item, default: 0] == revision else { return }
        setPending(false, item)
        publishUploadStatus()
    }
    
    private func publishUploadStatus() {
        guard uploadTask == nil else { return }
        let count = pendingItems.count
        uploadStatusSubject.send(count == 0 ? .idle : .waiting(count))
    }
    
    //MARK: - Private methods
    private func hasValidIDs(_ workout: WorkoutDomainModel) -> Bool {
        guard UUID(uuidString: workout.id) != nil else { return false }
        
        return workout.workoutExercises.allSatisfy { exercise in
            UUID(uuidString: exercise.id) != nil
            && exercise.workoutSets.allSatisfy { UUID(uuidString: $0.id) != nil }
        }
    }
    
    private func apply(_ cloud: WorkoutDomainModel, definitions: [UUID: Exercise]) -> Int {
        
        let local = workoutRepo.fetch(by: cloud.id) ?? workoutRepo.create()
        
        if let id = UUID(uuidString: cloud.id) { local.id = id }
        local.name = cloud.name
        local.duration = cloud.duration
        local.volume = cloud.volume
        local.workoutDescription = cloud.workoutDescription
        local.date = cloud.date
        local.calories = cloud.caloriesBurned
        local.sets = cloud.sets
        
        for old in (local.workoutExercises as? Set<WorkoutExercise> ?? []) {
            exerciseRepo.deleteNow(old)
        }
        
        var missing = 0
        
        for cloudExercise in cloud.workoutExercises {
            let localExercise = exerciseRepo.create()
            
            if let id = UUID(uuidString: cloudExercise.id) { localExercise.id = id }
            localExercise.note = cloudExercise.notes
            localExercise.orderIndex = Int16(cloudExercise.orderIndex)
            localExercise.workout = local
            
            if let definitionID = cloudExercise.exercise?.id {
                if let uuid = UUID(uuidString: definitionID), let definition = definitions[uuid] {
                    localExercise.exercise = definition
                } else {
                    missing += 1
                    print("SyncManager: exercise definition not found: \(definitionID)")
                }
            }
            
            for cloudSet in cloudExercise.workoutSets {
                let localSet = setRepo.create()
                
                if let id = UUID(uuidString: cloudSet.id) { localSet.id = id }
                localSet.weight = cloudSet.weight
                localSet.reps = Int16(cloudSet.reps)
                localSet.isCompleted = cloudSet.isCompleted
                localSet.orderIndex = Int16(cloudSet.orderIndex)
                localSet.previous = cloudSet.previous
                localSet.restTime = cloudSet.restTime ?? 0.0
                localSet.workoutExercise = localExercise
            }
        }
        
        return missing
    }
    
}


