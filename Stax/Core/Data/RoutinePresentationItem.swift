//
//  RoutinePresentationItem.swift
//  Stax
//

import Foundation

nonisolated struct RoutinePresentationItem: Hashable, Sendable{
    let id: String
    let name: String
    let exerciseNames: String
    let countsText: String
}

nonisolated struct RoutineExercisePresentationItem: Hashable, Sendable{
    let id: String
    let exerciseName: String
    let imageURL: String?
    let setsText: String
    let restText: String?
}

nonisolated struct RoutineEditorPresentationItem: Hashable, Sendable{
    let id: String
    let exerciseName: String
    let imageURL: String?
    let setCount: Int
    let restTime: Double
    let isFirst: Bool
    let isLast: Bool
}
