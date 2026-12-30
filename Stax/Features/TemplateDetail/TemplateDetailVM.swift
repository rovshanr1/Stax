//
//  TemplateDetailVM.swift
//  Stax
//

import Foundation
import Combine

final class TemplateDetailVM {
    //MARK: - I/O Structs
    struct Input{
        let didTapStart: PassthroughSubject<Void, Never>
        let didTapEdit: PassthroughSubject<Void, Never>
        let deleteTemplate: PassthroughSubject<Void, Never>
    }
    
    struct Output{
        let title: CurrentValueSubject<String, Never>
        let countsText: CurrentValueSubject<String, Never>
        let exercises: CurrentValueSubject<[TemplateExercisePresentationItem], Never>
        let startWorkoutEvent: PassthroughSubject<WorkoutTemplateDomainModel, Never>
        let editTemplateEvent: PassthroughSubject<WorkoutTemplateDomainModel, Never>
        let templateDeletedEvent: PassthroughSubject<Void, Never>
        let errorMessage: PassthroughSubject<String, Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    //MARK: - Dependencies
    private let templateID: String
    private let templateRepo: WorkoutTemplateRepositoryProtocol
    private let syncManager: SyncManagerInterface
    private let syncService: FirebaseSyncServiceInterface
    
    private var cancellables: Set<AnyCancellable> = []
    
    init(templateID: String,
         templateRepo: WorkoutTemplateRepositoryProtocol,
         syncManager: SyncManagerInterface,
         syncService: FirebaseSyncServiceInterface) {
        self.templateID = templateID
        self.templateRepo = templateRepo
        self.syncManager = syncManager
        self.syncService = syncService
        
        self.input = .init(didTapStart: .init(), didTapEdit: .init(), deleteTemplate: .init())
        self.output = .init(title: .init(""),
                            countsText: .init(""),
                            exercises: .init([]),
                            startWorkoutEvent: .init(),
                            editTemplateEvent: .init(),
                            templateDeletedEvent: .init(),
                            errorMessage: .init())
        
        transform()
    }
    
    //MARK: - Transform Method
    private func transform() {
        templateRepo.templatePublisher
            .compactMap { [templateID] templates in templates?.first { $0.id == templateID } }
            .sink { [weak self] template in
                self?.show(template)
            }
            .store(in: &cancellables)
        
        input.didTapStart
            .sink { [weak self] in
                guard let self, let template = templateRepo.getTemplate(by: templateID) else { return }
                output.startWorkoutEvent.send(template)
            }
            .store(in: &cancellables)
        
        input.didTapEdit
            .sink { [weak self] in
                guard let self, let template = templateRepo.getTemplate(by: templateID) else { return }
                output.editTemplateEvent.send(template)
            }
            .store(in: &cancellables)
        
        input.deleteTemplate
            .sink { [weak self] in
                self?.deleteTemplate()
            }
            .store(in: &cancellables)
    }
    
    private func show(_ template: WorkoutTemplateDomainModel) {
        output.title.send(template.name)
        output.countsText.send(template.countsText)
        output.exercises.send(template.exercises.map { exercise in
            let image = exercise.exercise?.exerciseImage ?? ""
            
            return TemplateExercisePresentationItem(
                id: exercise.id,
                exerciseName: exercise.exercise?.name ?? "Unknown Exercise",
                imageURL: image.isEmpty ? nil : image,
                setsText: exercise.setCount == 1 ? "1 set" : "\(exercise.setCount) sets",
                restText: exercise.restTime > 0 ? "Rest \(exercise.restTime.formatDuration())" : nil)
        })
    }
    
    private func deleteTemplate() {
        do {
            try templateRepo.deleteTemplate(by: templateID)
        } catch {
            output.errorMessage.send(error.localizedDescription)
            return
        }
        
        syncManager.cancelUpload(.template(templateID))
        
        // The screen closes now, so the task must not depend on this view model
        Task { [syncService, templateID] in
            do {
                try await syncService.deleteTemplateFromCloud(templateId: templateID)
            } catch {
                print("TemplateDetailVM: cloud delete failed: \(error)")
            }
        }
        
        output.templateDeletedEvent.send()
    }
}
