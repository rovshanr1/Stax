//
//  TemplatePresentationItem.swift
//  Stax
//

import Foundation

nonisolated struct TemplatePresentationItem: Hashable, Sendable{
    let id: String
    let name: String
    let exerciseNames: String
    let countsText: String
}

nonisolated struct TemplateExercisePresentationItem: Hashable, Sendable{
    let id: String
    let exerciseName: String
    let imageURL: String?
    let setsText: String
    let restText: String?
}
