//
//  TemplateDetailModuleFactory.swift
//  Stax
//

import UIKit

protocol TemplateDetailCoordinatorFactory{
    func makeTemplateDetailVC(templateID: String) -> TemplateDetailVC
    
    //Child
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, template: WorkoutTemplateDomainModel) -> WorkoutSessionCoordinator
}

struct DefaultTemplateDetailFactory: TemplateDetailCoordinatorFactory {
    let dependency: AppDependencies
    
    func makeTemplateDetailVC(templateID: String) -> TemplateDetailVC {
        let viewModel = TemplateDetailVM(templateID: templateID,
                                         templateRepo: dependency.sharedTemplateRepo,
                                         syncManager: dependency.sharedSyncManager,
                                         syncService: dependency.sharedFirebaseService)
        return TemplateDetailVC(viewModel: viewModel)
    }
    
    func makeWorkoutSessionCoordinator(navigationController: UINavigationController, template: WorkoutTemplateDomainModel) -> WorkoutSessionCoordinator {
        let sessionFactory = DefaultWorkoutSessionFactory(dependency: dependency)
        return WorkoutSessionCoordinator(navigationController, factory: sessionFactory, template: template)
    }
}
