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

extension WorkoutTemplateDomainModel {
    /// For example "2 exercises · 7 sets"
    var countsText: String {
        let setCount = exercises.reduce(0) { $0 + Int($1.setCount) }
        let exercisesText = exercises.count == 1 ? "1 exercise" : "\(exercises.count) exercises"
        return exercisesText + " · " + (setCount == 1 ? "1 set" : "\(setCount) sets")
    }
}
