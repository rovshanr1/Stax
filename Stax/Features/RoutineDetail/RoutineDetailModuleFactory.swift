//
//  RoutineDetailModuleFactory.swift
//  Stax
//

import UIKit

protocol RoutineDetailCoordinatorFactory{
    func makeRoutineDetailVC(routineID: String) -> RoutineDetailVC
    
    //Child
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, routine: RoutineDomainModel) -> WorkoutSessionCoordinator
    func makeRoutineEditorCoordinator(navigationController: UINavigationController, routine: RoutineDomainModel) -> RoutineEditorCoordinator
}

struct DefaultRoutineDetailFactory: RoutineDetailCoordinatorFactory {
    let dependency: AppDependencies
    
    func makeRoutineDetailVC(routineID: String) -> RoutineDetailVC {
        let viewModel = RoutineDetailVM(routineID: routineID,
                                         routineRepo: dependency.sharedRoutineRepo,
                                         syncManager: dependency.sharedSyncManager,
                                         syncService: dependency.sharedFirebaseService)
        return RoutineDetailVC(viewModel: viewModel)
    }
    
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, routine: RoutineDomainModel) -> WorkoutSessionCoordinator {
        let sessionFactory = DefaultWorkoutSessionFactory(dependency: dependency)
        return WorkoutSessionCoordinator(navigationController, factory: sessionFactory, routine: routine)
    }
    
    func makeRoutineEditorCoordinator(navigationController: UINavigationController, routine: RoutineDomainModel) -> RoutineEditorCoordinator {
        let factory = DefaultRoutineEditorFactory(dependency: dependency)
        return RoutineEditorCoordinator(navigationController: navigationController, factory: factory, routine: routine)
    }
}
