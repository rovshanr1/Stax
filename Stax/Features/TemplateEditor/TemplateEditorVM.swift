//
//  TemplateEditorVM.swift
//  Stax
//

import Foundation
import Combine

final class TemplateEditorVM {
    //MARK: - I/O Structs
    struct Input{
        let changeName: PassthroughSubject<String, Never>
        let addExercise: PassthroughSubject<ExerciseDomainModel, Never>
        let changeSetCount: PassthroughSubject<(id: String, count: Int), Never>
        let changeRestTime: PassthroughSubject<(id: String, duration: Double), Never>
        /// Moves the exercise by the offset: -1 is one up, 1 is one down
        let moveExercise: PassthroughSubject<(id: String, offset: Int), Never>
        let removeExercise: PassthroughSubject<String, Never>
        let didTapSave: PassthroughSubject<Void, Never>
        let didTapCancel: PassthroughSubject<Void, Never>
    }
    
    struct Output{
        let title: String
        let initialName: String
        let exercises: CurrentValueSubject<[TemplateEditorPresentationItem], Never>
        let canSave: CurrentValueSubject<Bool, Never>
        let confirmDiscardEvent: PassthroughSubject<Void, Never>
        let closeEvent: PassthroughSubject<Void, Never>
        let errorMessage: PassthroughSubject<String, Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    private let original: WorkoutTemplateDomainModel
    private var draft: WorkoutTemplateDomainModel {
        didSet { publishDraft() }
    }
    
    //MARK: - Dependencies
    private let templateRepo: WorkoutTemplateRepositoryProtocol
    private let syncManager: SyncManagerInterface
    
    private var cancellables: Set<AnyCancellable> = []
    
    init(template: WorkoutTemplateDomainModel,
         templateRepo: WorkoutTemplateRepositoryProtocol,
         syncManager: SyncManagerInterface) {
        self.original = template
        self.draft = template
        self.templateRepo = templateRepo
        self.syncManager = syncManager
        
        let isStored = templateRepo.getTemplate(by: template.id) != nil
        
        self.input = .init(changeName: .init(),
                           addExercise: .init(),
                           changeSetCount: .init(),
                           changeRestTime: .init(),
                           moveExercise: .init(),
                           removeExercise: .init(),
                           didTapSave: .init(),
                           didTapCancel: .init())
        self.output = .init(title: isStored ? "Edit Template" : "New Template",
                            initialName: template.name,
                            exercises: .init([]),
                            canSave: .init(false),
                            confirmDiscardEvent: .init(),
                            closeEvent: .init(),
                            errorMessage: .init())
        
        transform()
        publishDraft()
    }
    
    //MARK: - Transform Method
    private func transform() {
        input.changeName
            .sink { [weak self] name in
                self?.draft.name = name
            }
            .store(in: &cancellables)
        
        input.addExercise
            .sink { [weak self] exercise in
                self?.draft.exercises.append(TemplateExerciseDomainModel(id: UUID().uuidString,
                                                                         orderIndex: 0,
                                                                         setCount: 3,
                                                                         restTime: 0,
                                                                         exercise: exercise))
            }
            .store(in: &cancellables)
        
        input.changeSetCount
            .sink { [weak self] id, count in
                guard let self, let index = index(of: id) else { return }
                draft.exercises[index].setCount = Int16(clamping: max(count, 1))
            }
            .store(in: &cancellables)
        
        input.changeRestTime
            .sink { [weak self] id, duration in
                guard let self, let index = index(of: id) else { return }
                draft.exercises[index].restTime = duration
            }
            .store(in: &cancellables)
        
        input.moveExercise
            .sink { [weak self] id, offset in
                guard let self, let index = index(of: id),
                      draft.exercises.indices.contains(index + offset) else { return }
                draft.exercises.swapAt(index, index + offset)
            }
            .store(in: &cancellables)
        
        input.removeExercise
            .sink { [weak self] id in
                self?.draft.exercises.removeAll { $0.id == id }
            }
            .store(in: &cancellables)
        
        input.didTapSave
            .sink { [weak self] in
                self?.save()
            }
            .store(in: &cancellables)
        
        input.didTapCancel
            .sink { [weak self] in
                guard let self else { return }
                draft == original ? output.closeEvent.send() : output.confirmDiscardEvent.send()
            }
            .store(in: &cancellables)
    }
    
    //MARK: - Helpers
    private var trimmedName: String {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func index(of id: String) -> Int? {
        draft.exercises.firstIndex { $0.id == id }
    }
    
    private func publishDraft() {
        output.exercises.send(draft.exercises.enumerated().map { index, exercise in
            let image = exercise.exercise?.exerciseImage ?? ""
            
            return TemplateEditorPresentationItem(
                id: exercise.id,
                exerciseName: exercise.exercise?.name ?? "Unknown Exercise",
                imageURL: image.isEmpty ? nil : image,
                setCount: Int(exercise.setCount),
                restTime: exercise.restTime,
                isFirst: index == 0,
                isLast: index == draft.exercises.count - 1)
        })
        output.canSave.send(!trimmedName.isEmpty && !draft.exercises.isEmpty)
    }
    
    private func save() {
        guard output.canSave.value else { return }
        
        var template = draft
        template.name = trimmedName
        for index in template.exercises.indices {
            template.exercises[index].orderIndex = Int16(index)
        }
        
        do {
            try templateRepo.saveTemplate(template)
        } catch {
            output.errorMessage.send(error.localizedDescription)
            return
        }
        
        syncManager.markForUpload(.template(template.id))
        Task { [syncManager] in await syncManager.uploadPending() }
        
        output.closeEvent.send()
    }
}
