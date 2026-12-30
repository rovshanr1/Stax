//
//  MockWorkoutTemplateRepository.swift
//  StaxTests
//

import Foundation
import Combine
@testable import Stax

@MainActor
final class MockWorkoutTemplateRepository: WorkoutTemplateRepositoryProtocol {
    let templatePublisher = CurrentValueSubject<[WorkoutTemplateDomainModel]?, Never>(nil)
    var stored: [WorkoutTemplateDomainModel] = []
    var saveError: Error?
    var deleteError: Error?

    func fetchTemplates() { templatePublisher.send(stored) }

    func getTemplate(by id: String) -> WorkoutTemplateDomainModel? { stored.first { $0.id == id } }

    func saveTemplate(_ template: WorkoutTemplateDomainModel) throws {
        if let saveError { throw saveError }
        stored.removeAll { $0.id == template.id }
        stored.append(template)
        fetchTemplates()
    }

    func deleteTemplate(by id: String) throws {
        if let deleteError { throw deleteError }
        stored.removeAll { $0.id == id }
        fetchTemplates()
    }
}
