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
    func makeTemplateDetailCoordinator(navigationController: UINavigationController, templateID: String) -> TemplateDetailCoordinator
}

struct DefaultWorkoutModuleFactory: WorkoutCoordinatorFactory {
    let dependency: AppDependencies
    
    func makeWorkoutVC() -> WorkoutVC {
        WorkoutVC(viewModel: WorkoutViewModel(templateRepo: dependency.sharedTemplateRepo))
    }
    
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, workoutId: String?) -> WorkoutSessionCoordinator {
        let sessionFactory = DefaultWorkoutSessionFactory(dependency: dependency)
        return WorkoutSessionCoordinator(navigationController, factory: sessionFactory, workoutId: workoutId)
    }
    
    func makeTemplateDetailCoordinator(navigationController: UINavigationController, templateID: String) -> TemplateDetailCoordinator {
        let factory = DefaultTemplateDetailFactory(dependency: dependency)
        return TemplateDetailCoordinator(navigationController: navigationController, factory: factory, templateID: templateID)
    }
}
