//
//  WorkoutTemplateRepository.swift
//  Stax
//

import Foundation
import CoreData
import Combine

enum WorkoutTemplateError: Error {
    case invalidID
}

protocol WorkoutTemplateRepositoryProtocol{
    /// Newest first. It is nil until the first fetch
    var templatePublisher: CurrentValueSubject<[WorkoutTemplateDomainModel]?, Never> { get }
    func fetchTemplates()
    func getTemplate(by id: String) -> WorkoutTemplateDomainModel?
    /// Creates the template, or replaces the one with the same ID
    func saveTemplate(_ template: WorkoutTemplateDomainModel) throws
    func deleteTemplate(by id: String) throws
}

final class WorkoutTemplateRepository: NSObject, WorkoutTemplateRepositoryProtocol {
    
    let templatePublisher = CurrentValueSubject<[WorkoutTemplateDomainModel]?, Never>(nil)
    
    private let templateRepo: DataRepository<WorkoutTemplate>
    private let templateExerciseRepo: DataRepository<TemplateExercise>
    private let exerciseDefRepo: DataRepository<Exercise>
    private let frc: NSFetchedResultsController<WorkoutTemplate>
    
    init(templateRepo: DataRepository<WorkoutTemplate>,
         templateExerciseRepo: DataRepository<TemplateExercise>,
         exerciseDefRepo: DataRepository<Exercise>) {
        self.templateRepo = templateRepo
        self.templateExerciseRepo = templateExerciseRepo
        self.exerciseDefRepo = exerciseDefRepo
        self.frc = templateRepo.makeFetchResultsController(
            sortDescriptors: [NSSortDescriptor(key: "createdAt", ascending: false)]
        )
        super.init()
        frc.delegate = self
    }
    
    func fetchTemplates() {
        try? frc.performFetch()
        sendCurrentTemplatesToPublisher()
    }
    
    func getTemplate(by id: String) -> WorkoutTemplateDomainModel? {
        templateRepo.fetch(by: id)?.toDomain()
    }
    
    func saveTemplate(_ template: WorkoutTemplateDomainModel) throws {
        guard let templateID = UUID(uuidString: template.id),
              template.exercises.allSatisfy({ UUID(uuidString: $0.id) != nil }) else {
            throw WorkoutTemplateError.invalidID
        }
        
        let stored = templateRepo.fetch(by: template.id) ?? templateRepo.create()
        stored.id = templateID
        stored.name = template.name
        stored.createdAt = template.createdAt
        
        for case let old as TemplateExercise in stored.templateExercises ?? [] {
            templateExerciseRepo.deleteNow(old)
        }
        
        for exercise in template.exercises {
            let storedExercise = templateExerciseRepo.create()
            storedExercise.id = UUID(uuidString: exercise.id)
            storedExercise.orderIndex = exercise.orderIndex
            storedExercise.setCount = exercise.setCount
            storedExercise.restTime = exercise.restTime
            storedExercise.exercise = exercise.exercise.flatMap { exerciseDefRepo.fetch(by: $0.id) }
            storedExercise.template = stored
        }
        
        try saveOrRollback()
    }
    
    func deleteTemplate(by id: String) throws {
        guard let template = templateRepo.fetch(by: id) else { return }
        templateRepo.deleteNow(template)
        try saveOrRollback()
    }
    
    //MARK: - Helpers
    private func saveOrRollback() throws {
        do {
            try templateRepo.saveNow()
        } catch {
            templateRepo.rollback()
            throw error
        }
    }
    
    private func sendCurrentTemplatesToPublisher() {
        templatePublisher.send(frc.fetchedObjects?.map { $0.toDomain() } ?? [])
    }
}

extension WorkoutTemplateRepository: NSFetchedResultsControllerDelegate {
    func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        sendCurrentTemplatesToPublisher()
    }
}
