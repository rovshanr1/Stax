//
//  WorkoutCalculationTests.swift
//  StaxTests
//

import XCTest
@testable import Stax

@MainActor
final class WorkoutCalculationTests: XCTestCase {

    //MARK: - Muscle split
    func test_muscleSplit_countsOnlyCompletedSets_sortedByShare() {
        let workout = Fixture.workout(exercises: [
            Fixture.exercise(definition: Fixture.definition(muscle: .back),
                             sets: [Fixture.set(done: true), Fixture.set(done: false)]),
            Fixture.exercise(definition: Fixture.definition(muscle: .chest),
                             sets: [Fixture.set(done: true), Fixture.set(done: true)]),
            Fixture.exercise(definition: Fixture.definition(muscle: .chest),
                             sets: [Fixture.set(done: true)])
        ])

        let split = MuscleSplitCalculation.calculateMuscleSplit(from: workout)

        XCTAssertEqual(split, [MuscleData(muscleName: "Chest", percentage: 75),
                               MuscleData(muscleName: "Back", percentage: 25)])
    }

    func test_muscleSplit_tie_isSortedByName() {
        let exercises = [MuscleGroup.triceps, .biceps].map {
            Fixture.exercise(definition: Fixture.definition(muscle: $0), sets: [Fixture.set(done: true)])
        }

        let split = MuscleSplitCalculation.calculateMuscleSplit(from: Fixture.workout(exercises: exercises))

        XCTAssertEqual(split.map(\.muscleName), ["Biceps", "Triceps"])
    }

    func test_muscleSplit_missingDefinition_isOther() {
        let workout = Fixture.workout(exercises: [Fixture.exercise(sets: [Fixture.set(done: true)])])

        XCTAssertEqual(MuscleSplitCalculation.calculateMuscleSplit(from: workout),
                       [MuscleData(muscleName: "Other", percentage: 100)])
    }

    func test_muscleSplit_noCompletedSets_isEmpty() {
        let workout = Fixture.workout(exercises: [Fixture.exercise(sets: [Fixture.set()])])

        XCTAssertTrue(MuscleSplitCalculation.calculateMuscleSplit(from: workout).isEmpty)
    }

    //MARK: - Calories
    func test_calories_areSixPerMinute() {
        XCTAssertEqual(WorkoutCalorieCalculator.estimateCalories(forDuration: 0), 0)
        XCTAssertEqual(WorkoutCalorieCalculator.estimateCalories(forDuration: 90), 9)
        XCTAssertEqual(WorkoutCalorieCalculator.estimateCalories(forDuration: 3600), 360)
    }

    //MARK: - Weight format
    func test_formatWeight_picksUnitByMagnitude() {
        XCTAssertEqual(0.0.formatWeight(), "0")
        XCTAssertEqual(999.0.formatWeight(), "999")
        XCTAssertEqual(1_000.0.formatWeight(), "1k")
        XCTAssertEqual(1_500.0.formatWeight(), "1.5k")
        XCTAssertEqual(10_000.0.formatWeight(), "10k")
        XCTAssertEqual(2_500_000.0.formatWeight(), "2.5M")
    }

    //MARK: - Chart
    private func chartData(daysAgo: Int, volume: Double, duration: Double = 0, sets: Double) -> MonthlyChartData {
        MonthlyChartData(date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!,
                         volume: volume, duration: duration, sets: sets)
    }

    func test_chart_filtersByRange() {
        let calculator = MonthlyChartCalculator(data: [chartData(daysAgo: 1, volume: 1, sets: 1),
                                                       chartData(daysAgo: 20, volume: 2, sets: 1),
                                                       chartData(daysAgo: 60, volume: 3, sets: 1),
                                                       chartData(daysAgo: 200, volume: 4, sets: 1)])

        XCTAssertEqual(calculator.filteredData(for: .week).map(\.volume), [1])
        XCTAssertEqual(calculator.filteredData(for: .month).map(\.volume), [1, 2])
        XCTAssertEqual(calculator.filteredData(for: .threeMonths).map(\.volume), [1, 2, 3])
    }

    func test_chart_headerSumsVisibleRangeOnly() {
        let calculator = MonthlyChartCalculator(data: [chartData(daysAgo: 1, volume: 1_000, sets: 4),
                                                       chartData(daysAgo: 2, volume: 500, sets: 3),
                                                       chartData(daysAgo: 60, volume: 9_000, sets: 9)])

        XCTAssertEqual(calculator.headerText(for: .volume, range: .week), "1.5k")
        XCTAssertEqual(calculator.headerText(for: .sets, range: .week), "7 sets")
    }

    func test_chart_valueMatchesMetric() {
        let item = chartData(daysAgo: 0, volume: 10, duration: 20, sets: 30)
        let calculator = MonthlyChartCalculator(data: [item])

        XCTAssertEqual(calculator.value(for: item, metric: .volume), 10)
        XCTAssertEqual(calculator.value(for: item, metric: .duration), 20)
        XCTAssertEqual(calculator.value(for: item, metric: .sets), 30)
    }

    func test_chartService_groupsByDay_andDropsOldWorkouts() {
        let calendar = Calendar.current
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0,
                                 of: calendar.date(byAdding: .day, value: -3, to: Date())!)!
        let dayBefore = calendar.date(byAdding: .day, value: -1, to: noon)!
        let old = calendar.date(byAdding: .month, value: -4, to: noon)!

        let result = MonthlyChartService().generateChartData(from: [
            Fixture.workout(duration: 100, volume: 10, date: noon, sets: 1),
            Fixture.workout(duration: 200, volume: 20, date: noon.addingTimeInterval(3600), sets: 2),
            Fixture.workout(duration: 50, volume: 5, date: dayBefore, sets: 4),
            Fixture.workout(volume: 999, date: old)
        ])

        XCTAssertEqual(result.map(\.volume), [5, 30])
        XCTAssertEqual(result.map(\.duration), [50, 300])
        XCTAssertEqual(result.map(\.sets), [4, 3])
    }
}
