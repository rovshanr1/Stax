//
//  RoutineDetailCoordinator.swift
//  Stax
//

import UIKit

enum RoutineDetailEvent{
    case startWorkout(RoutineDomainModel)
    case editRoutine(RoutineDomainModel)
    case routineDeleted
    case dismiss
}

final class RoutineDetailCoordinator: Coordinator{
    
    //Coordinator
    weak var finishDelegate: CoordinatorFinishDelegate?
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController
    
    private let factory: RoutineDetailCoordinatorFactory
    private let routineID: String
    
    init(navigationController: UINavigationController, factory: RoutineDetailCoordinatorFactory, routineID: String) {
        self.navigationController = navigationController
        self.factory = factory
        self.routineID = routineID
    }
    
    func start() {
        let viewController = factory.makeRoutineDetailVC(routineID: routineID)
        viewController.hidesBottomBarWhenPushed = true
        
        viewController.didSendEventClosure = { [weak self] event in
            self?.handle(event)
        }
        
        navigationController.pushViewController(viewController, animated: true)
    }
    
    private func handle(_ event: RoutineDetailEvent) {
        switch event {
        case .startWorkout(let routine):
            showWorkoutSession(from: routine)
        case .editRoutine(let routine):
            showRoutineEditor(for: routine)
        case .routineDeleted:
            // Leaving the screen sends .dismiss
            navigationController.popViewController(animated: true)
        case .dismiss:
            finishDelegate?.coordinatorDidFinish(childCoordinator: self)
        }
    }
    
    private func showWorkoutSession(from routine: RoutineDomainModel) {
        let modalNav = UINavigationController()
        modalNav.modalPresentationStyle = .fullScreen
        
        let sessionCoordinator = factory.makeWorkoutSessionCoordinator(navigationController: modalNav, routine: routine)
        sessionCoordinator.finishDelegate = self
        
        childCoordinators.append(sessionCoordinator)
        sessionCoordinator.start()
        
        navigationController.present(modalNav, animated: true)
    }
    
    private func showRoutineEditor(for routine: RoutineDomainModel) {
        let modalNav = UINavigationController()
        modalNav.modalPresentationStyle = .fullScreen
        
        let editorCoordinator = factory.makeRoutineEditorCoordinator(navigationController: modalNav, routine: routine)
        editorCoordinator.finishDelegate = self
        
        childCoordinators.append(editorCoordinator)
        editorCoordinator.start()
        
        navigationController.present(modalNav, animated: true)
    }
}

extension RoutineDetailCoordinator: CoordinatorFinishDelegate{
    func coordinatorDidFinish(childCoordinator: Coordinator) {
        childCoordinators = childCoordinators.filter({ $0 !== childCoordinator })
    }
}
