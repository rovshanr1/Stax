//
//  WorkoutVM.swift
//  Stax
//
//  Created by Rovshan Rasulov on 01.12.25.
//

import Foundation
import Combine

final class WorkoutViewModel {
    //MARK: - I/O Structs
    struct Input{
        let viewDidLoad: PassthroughSubject<Void, Never>
    }
    
    struct Output{
        let routines: CurrentValueSubject<[RoutinePresentationItem]?, Never>
    }
    
    //MARK: - Properties
    let input: Input
    let output: Output
    
    private let routineRepo: RoutineRepositoryProtocol
    private var cancellables = Set<AnyCancellable>()
    
    init(routineRepo: RoutineRepositoryProtocol) {
        self.routineRepo = routineRepo
        
        self.input = .init(viewDidLoad: .init())
        self.output = .init(routines: .init(nil))
        
        transform()
    }
    
    //MARK: - Transform Method
    private func transform() {
        input.viewDidLoad
            .sink { [weak self] in
                self?.routineRepo.fetchRoutines()
            }
            .store(in: &cancellables)
        
        routineRepo.routinePublisher
            .compactMap { $0 }
            .map { routines in
                routines.map { routine in
                    RoutinePresentationItem(
                        id: routine.id,
                        name: routine.name,
                        exerciseNames: routine.exercises.map { $0.exercise?.name ?? "Unknown Exercise" }.joined(separator: ", "),
                        countsText: routine.countsText
                    )
                }
            }
            .sink { [weak self] items in
                self?.output.routines.send(items)
            }
            .store(in: &cancellables)
    }
}
