//
//  MockWorkoutRepository.swift
//  StaxTests
//
//  Created by Rovshan Rasulov on 11.06.26.
//

import Foundation
@testable import Stax
import Combine

final class MockWorkoutRepository: WorkoutRepositoryProtocol{
    let workoutPublisher: CurrentValueSubject<[Stax.WorkoutDomainModel]?, Never>
    
    func fetchWorkoutDetails(by id: String) -> Stax.WorkoutDomainModel? {
        return nil
    }
    
    func finalizeWorkout(id: String, title: String, description: String, stats: Stax.WorkoutStats) async throws -> Stax.WorkoutDomainModel {
        return Stax.WorkoutDomainModel(id: "", name: "", duration: 0, volume: 0, workoutDescription: "", date: Date(), caloriesBurned: 0, sets: 0, workoutExercises: [])
    }
    
    
    
    var isFetchWorkoutCalled = false
    var capturedDeletedWorkoutID: String?
    
    var stubbedWorkoutToReturn: Stax.WorkoutDomainModel?
    
    init(initialWorkouts: [Stax.WorkoutDomainModel] = []) {
        self.workoutPublisher = CurrentValueSubject(initialWorkouts)
    }
    
    
    func fetchWorkouts() {
        isFetchWorkoutCalled = true
    }
    
    func deleteWorkout(by id: String) {
        capturedDeletedWorkoutID = id
    }
    
    func getWorkout(by id: String) -> Stax.WorkoutDomainModel? {
        return stubbedWorkoutToReturn
    }
    
    
}
