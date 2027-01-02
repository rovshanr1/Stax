//
//  RoutineDetailVC.swift
//  Stax
//

import UIKit
import Combine

final class RoutineDetailVC: UIViewController {
    //MARK: - Diffable Data Source
    nonisolated enum Section: Hashable, Sendable {
        case exercises
    }
    
    typealias DataSource = UITableViewDiffableDataSource<Section, RoutineExercisePresentationItem>
    typealias Snapshot = NSDiffableDataSourceSnapshot<Section, RoutineExercisePresentationItem>
    
    var didSendEventClosure: ((RoutineDetailEvent) -> Void)?
    
    private let viewModel: RoutineDetailVM
    private let contentView = RoutineDetailView()
    private var dataSource: DataSource!
    private var cancellables: Set<AnyCancellable> = []
    
    init(viewModel: RoutineDetailVM) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    //MARK: - Lifecycle
    override func loadView() {
        self.view = contentView
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        
        setupMenu()
        configureDataSource()
        bindEvent()
        bindViewModel()
    }
    
    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if parent == nil {
            didSendEventClosure?(.dismiss)
        }
    }
    
    //MARK: - Setup
    private func setupMenu() {
        let edit = UIAction(title: "Edit Routine", image: UIImage(systemName: "pencil")) { [weak self] _ in
            self?.viewModel.input.didTapEdit.send()
        }
        let delete = UIAction(title: "Delete Routine", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.confirmDeletion()
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: UIMenu(children: [edit, delete]))
        item.accessibilityLabel = "Routine options"
        navigationItem.rightBarButtonItem = item
    }
    
    private func configureDataSource() {
        dataSource = DataSource(tableView: contentView.tableView) { tableView, indexPath, item in
            let cell = tableView.dequeueReusableCell(withIdentifier: RoutineExerciseCell.reuseIdentifier, for: indexPath) as! RoutineExerciseCell
            cell.configure(with: item)
            return cell
        }
    }
    
    private func bindEvent() {
        contentView.didTapStartButton = { [weak self] in
            self?.viewModel.input.didTapStart.send()
        }
    }
    
    private func bindViewModel() {
        viewModel.output.title
            .sink { [weak self] in self?.title = $0 }
            .store(in: &cancellables)
        
        viewModel.output.countsText
            .sink { [weak self] in self?.contentView.countsLabel.text = $0 }
            .store(in: &cancellables)
        
        viewModel.output.exercises
            .sink { [weak self] items in self?.updateSnapshot(with: items) }
            .store(in: &cancellables)
        
        viewModel.output.startWorkoutEvent
            .sink { [weak self] in self?.didSendEventClosure?(.startWorkout($0)) }
            .store(in: &cancellables)
        
        viewModel.output.editRoutineEvent
            .sink { [weak self] in self?.didSendEventClosure?(.editRoutine($0)) }
            .store(in: &cancellables)
        
        viewModel.output.routineDeletedEvent
            .sink { [weak self] in self?.didSendEventClosure?(.routineDeleted) }
            .store(in: &cancellables)
        
        viewModel.output.errorMessage
            .sink { [weak self] message in
                guard let self else { return }
                AlertManager.showErrorAlert(on: self, message: message)
            }
            .store(in: &cancellables)
    }
    
    private func confirmDeletion() {
        AlertManager.showConfirmationAlert(on: self,
                                           title: "Delete Routine?",
                                           message: "Workouts you started from it are kept.",
                                           confirmTitle: "Delete",
                                           cancelTitle: "Cancel") { [weak self] in
            self?.viewModel.input.deleteRoutine.send()
        }
    }
    
    //MARK: - Update Snapshot
    private func updateSnapshot(with items: [RoutineExercisePresentationItem]) {
        var snapshot = Snapshot()
        snapshot.appendSections([.exercises])
        snapshot.appendItems(items, toSection: .exercises)
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }
}
