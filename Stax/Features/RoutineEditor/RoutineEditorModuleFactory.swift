//
//  RoutineEditorModuleFactory.swift
//  Stax
//

import UIKit

protocol RoutineEditorCoordinatorFactory{
    func makeRoutineEditorVC(routine: RoutineDomainModel) -> RoutineEditorVC
    
    //Child
    func makeExerciseListCoordinator(navigationController: UINavigationController) -> ExerciseListCoordinator
}

struct DefaultRoutineEditorFactory: RoutineEditorCoordinatorFactory {
    let dependency: AppDependencies
    
    func makeRoutineEditorVC(routine: RoutineDomainModel) -> RoutineEditorVC {
        let viewModel = RoutineEditorVM(routine: routine,
                                         routineRepo: dependency.sharedRoutineRepo,
                                         syncManager: dependency.sharedSyncManager)
        return RoutineEditorVC(viewModel: viewModel)
    }
    
    func makeExerciseListCoordinator(navigationController: UINavigationController) -> ExerciseListCoordinator {
        let exerciseFactory = DefaultExerciseListFactory(appDependencies: dependency)
        return ExerciseListCoordinator(navigationController, factory: exerciseFactory)
    }
}
