//
//  WorkoutVC.swift
//  Stax
//
//  Created by Rovshan Rasulov on 28.11.25.
//

import UIKit
import Combine

class WorkoutVC: UIViewController {
    //MARK: - Diffable Data Source
    nonisolated enum Section: Hashable, Sendable {
        case routines
    }
    
    typealias DataSource = UITableViewDiffableDataSource<Section, RoutinePresentationItem>
    typealias Snapshot = NSDiffableDataSourceSnapshot<Section, RoutinePresentationItem>
    
    var didSendEventClosure: ((WorkoutEvent) -> Void)?
    
    private let viewModel: WorkoutViewModel
    private var contentView = WorkoutView()
    private var dataSource: DataSource!
    private var cancellables: Set<AnyCancellable> = []
    
    init(viewModel: WorkoutViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupLeftAlignedNavigationTitle(with: "Workout")
        setupCreateButton()
        
        bindEvent()
        setupTableView()
        bindViewModel()
    }
    
    override func loadView() {
        self.view = contentView
    }
    
    private func bindEvent(){
        contentView.didTapStartButton = { [weak self] in
            self?.didSendEventClosure?(.startEmptyWorkout)
        }
    }
    
    private func setupCreateButton(){
        let button = UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in
            self?.didSendEventClosure?(.createRoutine)
        })
        button.accessibilityLabel = "New Routine"
        navigationItem.rightBarButtonItem = button
    }
    
    private func setupTableView(){
        contentView.tableView.delegate = self
        
        dataSource = DataSource(tableView: contentView.tableView) { tableView, indexPath, item in
            let cell = tableView.dequeueReusableCell(withIdentifier: RoutineTableViewCell.reuseIdentifier, for: indexPath) as! RoutineTableViewCell
            cell.configure(with: item)
            return cell
        }
    }
    
    private func bindViewModel(){
        viewModel.output.routines
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in
                self?.updateSnapshot(with: items)
            }
            .store(in: &cancellables)
        
        viewModel.input.viewDidLoad.send()
    }
    
    //MARK: - Update Snapshot
    private func updateSnapshot(with items: [RoutinePresentationItem]) {
        var snapshot = Snapshot()
        
        if !items.isEmpty {
            snapshot.appendSections([.routines])
            snapshot.appendItems(items, toSection: .routines)
        }
        
        contentView.showEmptyState(items.isEmpty)
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }
}


extension WorkoutVC: UITableViewDelegate{
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        RoutineSectionHeaderView()
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        didSendEventClosure?(.presentRoutine(id: item.id))
    }
}
