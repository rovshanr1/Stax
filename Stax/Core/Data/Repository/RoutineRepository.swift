//
//  RoutineRepository.swift
//  Stax
//

import Foundation
import CoreData
import Combine

enum RoutineError: Error {
    case invalidID
}

protocol RoutineRepositoryProtocol{
    /// Newest first. It is nil until the first fetch
    var routinePublisher: CurrentValueSubject<[RoutineDomainModel]?, Never> { get }
    func fetchRoutines()
    func getRoutine(by id: String) -> RoutineDomainModel?
    /// Creates the routine, or replaces the one with the same ID
    func saveRoutine(_ routine: RoutineDomainModel) throws
    func deleteRoutine(by id: String) throws
}

final class RoutineRepository: NSObject, RoutineRepositoryProtocol {
    
    let routinePublisher = CurrentValueSubject<[RoutineDomainModel]?, Never>(nil)
    
    private let routineRepo: DataRepository<Routine>
    private let routineExerciseRepo: DataRepository<RoutineExercise>
    private let exerciseDefRepo: DataRepository<Exercise>
    private let frc: NSFetchedResultsController<Routine>
    
    init(routineRepo: DataRepository<Routine>,
         routineExerciseRepo: DataRepository<RoutineExercise>,
         exerciseDefRepo: DataRepository<Exercise>) {
        self.routineRepo = routineRepo
        self.routineExerciseRepo = routineExerciseRepo
        self.exerciseDefRepo = exerciseDefRepo
        self.frc = routineRepo.makeFetchResultsController(
            sortDescriptors: [NSSortDescriptor(key: "createdAt", ascending: false)]
        )
        super.init()
        frc.delegate = self
    }
    
    func fetchRoutines() {
        try? frc.performFetch()
        sendCurrentRoutinesToPublisher()
    }
    
    func getRoutine(by id: String) -> RoutineDomainModel? {
        routineRepo.fetch(by: id)?.toDomain()
    }
    
    func saveRoutine(_ routine: RoutineDomainModel) throws {
        guard let routineID = UUID(uuidString: routine.id),
              routine.exercises.allSatisfy({ UUID(uuidString: $0.id) != nil }) else {
            throw RoutineError.invalidID
        }
        
        let stored = routineRepo.fetch(by: routine.id) ?? routineRepo.create()
        stored.id = routineID
        stored.name = routine.name
        stored.createdAt = routine.createdAt
        
        for case let old as RoutineExercise in stored.routineExercises ?? [] {
            routineExerciseRepo.deleteNow(old)
        }
        
        for exercise in routine.exercises {
            let storedExercise = routineExerciseRepo.create()
            storedExercise.id = UUID(uuidString: exercise.id)
            storedExercise.orderIndex = exercise.orderIndex
            storedExercise.setCount = exercise.setCount
            storedExercise.restTime = exercise.restTime
            storedExercise.exercise = exercise.exercise.flatMap { exerciseDefRepo.fetch(by: $0.id) }
            storedExercise.routine = stored
        }
        
        try saveOrRollback()
    }
    
    func deleteRoutine(by id: String) throws {
        guard let routine = routineRepo.fetch(by: id) else { return }
        routineRepo.deleteNow(routine)
        try saveOrRollback()
    }
    
    //MARK: - Helpers
    private func saveOrRollback() throws {
        do {
            try routineRepo.saveNow()
        } catch {
            routineRepo.rollback()
            throw error
        }
    }
    
    private func sendCurrentRoutinesToPublisher() {
        routinePublisher.send(frc.fetchedObjects?.map { $0.toDomain() } ?? [])
    }
}

extension RoutineRepository: NSFetchedResultsControllerDelegate {
    func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        sendCurrentRoutinesToPublisher()
    }
}
