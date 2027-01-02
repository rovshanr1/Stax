//
//  WorkoutCoordinator.swift
//  Stax
//
//  Created by Rovshan Rasulov on 01.12.25.
//

import UIKit

enum WorkoutEvent{
    case startEmptyWorkout
    case presentRoutine(id: String)
    case createRoutine
}


final class WorkoutCoordinator: Coordinator{
    var finishDelegate: CoordinatorFinishDelegate?
    
    var childCoordinators: [Coordinator] = []
    
    var navigationController: UINavigationController
    private let factory: WorkoutCoordinatorFactory
    
    
    //Container
    
    init(_ navigationController: UINavigationController, factory: WorkoutCoordinatorFactory) {
        self.navigationController = navigationController
        self.factory = factory
    }
    
    
    func start() {
        let workoutVC = factory.makeWorkoutVC()
        
        workoutVC.didSendEventClosure = {[weak self] event in
            self?.handle(event)
        }
        workoutVC.navigationItem.largeTitleDisplayMode = .always
        
        navigationController.setViewControllers([workoutVC], animated: false)
    }
    
    
    private func handle(_ event: WorkoutEvent){
        switch event{
        case .startEmptyWorkout:
            self.showActiveWorkout()
        case .presentRoutine(id: let id):
            self.showRoutineDetail(for: id)
        case .createRoutine:
            self.showRoutineEditor(for: RoutineDomainModel())
        }
    }
    
    private func showRoutineDetail(for id: String){
        let detailCoordinator = factory.makeRoutineDetailCoordinator(navigationController: navigationController, routineID: id)
        detailCoordinator.finishDelegate = self
        
        childCoordinators.append(detailCoordinator)
        detailCoordinator.start()
    }
    
    private func showActiveWorkout(){
        let modalNav = UINavigationController()
        modalNav.modalPresentationStyle = .fullScreen
        
        let sessionCoordionator = factory.makeWorkoutSessionCoordinator(navigationController: modalNav, workoutId: nil)
        sessionCoordionator.finishDelegate = self
        
        childCoordinators.append(sessionCoordionator)
        sessionCoordionator.start()
        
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

extension WorkoutCoordinator: CoordinatorFinishDelegate{
    func coordinatorDidFinish(childCoordinator: Coordinator) {
        childCoordinators = childCoordinators.filter { $0 !== childCoordinator }
       
    }
    
    
}
