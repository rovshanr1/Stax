//
//  MockWorkoutRepository.swift
//  StaxTests
//

import Foundation
import Combine
@testable import Stax

@MainActor
final class MockWorkoutRepository: WorkoutRepositoryProtocol {
    struct FinalizeCall {
        let id: String
        let title: String
        let description: String
    }

    let workoutPublisher: CurrentValueSubject<[WorkoutDomainModel]?, Never>

    var stubbedWorkoutToReturn: WorkoutDomainModel?
    var stubbedWorkoutDetails: WorkoutDomainModel?
    var finalizeError: Error?

    private(set) var isFetchWorkoutCalled = false
    private(set) var capturedDeletedWorkoutID: String?
    private(set) var finalizeCalls: [FinalizeCall] = []

    init(initialWorkouts: [WorkoutDomainModel] = []) {
        self.workoutPublisher = CurrentValueSubject(initialWorkouts)
    }

    func fetchWorkouts() {
        isFetchWorkoutCalled = true
    }

    func deleteWorkout(by id: String) {
        capturedDeletedWorkoutID = id
    }

    func getWorkout(by id: String) -> WorkoutDomainModel? {
        stubbedWorkoutToReturn
    }

    func fetchWorkoutDetails(by id: String) -> WorkoutDomainModel? {
        stubbedWorkoutDetails
    }

    func finalizeWorkout(id: String, title: String, description: String, stats: WorkoutStats) async throws -> WorkoutDomainModel {
        finalizeCalls.append(FinalizeCall(id: id, title: title, description: description))
        if let finalizeError { throw finalizeError }
        return Fixture.workout(id: id, name: title, duration: stats.duration,
                               volume: stats.volume, description: description)
    }
}
