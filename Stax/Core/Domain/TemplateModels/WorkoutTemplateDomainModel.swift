//
//  WorkoutTemplateDomainModel.swift
//  Stax
//

import Foundation

nonisolated struct WorkoutTemplateDomainModel: Hashable, Codable, Sendable {
    let id: String
    var name: String
    let createdAt: Date
    
    //relationships
    var exercises: [TemplateExerciseDomainModel]
}

extension WorkoutTemplateDomainModel {
    /// An empty template to fill in
    init() {
        self.init(id: UUID().uuidString, name: "", createdAt: Date(), exercises: [])
    }
    
    /// A new template with the completed sets of the workout. Exercises without one are left out
    init(workout: WorkoutDomainModel) {
        let exercises = workout.workoutExercises
            .sorted { $0.orderIndex < $1.orderIndex }
            .map { ($0, $0.workoutSets.filter(\.isCompleted)) }
            .filter { $0.0.exercise != nil && !$0.1.isEmpty }
            .enumerated()
            .map { index, item in
                TemplateExerciseDomainModel(id: UUID().uuidString,
                                            orderIndex: Int16(index),
                                            setCount: Int16(item.1.count),
                                            restTime: item.1.first?.restTime ?? 0,
                                            exercise: item.0.exercise)
            }
        
        self.init(id: UUID().uuidString, name: workout.name ?? "", createdAt: Date(), exercises: exercises)
    }
    
    /// For example "2 exercises · 7 sets"
    var countsText: String {
        let setCount = exercises.reduce(0) { $0 + Int($1.setCount) }
        let exercisesText = exercises.count == 1 ? "1 exercise" : "\(exercises.count) exercises"
        return exercisesText + " · " + (setCount == 1 ? "1 set" : "\(setCount) sets")
    }
}
