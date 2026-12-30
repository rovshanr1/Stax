//
//  WorkoutTemplateDomainModel.swift
//  Stax
//

import Foundation

nonisolated struct WorkoutTemplateDomainModel: Hashable, Codable, Sendable {
    let id: String
    let name: String
    let createdAt: Date
    
    //relationships
    let exercises: [TemplateExerciseDomainModel]
}
