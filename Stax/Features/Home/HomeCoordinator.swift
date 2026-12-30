//
//  HomeCoordinator.swift
//  Stax
//
//  Created by Rovshan Rasulov on 01.12.25.
//

import UIKit

enum HomeEvent{
    case presentShareSheet(text: String)
    case presentWorkoutDetails(id: String)
    case startEmptyWorkout
    case editWorkout(id: String)
    case presentTemplateEditor(WorkoutTemplateDomainModel)
}


final class HomeCoordinator: Coordinator{
   
    //Coordinator
    var finishDelegate: CoordinatorFinishDelegate?
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController

    
    //Factory
    private let factory: HomeCoordinatorFactory
    
    init(navigationController: UINavigationController, factory: HomeCoordinatorFactory) {
        self.navigationController = navigationController
        self.factory = factory
    }
    
    func start() {
        let homeVC = factory.makeHomeViewController()
        
        homeVC.didSendEventClosure = { [weak self] event in
            self?.handle(event)
        }
        
        navigationController.setViewControllers([homeVC], animated: false)
    }
    
    private func handle(_ event: HomeEvent){
        switch event{
        case .presentShareSheet(text: let text):
            self.handleShareSheet(with: text)
        case .presentWorkoutDetails(id: let id):
            handleWorkoutDetailView(for: id)
        case .startEmptyWorkout:
            handleWorkoutSession(for: nil)
        case .editWorkout(id: let id):
            handleWorkoutSession(for: id)
        case .presentTemplateEditor(let template):
            showTemplateEditor(for: template)
        }
    }
    
    private func handleShareSheet(with text: String){
        let activityVC = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        navigationController.present(activityVC, animated: true)
    }
    
    private func handleWorkoutSession(for id: String?){
        let modalNav = UINavigationController()
        modalNav.modalPresentationStyle = .fullScreen
        
        let sessionCoordinator = factory.makeWorkoutSessionCoordinator(navigationController: modalNav, workoutId: id)
        
        sessionCoordinator.finishDelegate = self
        
        self.childCoordinators.append(sessionCoordinator)
        sessionCoordinator.start()
        
        navigationController.present(modalNav, animated: true)
    }
    
    private func handleWorkoutDetailView(for id: String){
        let workoutDetailCoordinator = factory.makeWorkoutDetailCoordinator(navigationController: navigationController, workoutId: id)
        
        workoutDetailCoordinator.finishDelegate = self
        childCoordinators.append(workoutDetailCoordinator)
        workoutDetailCoordinator.start()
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

extension HomeCoordinator: CoordinatorFinishDelegate{
    func coordinatorDidFinish(childCoordinator: Coordinator) {
        childCoordinators = childCoordinators.filter({$0 !== childCoordinator})
    }
    
}
