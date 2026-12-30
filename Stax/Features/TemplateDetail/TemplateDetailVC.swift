//
//  TemplateDetailVC.swift
//  Stax
//

import UIKit
import Combine

final class TemplateDetailVC: UIViewController {
    //MARK: - Diffable Data Source
    nonisolated enum Section: Hashable, Sendable {
        case exercises
    }
    
    typealias DataSource = UITableViewDiffableDataSource<Section, TemplateExercisePresentationItem>
    typealias Snapshot = NSDiffableDataSourceSnapshot<Section, TemplateExercisePresentationItem>
    
    var didSendEventClosure: ((TemplateDetailEvent) -> Void)?
    
    private let viewModel: TemplateDetailVM
    private let contentView = TemplateDetailView()
    private var dataSource: DataSource!
    private var cancellables: Set<AnyCancellable> = []
    
    init(viewModel: TemplateDetailVM) {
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
        let edit = UIAction(title: "Edit Template", image: UIImage(systemName: "pencil")) { [weak self] _ in
            self?.viewModel.input.didTapEdit.send()
        }
        let delete = UIAction(title: "Delete Template", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.confirmDeletion()
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: UIMenu(children: [edit, delete]))
        item.accessibilityLabel = "Template options"
        navigationItem.rightBarButtonItem = item
    }
    
    private func configureDataSource() {
        dataSource = DataSource(tableView: contentView.tableView) { tableView, indexPath, item in
            let cell = tableView.dequeueReusableCell(withIdentifier: TemplateExerciseCell.reuseIdentifier, for: indexPath) as! TemplateExerciseCell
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
        
        viewModel.output.editTemplateEvent
            .sink { [weak self] in self?.didSendEventClosure?(.editTemplate($0)) }
            .store(in: &cancellables)
        
        viewModel.output.templateDeletedEvent
            .sink { [weak self] in self?.didSendEventClosure?(.templateDeleted) }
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
                                           title: "Delete Template?",
                                           message: "Workouts you started from it are kept.",
                                           confirmTitle: "Delete",
                                           cancelTitle: "Cancel") { [weak self] in
            self?.viewModel.input.deleteTemplate.send()
        }
    }
    
    //MARK: - Update Snapshot
    private func updateSnapshot(with items: [TemplateExercisePresentationItem]) {
        var snapshot = Snapshot()
        snapshot.appendSections([.exercises])
        snapshot.appendItems(items, toSection: .exercises)
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }
}
