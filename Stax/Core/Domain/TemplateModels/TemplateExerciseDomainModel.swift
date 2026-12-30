//
//  TemplateExerciseDomainModel.swift
//  Stax
//

import Foundation

nonisolated struct TemplateExerciseDomainModel: Hashable, Codable, Sendable {
    let id: String
    let orderIndex: Int16
    let setCount: Int16
    /// In seconds. Zero means no rest timer
    let restTime: Double
    
    //relationships
    let exercise: ExerciseDomainModel?
}
