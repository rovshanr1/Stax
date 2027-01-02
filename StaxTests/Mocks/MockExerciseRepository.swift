//
//  MockExerciseRepository.swift
//  StaxTests
//

import Foundation
import Combine
@testable import Stax

@MainActor
final class MockExerciseRepository: ExerciseRepositoryProtocol {
    var allExercises: [ExerciseDomainModel] = []
    var searchResults: [ExerciseDomainModel] = []
    var error: Error?

    private(set) var fetchAllCount = 0
    private(set) var searchQueries: [String] = []

    func fetchAll() -> AnyPublisher<[ExerciseDomainModel], Error> {
        fetchAllCount += 1
        return publish(allExercises)
    }
    func search(byName query: String) -> AnyPublisher<[ExerciseDomainModel], Error> {
        searchQueries.append(query)
        return publish(searchResults)
    }

    private func publish(_ exercises: [ExerciseDomainModel]) -> AnyPublisher<[ExerciseDomainModel], Error> {
        if let error { return Fail(error: error).eraseToAnyPublisher() }
        return Just(exercises).setFailureType(to: Error.self).eraseToAnyPublisher()
    }
}
