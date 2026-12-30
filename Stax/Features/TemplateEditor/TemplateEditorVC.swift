//
//  TemplateEditorVC.swift
//  Stax
//

import UIKit
import Combine

final class TemplateEditorVC: UIViewController {
    //MARK: - Diffable Data Source
    nonisolated enum Section: Hashable, Sendable {
        case exercises
    }
    
    /// Rows are identified by ID, so changing a value updates the row in place
    typealias DataSource = UITableViewDiffableDataSource<Section, String>
    typealias Snapshot = NSDiffableDataSourceSnapshot<Section, String>
    
    var didSendEventClosure: ((TemplateEditorEvent) -> Void)?
    
    private let viewModel: TemplateEditorVM
    private let contentView = TemplateEditorView()
    private var dataSource: DataSource!
    private var cancellables: Set<AnyCancellable> = []
    
    private lazy var saveButton = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))
    
    init(viewModel: TemplateEditorVM) {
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
        
        title = viewModel.output.title
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationItem.rightBarButtonItem = saveButton
        
        contentView.nameTextField.text = viewModel.output.initialName
        contentView.nameTextField.delegate = self
        
        configureDataSource()
        bindEvent()
        bindViewModel()
    }
    
    //MARK: - Setup
    private func configureDataSource() {
        dataSource = DataSource(tableView: contentView.tableView) { [weak self] tableView, indexPath, id in
            let cell = tableView.dequeueReusableCell(withIdentifier: TemplateEditorCell.reuseIdentifier, for: indexPath) as! TemplateEditorCell
            
            guard let self, let item = viewModel.output.exercises.value.first(where: { $0.id == id }) else { return cell }
            cell.configure(with: item)
            
            cell.onSetCountChanged = { [weak self] count in
                self?.viewModel.input.changeSetCount.send((id, count))
            }
            cell.onTapRest = { [weak self] in
                self?.showRestTime(for: id)
            }
            cell.onMove = { [weak self] offset in
                self?.viewModel.input.moveExercise.send((id, offset))
            }
            cell.onRemove = { [weak self] in
                self?.viewModel.input.removeExercise.send(id)
            }
            return cell
        }
        dataSource.defaultRowAnimation = .fade
    }
    
    private func bindEvent() {
        contentView.nameTextField.addTarget(self, action: #selector(nameChanged), for: .editingChanged)
        
        contentView.didTapAddButton = { [weak self] in
            guard let self else { return }
            view.endEditing(true)
            didSendEventClosure?(.addExercise(onSelected: { [weak self] exercise in
                self?.viewModel.input.addExercise.send(exercise)
            }))
        }
    }
    
    private func bindViewModel() {
        viewModel.output.exercises
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in self?.updateSnapshot(with: items) }
            .store(in: &cancellables)
        
        viewModel.output.canSave
            .sink { [weak self] in self?.saveButton.isEnabled = $0 }
            .store(in: &cancellables)
        
        viewModel.output.closeEvent
            .sink { [weak self] in self?.didSendEventClosure?(.close) }
            .store(in: &cancellables)
        
        viewModel.output.confirmDiscardEvent
            .sink { [weak self] in self?.confirmDiscard() }
            .store(in: &cancellables)
        
        viewModel.output.errorMessage
            .sink { [weak self] message in
                guard let self else { return }
                AlertManager.showErrorAlert(on: self, message: message)
            }
            .store(in: &cancellables)
    }
    
    //MARK: - Actions
    @objc private func nameChanged() {
        viewModel.input.changeName.send(contentView.nameTextField.text ?? "")
    }
    
    @objc private func saveTapped() {
        view.endEditing(true)
        viewModel.input.didTapSave.send()
    }
    
    @objc private func cancelTapped() {
        view.endEditing(true)
        viewModel.input.didTapCancel.send()
    }
    
    private func confirmDiscard() {
        AlertManager.showConfirmationAlert(on: self,
                                           title: "Discard Changes?",
                                           message: "Your changes to this template will be lost.",
                                           confirmTitle: "Discard",
                                           cancelTitle: "Keep Editing") { [weak self] in
            self?.didSendEventClosure?(.close)
        }
    }
    
    private func showRestTime(for id: String) {
        guard let item = viewModel.output.exercises.value.first(where: { $0.id == id }) else { return }
        view.endEditing(true)
        
        let sheet = RestTimePickerSheet(exerciseName: item.exerciseName, initialDuration: item.restTime)
        sheet.modalPresentationStyle = .pageSheet
        
        if let sheetController = sheet.sheetPresentationController {
            sheetController.detents = [.medium()]
            sheetController.prefersGrabberVisible = true
        }
        
        sheet.onDurationSelected = { [weak self] duration in
            self?.viewModel.input.changeRestTime.send((id, duration))
        }
        
        present(sheet, animated: true)
    }
    
    //MARK: - Update Snapshot
    private func updateSnapshot(with items: [TemplateEditorPresentationItem]) {
        let ids = items.map(\.id)
        let shownIDs = Set(dataSource.snapshot().itemIdentifiers)
        
        var snapshot = Snapshot()
        snapshot.appendSections([.exercises])
        snapshot.appendItems(ids, toSection: .exercises)
        snapshot.reconfigureItems(ids.filter(shownIDs.contains))
        
        contentView.showEmptyState(items.isEmpty)
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }
}

extension TemplateEditorVC: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
