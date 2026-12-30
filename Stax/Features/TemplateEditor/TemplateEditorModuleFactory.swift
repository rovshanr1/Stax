//
//  TemplateEditorModuleFactory.swift
//  Stax
//

import UIKit

protocol TemplateEditorCoordinatorFactory{
    func makeTemplateEditorVC(template: WorkoutTemplateDomainModel) -> TemplateEditorVC
    
    //Child
    func makeExerciseListCoordinator(navigationController: UINavigationController) -> ExerciseListCoordinator
}

struct DefaultTemplateEditorFactory: TemplateEditorCoordinatorFactory {
    let dependency: AppDependencies
    
    func makeTemplateEditorVC(template: WorkoutTemplateDomainModel) -> TemplateEditorVC {
        let viewModel = TemplateEditorVM(template: template,
                                         templateRepo: dependency.sharedTemplateRepo,
                                         syncManager: dependency.sharedSyncManager)
        return TemplateEditorVC(viewModel: viewModel)
    }
    
    func makeExerciseListCoordinator(navigationController: UINavigationController) -> ExerciseListCoordinator {
        let exerciseFactory = DefaultExerciseListFactory(appDependencies: dependency)
        return ExerciseListCoordinator(navigationController, factory: exerciseFactory)
    }
}
