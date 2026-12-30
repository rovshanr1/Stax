//
//  TemplateDetailCoordinator.swift
//  Stax
//

import UIKit

enum TemplateDetailEvent{
    case startWorkout(WorkoutTemplateDomainModel)
    case editTemplate(WorkoutTemplateDomainModel)
    case templateDeleted
    case dismiss
}

final class TemplateDetailCoordinator: Coordinator{
    
    //Coordinator
    weak var finishDelegate: CoordinatorFinishDelegate?
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController
    
    private let factory: TemplateDetailCoordinatorFactory
    private let templateID: String
    
    init(navigationController: UINavigationController, factory: TemplateDetailCoordinatorFactory, templateID: String) {
        self.navigationController = navigationController
        self.factory = factory
        self.templateID = templateID
    }
    
    func start() {
        let viewController = factory.makeTemplateDetailVC(templateID: templateID)
        viewController.hidesBottomBarWhenPushed = true
        
        viewController.didSendEventClosure = { [weak self] event in
            self?.handle(event)
        }
        
        navigationController.pushViewController(viewController, animated: true)
    }
    
    private func handle(_ event: TemplateDetailEvent) {
        switch event {
        case .startWorkout(let template):
            showWorkoutSession(from: template)
        case .editTemplate(let template):
            showTemplateEditor(for: template)
        case .templateDeleted:
            // Leaving the screen sends .dismiss
            navigationController.popViewController(animated: true)
        case .dismiss:
            finishDelegate?.coordinatorDidFinish(childCoordinator: self)
        }
    }
    
    private func showWorkoutSession(from template: WorkoutTemplateDomainModel) {
        let modalNav = UINavigationController()
        modalNav.modalPresentationStyle = .fullScreen
        
        let sessionCoordinator = factory.makeWorkoutSessionCoordinator(navigationController: modalNav, template: template)
        sessionCoordinator.finishDelegate = self
        
        childCoordinators.append(sessionCoordinator)
        sessionCoordinator.start()
        
        navigationController.present(modalNav, animated: true)
    }
    
    private func showTemplateEditor(for template: WorkoutTemplateDomainModel) {
        let modalNav = UINavigationController()
        modalNav.modalPresentationStyle = .fullScreen
        
        let editorCoordinator = factory.makeTemplateEditorCoordinator(navigationController: modalNav, template: template)
        editorCoordinator.finishDelegate = self
        
        childCoordinators.append(editorCoordinator)
        editorCoordinator.start()
        
        navigationController.present(modalNav, animated: true)
    }
}

extension TemplateDetailCoordinator: CoordinatorFinishDelegate{
    func coordinatorDidFinish(childCoordinator: Coordinator) {
        childCoordinators = childCoordinators.filter({ $0 !== childCoordinator })
    }
}
