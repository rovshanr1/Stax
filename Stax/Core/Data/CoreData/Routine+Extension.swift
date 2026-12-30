//
//  Routine+Extension.swift
//  Stax
//

import Foundation
import CoreData

extension Routine{
    func toDomain() -> RoutineDomainModel {
        let exercises = (self.routineExercises as? Set<RoutineExercise> ?? [])
            .sorted { $0.orderIndex < $1.orderIndex }
            .map { $0.toDomain() }
        
        return RoutineDomainModel(
            id: self.id?.uuidString ?? UUID().uuidString,
            name: self.name ?? "",
            createdAt: self.createdAt ?? Date(),
            exercises: exercises)
    }
}

extension RoutineExercise{
    func toDomain() -> RoutineExerciseDomainModel {
        return RoutineExerciseDomainModel(
            id: self.id?.uuidString ?? UUID().uuidString,
            orderIndex: self.orderIndex,
            setCount: self.setCount,
            restTime: self.restTime,
            exercise: self.exercise?.toDomain())
    }
}
