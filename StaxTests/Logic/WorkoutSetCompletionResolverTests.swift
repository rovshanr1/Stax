//
//  WorkoutSetCompletionResolverTests.swift
//  StaxTests
//

import XCTest
@testable import Stax

@MainActor
final class WorkoutSetCompletionResolverTests: XCTestCase {

    private func resolve(weight: Double, reps: Int, done: Bool = true, type: ExerciseType = .weighted,
                         previousWeight: Double? = nil, previousReps: Int16? = nil) -> [Double]? {
        WorkoutSetCompletionResolver.resolve(weight: weight, reps: reps, isDone: done, exerciseType: type,
                                             previousWeight: previousWeight, previousReps: previousReps)
            .map { [$0.weight, Double($0.reps)] }
    }

    func test_resolve_notDone_keepsValuesAsTyped() {
        XCTAssertEqual(resolve(weight: 0, reps: 0, done: false, previousWeight: 80, previousReps: 8), [0, 0])
    }

    func test_resolve_typedValues_winOverPrevious() {
        XCTAssertEqual(resolve(weight: 100, reps: 5, previousWeight: 80, previousReps: 8), [100, 5])
    }

    func test_resolve_emptyFields_areFilledIndependently() {
        XCTAssertEqual(resolve(weight: 0, reps: 0, previousWeight: 80, previousReps: 8), [80, 8])
        XCTAssertEqual(resolve(weight: 90, reps: 0, previousWeight: 80, previousReps: 8), [90, 8])
        XCTAssertEqual(resolve(weight: 0, reps: 6, previousWeight: 80, previousReps: 8), [80, 6])
    }

    func test_resolve_missingRequiredValue_isRejected() {
        XCTAssertNil(resolve(weight: 0, reps: 5))
        XCTAssertNil(resolve(weight: 50, reps: 0))
        XCTAssertNil(resolve(weight: 0, reps: 0, previousWeight: 0, previousReps: 0))
    }

    func test_resolve_unweightedTypes_ignoreWeightButNeedReps() {
        for type in [ExerciseType.bodyweight, .timeBased] {
            XCTAssertEqual(resolve(weight: 20, reps: 12, type: type), [0, 12])
            XCTAssertEqual(resolve(weight: 0, reps: 0, type: type, previousReps: 10), [0, 10])
            XCTAssertNil(resolve(weight: 20, reps: 0, type: type))
        }
    }
}
