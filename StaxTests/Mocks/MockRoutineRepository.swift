//
//  MockRoutineRepository.swift
//  StaxTests
//

import Foundation
import Combine
@testable import Stax

@MainActor
final class MockRoutineRepository: RoutineRepositoryProtocol {
    let routinePublisher = CurrentValueSubject<[RoutineDomainModel]?, Never>(nil)
    var stored: [RoutineDomainModel] = []
    var saveError: Error?
    var deleteError: Error?

    func fetchRoutines() { routinePublisher.send(stored) }

    func getRoutine(by id: String) -> RoutineDomainModel? { stored.first { $0.id == id } }

    func saveRoutine(_ routine: RoutineDomainModel) throws {
        if let saveError { throw saveError }
        stored.removeAll { $0.id == routine.id }
        stored.append(routine)
        fetchRoutines()
    }

    func deleteRoutine(by id: String) throws {
        if let deleteError { throw deleteError }
        stored.removeAll { $0.id == id }
        fetchRoutines()
    }
}
