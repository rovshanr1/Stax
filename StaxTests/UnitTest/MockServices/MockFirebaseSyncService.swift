//
//  MockFirebaseSyncService.swift
//  StaxTests
//
//  Created by Rovshan Rasulov on 12.06.26.
//

import Foundation
@testable import Stax
import Combine


final class MockFirebaseSyncService: FirebaseSyncServiceInterface{
    func syncWorkoutToCloud(workout: Stax.WorkoutDomainModel) async throws {
        
    }
    
    func deleteWorkoutFromCloud(workoutId: String) async throws {
        
    }
    
    func fetchInitialWorkoutsFromCloud() async throws -> [Stax.WorkoutDomainModel] {
        return []
    }
    
    func deleteDataBaseFromFirebase() async throws {
        
    }
}
 
