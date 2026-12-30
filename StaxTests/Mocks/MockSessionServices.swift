//
//  MockSessionServices.swift
//  StaxTests
//

import Foundation
import Combine
@testable import Stax

@MainActor
final class MockSessionService: SessionServiceProtocol {
    struct SetUpdate: Equatable {
        let setID: String
        let weight: Double
        let reps: Int
        let isDone: Bool
    }

    let exercises = CurrentValueSubject<[WorkoutExerciseDomainModel], Never>([])
    let stats = CurrentValueSubject<(volume: Double, sets: Int), Never>((0, 0))

    var currentWorkoutID: String? = "WORKOUT"
    var initialDuration: Double = 0

    private(set) var setupWorkoutIDs: [String?] = []
    private(set) var startedTemplates: [WorkoutTemplateDomainModel] = []
    private(set) var cancelCallCount = 0
    private(set) var finishedDurations: [Double] = []
    private(set) var setUpdates: [SetUpdate] = []
    private(set) var noteUpdates: [String] = []
    private(set) var restUpdates: [String: Double] = [:]

    var exercisesPublisher: AnyPublisher<[WorkoutExerciseDomainModel], Never> { exercises.eraseToAnyPublisher() }
    var sessionStatsPublisher: AnyPublisher<(volume: Double, sets: Int), Never> { stats.eraseToAnyPublisher() }

    func setupSession(workoutID: String?) -> (id: String, initialDuration: Double) {
        setupWorkoutIDs.append(workoutID)
        return (workoutID ?? "WORKOUT", initialDuration)
    }
    func setupSession(from template: WorkoutTemplateDomainModel) -> (id: String, initialDuration: Double) {
        startedTemplates.append(template)
        return ("WORKOUT", initialDuration)
    }
    func cancelWorkoutSession() { cancelCallCount += 1 }
    func finishWorkout(duration: Double) { finishedDurations.append(duration) }

    func addExercise(exerciseID: String) {}
    func deleteExercise(workoutExerciseID: String) {}
    func replaceExercise(workoutExerciseID: String, with newExerciseID: String) {}
    func updateExerciseNote(workoutExerciseID: String, note: String) { noteUpdates.append(note) }
    func updateRestTime(workoutExerciseID: String, duration: Double) { restUpdates[workoutExerciseID] = duration }

    func addNewSet(to workoutExerciseID: String) {}
    func updateSet(setID: String, weight: Double, reps: Int, isDone: Bool) {
        setUpdates.append(SetUpdate(setID: setID, weight: weight, reps: reps, isDone: isDone))
    }
    func deleteSet(setID: String) {}
}

@MainActor
final class MockWorkoutTimerService: WorkoutTimerServiceProtocol {
    private let subject = CurrentValueSubject<String, Never>("00")
    var timerPublisher: AnyPublisher<String, Never> { subject.eraseToAnyPublisher() }

    var secondsElapsed: Double = 0
    private(set) var isRunning = false

    func start() { isRunning = true }
    func stop() { isRunning = false }
    func setInitialTime(_ seconds: Double) { secondsElapsed = seconds }
}

@MainActor
final class MockRestTimerService: RestTimerServiceProtocol {
    private let subject = CurrentValueSubject<RestTimerState, Never>(.idle)
    var currentState: RestTimerState { subject.value }
    var statePublisher: AnyPublisher<RestTimerState, Never> { subject.eraseToAnyPublisher() }

    private(set) var startedDurations: [Double] = []
    private(set) var stopCallCount = 0

    func start(for duration: Double) { startedDurations.append(duration) }
    func stop() { stopCallCount += 1 }
}
