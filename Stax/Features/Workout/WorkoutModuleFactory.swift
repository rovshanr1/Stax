//
//  WorkoutCoordinatorFactory.swift
//  Stax
//
//  Created by Rovshan Rasulov on 26.07.26.
//

import UIKit


protocol WorkoutCoordinatorFactory{
    func makeWorkoutVC() -> WorkoutVC
    
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, workoutId: String?) -> WorkoutSessionCoordinator
    func makeRoutineDetailCoordinator(navigationController: UINavigationController, routineID: String) -> RoutineDetailCoordinator
    func makeRoutineEditorCoordinator(navigationController: UINavigationController, routine: RoutineDomainModel) -> RoutineEditorCoordinator
}

struct DefaultWorkoutModuleFactory: WorkoutCoordinatorFactory {
    let dependency: AppDependencies
    
    func makeWorkoutVC() -> WorkoutVC {
        WorkoutVC(viewModel: WorkoutViewModel(routineRepo: dependency.sharedRoutineRepo))
    }
    
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, workoutId: String?) -> WorkoutSessionCoordinator {
        let sessionFactory = DefaultWorkoutSessionFactory(dependency: dependency)
        return WorkoutSessionCoordinator(navigationController, factory: sessionFactory, workoutId: workoutId)
    }
    
    func makeRoutineDetailCoordinator(navigationController: UINavigationController, routineID: String) -> RoutineDetailCoordinator {
        let factory = DefaultRoutineDetailFactory(dependency: dependency)
        return RoutineDetailCoordinator(navigationController: navigationController, factory: factory, routineID: routineID)
    }
    
    func makeRoutineEditorCoordinator(navigationController: UINavigationController, routine: RoutineDomainModel) -> RoutineEditorCoordinator {
        let factory = DefaultRoutineEditorFactory(dependency: dependency)
        return RoutineEditorCoordinator(navigationController: navigationController, factory: factory, routine: routine)
    }
}
