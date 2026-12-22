//
//  ExerciseListVC.swift
//  Stax
//
//  Created by Rovshan Rasulov on 10.12.25.
//

import UIKit
import Combine

class ExerciseListVC: UIViewController {
    //MARK: - Diffable DataSource Types
    enum Section: String{
        case main
    }
    
    // Typealiases
    typealias DataSource = UITableViewDiffableDataSource<Section, String>
    typealias Snapshot = NSDiffableDataSourceSnapshot<Section, String>
    
    //Internal Properties
    var didSendEventClosure: ((ExerciseListEvent) -> Void)?
    var viewModel: ExerciseListVM
    
    init(viewModel: ExerciseListVM){
        self.viewModel = viewModel
        
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    //Private Properties
    private var cancellables: Set<AnyCancellable> = []
    private var dataSource: DataSource!
    private var allExercises: [ExerciseDomainModel] = []
    
    
    //ContentView
    let contentView = ExerciseListView()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        configureDataSource()
        bindVM()
        setupDelegate()
    }
    
    override func loadView() {
        self.view = contentView
    }
    
    private func setupUI() {
        view.backgroundColor = .systemBackground
        
        setupNavbar()
    }
    
    
    private func setupDelegate(){
        contentView.tableView.delegate = self
        contentView.searchBar.delegate = self
    }
    
    //MARK: - Diffable DataSource Configuration
    private func configureDataSource(){
        dataSource = DataSource(tableView: contentView.tableView, cellProvider: { [weak self] (tableView, indexPath, id) -> UITableViewCell? in
            guard let self else {return nil}
            
            guard let exercise = self.allExercises.first(where: { $0.id == id }) else {
                return ExerciseListCell()
            }
            
            
            let cell = tableView.dequeueReusableCell(withIdentifier: ExerciseListCell.reuseIdentifier, for: indexPath) as? ExerciseListCell
            cell?.configure(with: exercise)
            return cell
        })
    }
    
    //MARK: - BindingVM
    private func bindVM(){
        viewModel.input.viewDidLoad.send()
        
        viewModel.output.exerciseList
            .receive(on: DispatchQueue.main)
            .sink { [weak self] exercise in
                guard let self else {return}
                
                self.allExercises = exercise
                
                print("exercises: \(exercise.count)")
                
                var snapshot = Snapshot()
                snapshot.appendSections([.main])
                
                let ids = exercise.map {$0.id}
                snapshot.appendItems(ids, toSection: .main)
                
                self.dataSource.apply(snapshot, animatingDifferences: true)
            }
            .store(in: &cancellables)
        
        viewModel.output.navigationEvent
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.didSendEventClosure?(event)
            }
            .store(in: &cancellables)
    }
}


//MARK: - TableViewDelegate
extension ExerciseListVC: UITableViewDelegate{
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        
        viewModel.input.didSelectRow.send(indexPath.row)
    }
}

//MARK: - SearchBarDelegate
extension ExerciseListVC: UISearchBarDelegate{
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        viewModel.input.searchTrigger.send(searchText)
    }
    
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }
}



//MARK: - NavigationBarItems
extension ExerciseListVC {
    private func setupNavbar(){
        title = "Add Exercise"
        
        let leftCancelButton = UIBarButtonItem(title:
                                                "cancel",
                                               style: .plain,
                                               target: self,
                                               action:  #selector(handleCancel)
        )
        
        if #available(iOS 26.0, *) {
            leftCancelButton.hidesSharedBackground = true
        }
        
        navigationItem.leftBarButtonItem = leftCancelButton
    }
    
    
    @objc private func handleCancel(){
        didSendEventClosure?(.cancel)
    }
}
