//
//  ProfileCoordinatorFactory.swift
//  Stax
//
//  Created by Rovshan Rasulov on 23.07.26.
//

import UIKit

protocol ProfileCoordinatorFactory{
    func makeProfileViewController() -> ProfileVC
    
    //Child
    func makeSettingsCoordinator(navigationController: UINavigationController) -> SettingsCoordinator
    func makeEditProfileCoordinator(navigationController: UINavigationController) -> EditProfileCoordinator
    func makeWorkoutDetailCoordinator(navigationController: UINavigationController, workoutID: String) -> WorkoutDetailCoordinator
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, workoutID: String) -> WorkoutSessionCoordinator
    func makeTemplateEditorCoordinator(navigationController: UINavigationController, template: WorkoutTemplateDomainModel) -> TemplateEditorCoordinator
}

struct DefaultProfileModuleFactory: ProfileCoordinatorFactory {
    let dependency: AppDependencies
    
    
    func makeProfileViewController() -> ProfileVC {
        let vm = ProfileVM(
            workoutRepo: dependency.sharedWorkoutRepo,
            syncManager: dependency.sharedSyncManager,
            userManger: dependency.userManager)
        
        return ProfileVC(viewModel: vm)
    }
    
    func makeSettingsCoordinator(navigationController: UINavigationController) -> SettingsCoordinator {
        let factory = DefaultSettingsCoordinatorFactory(dependency: dependency)
        return SettingsCoordinator(navigationController, factory: factory, dependency: dependency)
    }
    
    func makeEditProfileCoordinator(navigationController: UINavigationController) -> EditProfileCoordinator {
        let factory = DefaultEditProfileModuleFactory(dependency: dependency)
        return EditProfileCoordinator(navigationController: navigationController, factory: factory)
    }
    
    func makeWorkoutDetailCoordinator(navigationController: UINavigationController, workoutID: String) -> WorkoutDetailCoordinator {
        let factory = DefaultWorkoutDetailFactory(dependency: dependency)
        return WorkoutDetailCoordinator(navigationController: navigationController, factory: factory, workoutID: workoutID)
    }
    
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, workoutID: String) -> WorkoutSessionCoordinator {
        let factory = DefaultWorkoutSessionFactory(dependency: dependency)
        return WorkoutSessionCoordinator(navigationController, factory: factory, workoutId: workoutID)
    }
    
    func makeTemplateEditorCoordinator(navigationController: UINavigationController, template: WorkoutTemplateDomainModel) -> TemplateEditorCoordinator {
        let factory = DefaultTemplateEditorFactory(dependency: dependency)
        return TemplateEditorCoordinator(navigationController: navigationController, factory: factory, template: template)
    }
}
