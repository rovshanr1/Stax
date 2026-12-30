//
//  TemplateEditorCoordinator.swift
//  Stax
//

import UIKit

enum TemplateEditorEvent{
    case addExercise(onSelected: (ExerciseDomainModel) -> Void)
    case close
}

final class TemplateEditorCoordinator: Coordinator{
    
    //Coordinator
    weak var finishDelegate: CoordinatorFinishDelegate?
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController
    
    private let factory: TemplateEditorCoordinatorFactory
    private let template: WorkoutTemplateDomainModel
    
    /// Pass a new template to create it, or a stored one to edit it
    init(navigationController: UINavigationController, factory: TemplateEditorCoordinatorFactory, template: WorkoutTemplateDomainModel) {
        self.navigationController = navigationController
        self.factory = factory
        self.template = template
    }
    
    func start() {
        let editorVC = factory.makeTemplateEditorVC(template: template)
        
        editorVC.didSendEventClosure = { [weak self] event in
            self?.handle(event)
        }
        
        navigationController.setViewControllers([editorVC], animated: false)
    }
    
    func finish() {
        navigationController.dismiss(animated: true)
        finishDelegate?.coordinatorDidFinish(childCoordinator: self)
    }
    
    private func handle(_ event: TemplateEditorEvent) {
        switch event {
        case .addExercise(let onSelected):
            showExerciseList(onExerciseSelected: onSelected)
        case .close:
            finish()
        }
    }
    
    private func showExerciseList(onExerciseSelected: @escaping (ExerciseDomainModel) -> Void) {
        let listNav = UINavigationController()
        listNav.modalPresentationStyle = .fullScreen
        
        let exerciseCoordinator = factory.makeExerciseListCoordinator(navigationController: listNav)
        exerciseCoordinator.finishDelegate = self
        exerciseCoordinator.didFinishWithSelection = onExerciseSelected
        
        childCoordinators.append(exerciseCoordinator)
        exerciseCoordinator.start()
        
        navigationController.present(listNav, animated: true)
    }
}

extension TemplateEditorCoordinator: CoordinatorFinishDelegate{
    func coordinatorDidFinish(childCoordinator: Coordinator) {
        childCoordinators = childCoordinators.filter({ $0 !== childCoordinator })
        
        if childCoordinator is ExerciseListCoordinator{
            navigationController.presentedViewController?.dismiss(animated: true)
        }
    }
}
