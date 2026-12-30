//
//  WorkoutTemplate+Extension.swift
//  Stax
//

import Foundation
import CoreData

extension WorkoutTemplate{
    func toDomain() -> WorkoutTemplateDomainModel {
        let exercises = (self.templateExercises as? Set<TemplateExercise> ?? [])
            .sorted { $0.orderIndex < $1.orderIndex }
            .map { $0.toDomain() }
        
        return WorkoutTemplateDomainModel(
            id: self.id?.uuidString ?? UUID().uuidString,
            name: self.name ?? "",
            createdAt: self.createdAt ?? Date(),
            exercises: exercises)
    }
}

extension TemplateExercise{
    func toDomain() -> TemplateExerciseDomainModel {
        return TemplateExerciseDomainModel(
            id: self.id?.uuidString ?? UUID().uuidString,
            orderIndex: self.orderIndex,
            setCount: self.setCount,
            restTime: self.restTime,
            exercise: self.exercise?.toDomain())
    }
}
