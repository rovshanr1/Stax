//
//  WorkoutVM.swift
//  Stax
//
//  Created by Rovshan Rasulov on 01.12.25.
//

import Foundation
import Combine

final class WorkoutViewModel {
    //MARK: - I/O Structs
    struct Input{
        let viewDidLoad: PassthroughSubject<Void, Never>
    }
    
    struct Output{
        let templates: CurrentValueSubject<[TemplatePresentationItem]?, Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    private let templateRepo: WorkoutTemplateRepositoryProtocol
    private var cancellables = Set<AnyCancellable>()
    
    init(templateRepo: WorkoutTemplateRepositoryProtocol) {
        self.templateRepo = templateRepo
        
        self.input = .init(viewDidLoad: .init())
        self.output = .init(templates: .init(nil))
        
        transform()
    }
    
    //MARK: - Transform Method
    private func transform() {
        input.viewDidLoad
            .sink { [weak self] in
                self?.templateRepo.fetchTemplates()
            }
            .store(in: &cancellables)
        
        templateRepo.templatePublisher
            .compactMap { $0 }
            .map { templates in
                templates.map { template in
                    TemplatePresentationItem(
                        id: template.id,
                        name: template.name,
                        exerciseNames: template.exercises.map { $0.exercise?.name ?? "Unknown Exercise" }.joined(separator: ", "),
                        countsText: template.countsText
                    )
                }
            }
            .sink { [weak self] items in
                self?.output.templates.send(items)
            }
            .store(in: &cancellables)
    }
}
