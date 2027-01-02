//
//  RoutineEditorCoordinator.swift
//  Stax
//

import UIKit

enum RoutineEditorEvent{
    case addExercise(onSelected: (ExerciseDomainModel) -> Void)
    case close
}

final class RoutineEditorCoordinator: Coordinator{
    
    //Coordinator
    weak var finishDelegate: CoordinatorFinishDelegate?
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController
    
    private let factory: RoutineEditorCoordinatorFactory
    private let routine: RoutineDomainModel
    
    /// Pass a new routine to create it, or a stored one to edit it
    init(navigationController: UINavigationController, factory: RoutineEditorCoordinatorFactory, routine: RoutineDomainModel) {
        self.navigationController = navigationController
        self.factory = factory
        self.routine = routine
    }
    
    func start() {
        let editorVC = factory.makeRoutineEditorVC(routine: routine)
        
        editorVC.didSendEventClosure = { [weak self] event in
            self?.handle(event)
        }
        
        navigationController.setViewControllers([editorVC], animated: false)
    }
    
    func finish() {
        navigationController.dismiss(animated: true)
        finishDelegate?.coordinatorDidFinish(childCoordinator: self)
    }
    
    private func handle(_ event: RoutineEditorEvent) {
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

extension RoutineEditorCoordinator: CoordinatorFinishDelegate{
    func coordinatorDidFinish(childCoordinator: Coordinator) {
        childCoordinators = childCoordinators.filter({ $0 !== childCoordinator })
        
        if childCoordinator is ExerciseListCoordinator{
            navigationController.presentedViewController?.dismiss(animated: true)
        }
    }
}
