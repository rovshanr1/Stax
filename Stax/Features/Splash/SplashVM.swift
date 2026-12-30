//
//  SplashVM.swift
//  Stax
//
//  Created by Rovshan Rasulov on 10.04.26.
//

import Foundation
import Combine

@MainActor
final class SplashVM{
    struct Output{
        let syncCompleted: CurrentValueSubject<Bool, Never>
    }
    
    let output: Output
    
    //Services
    private let firebaseSyncService: FirebaseSyncServiceInterface
    private let syncManager: SyncManagerInterface
    private let dataSeeder: DataSeederProtocol
    private let workoutRepo: DataRepository<Workout>
    private let userDefaults: UserDefaults
    
    private let cloudFetchTimeout: TimeInterval
    
    private var initializationTask: Task<Void, Never>?
    
    init(firebaseSyncService: FirebaseSyncServiceInterface, syncManager: SyncManagerInterface, workoutRepo: DataRepository<Workout>, dataSeeder: DataSeederProtocol, userDefaults: UserDefaults = .standard, cloudFetchTimeout: TimeInterval = 8) {
        self.firebaseSyncService = firebaseSyncService
        self.syncManager = syncManager
        self.workoutRepo = workoutRepo
        self.dataSeeder = dataSeeder
        self.userDefaults = userDefaults
        self.cloudFetchTimeout = cloudFetchTimeout
        
        self.output = .init(syncCompleted: .init(false))
    }
    
    func start() {
        guard initializationTask == nil else { return }
        
        initializationTask = Task{
            await initialize()
        }
    }
    
    private func initialize() async {
        await dataSeeder.seedExercise()
        undoInterruptedEdit()
        cleanAbandonedWorkouts()
        await syncWithCloud()
        output.syncCompleted.send(true)
    }
    
    /// Session changes are saved as they are made, so an edit that was never finished has to be undone
    private func undoInterruptedEdit() {
        guard let data = userDefaults.data(forKey: UserDefaultsKeys.workoutBeforeEditing) else { return }
        
        do {
            let original = try JSONDecoder().decode(WorkoutDomainModel.self, from: data)
            _ = try syncManager.restoreWorkouts([original])
            userDefaults.removeObject(forKey: UserDefaultsKeys.workoutBeforeEditing)
        } catch {
            print("SplashVM: undoing the interrupted edit failed, will retry next launch: \(error)")
        }
    }
    
    private func cleanAbandonedWorkouts() {
        let abandoned = workoutRepo.fetch().filter {
            ($0.name ?? "").isEmpty && $0.duration == 0
        }
        guard !abandoned.isEmpty else { return }
 
        abandoned.forEach { workoutRepo.deleteNow($0) }
 
        do {
            try workoutRepo.saveNow()
            print("SplashVM: \(abandoned.count) abandoned workout(s) cleaned up.")
        } catch {
            workoutRepo.rollback()
            print("SplashVM: cleanup failed: \(error)")
        }
    }
    
    
    //MARK: - FirebaseSync
    private func syncWithCloud() async {
        guard !userDefaults.bool(forKey: UserDefaultsKeys.isSeededFromFirebase) else {
            // Nothing on screen depends on this, so launch does not wait for it
            Task { [syncManager] in await syncManager.uploadPending() }
            return
        }
        
        // Restoring replaces local data, so changes the cloud does not have must go up first
        guard await syncManager.uploadPending() == 0 else { return }
        await restoreFromCloud()
    }
    
    private func restoreFromCloud() async {
        guard let fetched = await fetchCloudDataWithTimeout() else { return }
 
        do {
            let result = try syncManager.restoreWorkouts(fetched.workouts)
            let missingDefinitions = try syncManager.restoreTemplates(fetched.templates) + result.missingExerciseDefinitions
            
            let isComplete = fetched.undecodableCount == 0 && missingDefinitions == 0
            if isComplete {
                userDefaults.set(true, forKey: UserDefaultsKeys.isSeededFromFirebase)
            }
 
            print("SplashVM: restored \(result.restoredWorkouts), skipped \(result.skippedWorkouts), "
                  + "undecodable \(fetched.undecodableCount), missing definitions \(missingDefinitions)")
        } catch {
            print("SplashVM: cloud restore failed, will retry next launch: \(error)")
        }
    }
    
    private func fetchCloudDataWithTimeout() async -> CloudFetchResult? {
        do {
            return try await withTimeout(seconds: cloudFetchTimeout) { [firebaseSyncService] in
                try await firebaseSyncService.fetchInitialDataFromCloud()
            }
        } catch {
            print("SplashVM: cloud fetch failed: \(error.localizedDescription)")
            return nil
        }
    }
    
}
