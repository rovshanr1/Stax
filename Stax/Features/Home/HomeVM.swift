//
//  HomeVM.swift
//  Stax
//
//  Created by Rovshan Rasulov on 01.12.25.
//

import Foundation
import Combine

final class HomeVM {
    //MARK: - I/O Structs
    ///Input: "Orders" fromd the VC (Orders)
    struct Input{
        let viewDidLoad: PassthroughSubject<Void, Never>
        let deleteWorkout: PassthroughSubject<String, Never>
        let shareWorkout: PassthroughSubject<String, Never>
        let saveAsTemplate: PassthroughSubject<String, Never>
        let retryUpload: PassthroughSubject<Void, Never>
    }
    
    ///Output: "Data" to VC (Data Streams)
    struct Output{
        let workouts: CurrentValueSubject<[HomeWorkoutPresentationItem]?, Never>
        let showShareSheet: PassthroughSubject<String, Never>
        let showTemplateEditor: PassthroughSubject<WorkoutTemplateDomainModel, Never>
        let uploadStatus: CurrentValueSubject<UploadStatus, Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    //Repositorys & Services
    private let workoutRepo: WorkoutRepositoryProtocol
    private let shareService: WorkoutShareServiceProtocol
    private let syncManager: SyncManagerInterface
    private let syncService: FirebaseSyncServiceInterface

    
    //Combine
    private var cancellables = Set<AnyCancellable>()
    
    init(workoutRepo: WorkoutRepositoryProtocol, shareService: WorkoutShareServiceProtocol, syncManager: SyncManagerInterface, synService: FirebaseSyncServiceInterface = FirebaseSyncService()){
        self.workoutRepo = workoutRepo
        self.shareService = shareService
        self.syncManager = syncManager
        self.syncService = synService
        
        self.input = .init(viewDidLoad: .init(),
                           deleteWorkout: .init(),
                           shareWorkout: .init(),
                           saveAsTemplate: .init(),
                           retryUpload: .init()
        )
        self.output = .init(workouts: .init(nil),
                            showShareSheet: .init(),
                            showTemplateEditor: .init(),
                            uploadStatus: .init(.idle)
        )
        
        transform()
        bindRepository()
    }
    
    //MARK: - Transform Method
    private func transform(){
        input.viewDidLoad
            .sink { [weak self] in
                guard let self else { return }
                self.workoutRepo.fetchWorkouts()
            }
            .store(in: &cancellables)
        input.deleteWorkout
            .sink { [weak self] id in
                guard let self else { return }
                workoutRepo.deleteWorkout(by: id)
                syncManager.cancelUpload(.workout(id))
                
                self.deleteWorkout(withId: id)
                
            }
            .store(in: &cancellables)
        input.shareWorkout
            .sink { [weak self] id  in
                guard let self else { return }
                guard  let workoutDomain = self.workoutRepo.getWorkout(by: id) else {return}
                let shareText = self.shareService.generateShareText(from: workoutDomain)
                self.output.showShareSheet.send(shareText)
            }
            .store(in: &cancellables)
        input.saveAsTemplate
            .sink { [weak self] id in
                guard let self, let workout = workoutRepo.getWorkout(by: id) else { return }
                output.showTemplateEditor.send(WorkoutTemplateDomainModel(workout: workout))
            }
            .store(in: &cancellables)
        input.retryUpload
            .sink { [weak self] in
                guard let self else { return }
                Task { [syncManager] in await syncManager.uploadPending() }
            }
            .store(in: &cancellables)
        syncManager.uploadStatusPublisher
            .sink { [weak self] status in
                self?.output.uploadStatus.send(status)
            }
            .store(in: &cancellables)
    }
    
    private func bindRepository(){
        workoutRepo.workoutPublisher
            .compactMap {$0}
            .map {domainModels in
                
                return domainModels.map { workout in
                    HomeWorkoutPresentationItem(
                        id: workout.id,
                        title: workout.displayName,
                        note: workout.workoutDescription,
                        dateString: DateFormatter.localizedString(from: workout.date, dateStyle: .medium, timeStyle: .none),
                        time: workout.duration.formatDuration(),
                        volume: workout.volume.formatWeight(),
                        exerciseSummary: Self.generateExerciseSummary(for: workout.workoutExercises),
                        moreText: workout.workoutExercises.count > 3 ? "+ \(workout.workoutExercises.count - 3) more exercises" : nil
                    )
                }
            }
            .sink { [weak self] presentationItems in
                self?.output.workouts.send(presentationItems)
            }
            .store(in: &cancellables)
    }
    
     private static func generateExerciseSummary(for exercises: [WorkoutExerciseDomainModel]) -> [ExerciseSummaryItem]{
        let topExercises = exercises.prefix(3)
        var summaryItems: [ExerciseSummaryItem] = []
        
        for workoutExercise in topExercises{
            let exerciseName = workoutExercise.exercise?.name ?? "Unknown Exercise"
            let exerciseImage = workoutExercise.exercise?.exerciseImage ?? ""
            let activeSetsCount = workoutExercise.workoutSets.count
            let title = "\(activeSetsCount) sets of \(exerciseName)"
            
            let item = ExerciseSummaryItem(exerciseName: title, imageURl: exerciseImage)
            summaryItems.append(item)
        }
 
        return summaryItems
    }
    
    private func deleteWorkout(withId id: String){
        
        Task{[weak self] in
            
            do {
                try await self?.syncService.deleteWorkoutFromCloud(workoutId: id)
            }catch{
                print(error.localizedDescription)
            }
        }
    }
}
