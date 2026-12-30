//
//  WorkoutSessionVM.swift
//  Stax
//
//  Created by Rovshan Rasulov on 05.12.25.
//
import Foundation
import Combine


final class WorkoutSessionViewModel{
    //MARK: - I/O Structs
    ///Input: "Orders" fromd the VC (Orders)
    struct Input{
        let viewDidLoad: PassthroughSubject<Void, Never>
        let viewDidAppear: PassthroughSubject<Void, Never>
        let didTapFinish: PassthroughSubject<Void, Never>
        let didTapCancel: PassthroughSubject<Void, Never>
        let addExercise: PassthroughSubject<ExerciseDomainModel, Never>
        let addSet: PassthroughSubject<WorkoutExerciseDomainModel, Never>
        let updateExerciseNote: PassthroughSubject<(String, String), Never>
        let replaceExercise: PassthroughSubject<(WorkoutExerciseDomainModel, ExerciseDomainModel), Never>
        let deleteExercise: PassthroughSubject<WorkoutExerciseDomainModel, Never>
        let updateSet: PassthroughSubject<(String, Double, Int, Bool), Never>
        let deleteSet: PassthroughSubject<String, Never>
        let startRestTimer: PassthroughSubject<Double, Never>
        let skipRestTimer: PassthroughSubject<Void, Never>
        let setRestDuration: PassthroughSubject<(String, Double), Never>
    }
    
    ///Output: "Data" to VC (Data Streams)
    struct Output{
        let timerSubject: CurrentValueSubject<String, Never>
        let restTimerState: CurrentValueSubject<RestTimerState, Never>
        let finishWorkoutEvent: PassthroughSubject<(String, WorkoutStats), Never>
        let cancelWorkoutEvent: PassthroughSubject<Void, Never>
        let exercises: CurrentValueSubject<[WorkoutExerciseDomainModel], Never>
        let sessionStats: CurrentValueSubject<(volume: Double, sets: Int), Never>
        let setValidationError: PassthroughSubject<String, Never>
        let finishValidationError: PassthroughSubject<String, Never>
        let restDurations: CurrentValueSubject<[String: Double], Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    
    //Services
    public private(set) var timerService: WorkoutTimerServiceProtocol
    public private(set) var restTimerService: RestTimerServiceProtocol
    private let sessionService: SessionServiceProtocol
    
    //State
    
    public private(set) var currentStats: (volume: Double, sets: Int) = (0, 0)
    
    private let workoutId: String?
    private let template: WorkoutTemplateDomainModel?
    private var activeRestExerciseID: String?
    private var activeRestSetID: String?
    
    private var cancellables = Set<AnyCancellable>()
    
    //MARK: - Initializer
    init( sessionService: SessionServiceProtocol,
          timerService: WorkoutTimerServiceProtocol = WorkoutTimerService(),
          restTimerService: RestTimerServiceProtocol = RestTimerService(),
          workoutId: String? = nil,
          template: WorkoutTemplateDomainModel? = nil
    ){
        self.sessionService = sessionService
        
        self.timerService = timerService
        self.restTimerService = restTimerService
        self.workoutId = workoutId
        self.template = template
        
        self.input = .init(viewDidLoad: .init(),
                           viewDidAppear: .init(),
                           didTapFinish: .init(),
                           didTapCancel: .init(),
                           addExercise: .init(),
                           addSet: .init(),
                           updateExerciseNote: .init(),
                           replaceExercise: .init(),
                           deleteExercise: .init(),
                           updateSet: .init(),
                           deleteSet: .init(),
                           startRestTimer: .init(),
                           skipRestTimer: .init(),
                           setRestDuration: .init()
        )
        
        self.output = .init(timerSubject: .init("0s"),
                            restTimerState: .init(.idle),
                            finishWorkoutEvent: .init(),
                            cancelWorkoutEvent: .init(),
                            exercises: .init([]),
                            sessionStats: .init((volume: 0.0, sets: 0)),
                            setValidationError: .init(),
                            finishValidationError: .init(),
                            restDurations: .init([:])
                            
        )
        
        
        transform()
    }
    
    
    //MARK: - Transform method
    private func transform() {
        setupServiceBindings()
        setupLifecycleBindings()
        setupExerciseBindings()
    }
    
    private func setupServiceBindings() {
        timerService.timerPublisher
            .sink { [weak self] time in
                self?.output.timerSubject.send(time)
            }
            .store(in: &cancellables)
        
        restTimerService.statePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.output.restTimerState.send(state)
            }
            .store(in: &cancellables)
        
        sessionService.exercisesPublisher
            .sink { [weak self] exercises in
                self?.output.exercises.send(exercises)
            }
            .store(in: &cancellables)
        
        sessionService.sessionStatsPublisher
            .sink { [weak self] stats in
                guard let self else { return }
                self.currentStats = stats
                self.output.sessionStats.send(stats)
            }
            .store(in: &cancellables)
    }
    
    private func setupLifecycleBindings() {
        input.viewDidLoad
            .sink { [weak self] in
                guard let self else { return }
                let sessionData = self.template.map { self.sessionService.setupSession(from: $0) }
                    ?? self.sessionService.setupSession(workoutID: self.workoutId)
                self.timerService.setInitialTime(sessionData.initialDuration)
                self.loadRestDurations()
            }
            .store(in: &cancellables)
        
        input.viewDidAppear
            .sink { [weak self] in
                self?.timerService.start()
            }
            .store(in: &cancellables)
        
        input.didTapFinish
            .sink { [weak self] _ in
                self?.finishSession()
            }
            .store(in: &cancellables)
        
        input.didTapCancel
            .sink { [weak self] in
                guard let self else { return }
                self.sessionService.cancelWorkoutSession()
                self.output.cancelWorkoutEvent.send()
            }
            .store(in: &cancellables)
        
        input.startRestTimer
            .sink { [weak self] duration in
                self?.restTimerService.start(for: duration)
            }
            .store(in: &cancellables)
        
        input.skipRestTimer
            .sink { [weak self] in
                self?.stopRestTimer()
            }
            .store(in: &cancellables)
    }
    
    private func setupExerciseBindings(){
        input.addExercise
            .sink { [weak self] exercise in
                guard let self else { return }
                
                self.sessionService.addExercise(exerciseID: exercise.id)
            }
            .store(in: &cancellables)
        
        input.updateExerciseNote
            .debounce(for: .seconds(0.5), scheduler: DispatchQueue.main)
            .sink { [weak self] (objectId, noteText) in
                self?.sessionService.updateExerciseNote(workoutExerciseID: objectId, note: noteText)
            }
            .store(in: &cancellables)
        
        input.replaceExercise
            .sink(receiveValue: {[weak self] (existingExercise, newExerciseDefinition) in
                self?.sessionService.replaceExercise(workoutExerciseID: existingExercise.id, with: newExerciseDefinition.id)
            })
            .store(in: &cancellables)
        
        input.deleteExercise
            .sink (receiveValue: { [weak self] exercise in
                self?.sessionService.deleteExercise(workoutExerciseID: exercise.id)
            })
            .store(in: &cancellables)
        
        input.addSet
            .sink(receiveValue: { [weak self] exercise in
                self?.sessionService.addNewSet(to: exercise.id)
            })
            .store(in: &cancellables)
        
        input.updateSet
            .sink(receiveValue: { [weak self] setID, weight, reps, isDone in
                guard let self else { return }
                
                self.updateSets(with: setID, weight: weight, reps: reps, isDone: isDone)
            })
            .store(in: &cancellables)
        
        input.deleteSet
            .sink(receiveValue: { [weak self] setID in
                self?.sessionService.deleteSet(setID: setID)
            })
            .store(in: &cancellables)
        
        input.setRestDuration
            .sink { [weak self] exerciseID, duration in
                guard let self else { return }
                
                var durations = self.output.restDurations.value
                
                if duration > 0 {
                    durations[exerciseID] = duration
                } else {
                    durations.removeValue(forKey: exerciseID)
                    
                    if self.activeRestExerciseID == exerciseID {
                        self.stopRestTimer()
                    }
                }
                
                self.output.restDurations.send(durations)
                self.sessionService.updateRestTime(workoutExerciseID: exerciseID, duration: max(duration, 0))
            }
            .store(in: &cancellables)
    }
    
    //MARK: - Helpers
    
    private func loadRestDurations() {
        let durations = output.exercises.value.compactMap { exercise in
            exercise.workoutSets.first?.restTime.map { (exercise.id, $0) }
        }
        output.restDurations.send(Dictionary(durations, uniquingKeysWith: { first, _ in first }).filter { $0.value > 0 })
    }
    
    private func finishSession(){
        guard output.sessionStats.value.sets > 0 else {
            output.finishValidationError.send("Complete at least one set before finishing.")
            return
        }
        
        timerService.stop()
        
        let finalDuration = timerService.secondsElapsed
        
        guard let workoutID = self.sessionService.currentWorkoutID else { return }
        
        let stats = self.output.sessionStats.value
        let estimatedCalories =  WorkoutCalorieCalculator.estimateCalories(forDuration: finalDuration)
        
        let summaryStats = WorkoutStats(
            duration: finalDuration,
            volume: stats.volume,
            totalSets: stats.sets,
            caloriesBurned: estimatedCalories
        )
        
        self.sessionService.finishWorkout(duration: finalDuration)
        self.output.finishWorkoutEvent.send((workoutID, summaryStats))
    }
    
    private func updateSets(with setID: String, weight: Double, reps: Int, isDone: Bool) {
        guard let (parentExercise, targetSet) = findExerciseAndSet(by: setID) else {
            sessionService.updateSet(setID: setID, weight: weight, reps: reps, isDone: isDone)
            return
        }
        
        let exerciseType = parentExercise.exercise?.type ?? .weighted
        
        guard let resolved = WorkoutSetCompletionResolver.resolve(
            weight: weight,
            reps: reps,
            isDone: isDone,
            exerciseType: exerciseType,
            previousWeight: targetSet.previousWeight,
            previousReps: targetSet.previousReps
        ) else {
            output.setValidationError.send(setID)
            return
        }
        
        sessionService.updateSet(setID: setID,
                                 weight: resolved.weight,
                                 reps: resolved.reps,
                                 isDone: isDone
        )
        
        handleRestTimer(for: parentExercise,
                        setID: setID,
                        wasDone: targetSet.isCompleted,
                        isDone: isDone
        )
    }
    
    private func findExerciseAndSet(by setID: String) -> (WorkoutExerciseDomainModel, WorkoutSetDomainModel)? {
        for exercise in output.exercises.value {
            if let targetSet = exercise.workoutSets.first(where: { $0.id == setID }) {
                return (exercise, targetSet)
            }
        }
        return nil
    }
    
    func restDuration(for exerciseID: String) -> Double? {
        output.restDurations.value[exerciseID]
    }
    
    private func handleRestTimer(for exercise: WorkoutExerciseDomainModel,
                                 setID: String,
                                 wasDone: Bool,
                                 isDone: Bool) {
        
        if wasDone, !isDone {
            if activeRestSetID == setID {
                stopRestTimer()
            }
            return
        }
        
        guard isDone, !wasDone else { return }
        
        if exercise.workoutSets.last?.id == setID {
            if activeRestExerciseID == exercise.id {
                stopRestTimer()
            }
            return
        }
        
        guard let duration = restDuration(for: exercise.id) else { return }
        
        activeRestExerciseID = exercise.id
        activeRestSetID = setID
        restTimerService.start(for: duration)

    }
    
    
    private func stopRestTimer() {
        restTimerService.stop()
        activeRestExerciseID = nil
        activeRestSetID = nil
    }
}


