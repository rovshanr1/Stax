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
        case templates
    }
    
    typealias DataSource = UITableViewDiffableDataSource<Section, TemplatePresentationItem>
    typealias Snapshot = NSDiffableDataSourceSnapshot<Section, TemplatePresentationItem>
    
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
            self?.didSendEventClosure?(.createTemplate)
        })
        button.accessibilityLabel = "New Template"
        navigationItem.rightBarButtonItem = button
    }
    
    private func setupTableView(){
        contentView.tableView.delegate = self
        
        dataSource = DataSource(tableView: contentView.tableView) { tableView, indexPath, item in
            let cell = tableView.dequeueReusableCell(withIdentifier: TemplateTableViewCell.reuseIdentifier, for: indexPath) as! TemplateTableViewCell
            cell.configure(with: item)
            return cell
        }
    }
    
    private func bindViewModel(){
        viewModel.output.templates
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in
                self?.updateSnapshot(with: items)
            }
            .store(in: &cancellables)
        
        viewModel.input.viewDidLoad.send()
    }
    
    //MARK: - Update Snapshot
    private func updateSnapshot(with items: [TemplatePresentationItem]) {
        var snapshot = Snapshot()
        
        if !items.isEmpty {
            snapshot.appendSections([.templates])
            snapshot.appendItems(items, toSection: .templates)
        }
        
        contentView.showEmptyState(items.isEmpty)
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }
}


extension WorkoutVC: UITableViewDelegate{
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        TemplateSectionHeaderView()
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        
        guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
        didSendEventClosure?(.presentTemplate(id: item.id))
    }
}
