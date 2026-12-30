//
//  RoutineDetailVM.swift
//  Stax
//

import Foundation
import Combine

final class RoutineDetailVM {
    //MARK: - I/O Structs
    struct Input{
        let didTapStart: PassthroughSubject<Void, Never>
        let didTapEdit: PassthroughSubject<Void, Never>
        let deleteRoutine: PassthroughSubject<Void, Never>
    }
    
    struct Output{
        let title: CurrentValueSubject<String, Never>
        let countsText: CurrentValueSubject<String, Never>
        let exercises: CurrentValueSubject<[RoutineExercisePresentationItem], Never>
        let startWorkoutEvent: PassthroughSubject<RoutineDomainModel, Never>
        let editRoutineEvent: PassthroughSubject<RoutineDomainModel, Never>
        let routineDeletedEvent: PassthroughSubject<Void, Never>
        let errorMessage: PassthroughSubject<String, Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    //MARK: - Dependencies
    private let routineID: String
    private let routineRepo: RoutineRepositoryProtocol
    private let syncManager: SyncManagerInterface
    private let syncService: FirebaseSyncServiceInterface
    
    private var cancellables: Set<AnyCancellable> = []
    
    init(routineID: String,
         routineRepo: RoutineRepositoryProtocol,
         syncManager: SyncManagerInterface,
         syncService: FirebaseSyncServiceInterface) {
        self.routineID = routineID
        self.routineRepo = routineRepo
        self.syncManager = syncManager
        self.syncService = syncService
        
        self.input = .init(didTapStart: .init(), didTapEdit: .init(), deleteRoutine: .init())
        self.output = .init(title: .init(""),
                            countsText: .init(""),
                            exercises: .init([]),
                            startWorkoutEvent: .init(),
                            editRoutineEvent: .init(),
                            routineDeletedEvent: .init(),
                            errorMessage: .init())
        
        transform()
    }
    
    //MARK: - Transform Method
    private func transform() {
        routineRepo.routinePublisher
            .compactMap { [routineID] routines in routines?.first { $0.id == routineID } }
            .sink { [weak self] routine in
                self?.show(routine)
            }
            .store(in: &cancellables)
        
        input.didTapStart
            .sink { [weak self] in
                guard let self, let routine = routineRepo.getRoutine(by: routineID) else { return }
                output.startWorkoutEvent.send(routine)
            }
            .store(in: &cancellables)
        
        input.didTapEdit
            .sink { [weak self] in
                guard let self, let routine = routineRepo.getRoutine(by: routineID) else { return }
                output.editRoutineEvent.send(routine)
            }
            .store(in: &cancellables)
        
        input.deleteRoutine
            .sink { [weak self] in
                self?.deleteRoutine()
            }
            .store(in: &cancellables)
    }
    
    private func show(_ routine: RoutineDomainModel) {
        output.title.send(routine.name)
        output.countsText.send(routine.countsText)
        output.exercises.send(routine.exercises.map { exercise in
            let image = exercise.exercise?.exerciseImage ?? ""
            
            return RoutineExercisePresentationItem(
                id: exercise.id,
                exerciseName: exercise.exercise?.name ?? "Unknown Exercise",
                imageURL: image.isEmpty ? nil : image,
                setsText: exercise.setCount == 1 ? "1 set" : "\(exercise.setCount) sets",
                restText: exercise.restTime > 0 ? "Rest \(exercise.restTime.formatDuration())" : nil)
        })
    }
    
    private func deleteRoutine() {
        do {
            try routineRepo.deleteRoutine(by: routineID)
        } catch {
            output.errorMessage.send(error.localizedDescription)
            return
        }
        
        syncManager.cancelUpload(.routine(routineID))
        
        // The screen closes now, so the task must not depend on this view model
        Task { [syncService, routineID] in
            do {
                try await syncService.deleteRoutineFromCloud(routineId: routineID)
            } catch {
                print("RoutineDetailVM: cloud delete failed: \(error)")
            }
        }
        
        output.routineDeletedEvent.send()
    }
}
