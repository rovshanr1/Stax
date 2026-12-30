//
//  TemplateExerciseDomainModel.swift
//  Stax
//

import Foundation

nonisolated struct TemplateExerciseDomainModel: Hashable, Codable, Sendable {
    let id: String
    var orderIndex: Int16
    var setCount: Int16
    /// In seconds. Zero means no rest timer
    var restTime: Double
    
    //relationships
    let exercise: ExerciseDomainModel?
}
