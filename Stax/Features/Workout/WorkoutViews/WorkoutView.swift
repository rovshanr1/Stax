//
//  WorkoutView.swift
//  Stax
//
//  Created by Rovshan Rasulov on 02.12.25.
//

import UIKit
import SnapKit

class WorkoutView: UIView {
    var didTapStartButton: (() -> Void)?
    
    var tableView: UITableView = {
        let tableView = UITableView()
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.sectionHeaderTopPadding = 0
        tableView.register(TemplateTableViewCell.self, forCellReuseIdentifier: TemplateTableViewCell.reuseIdentifier)
        return tableView
    }()

    private let emptyStateView = TemplateEmptyStateView()

   override init(frame: CGRect) {
       super.init(frame: frame)
       setuptableHeaderView()
       setupTableView()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setuptableHeaderView(){
        let header = TableViewHeader(frame: CGRect(x: 0, y: 0, width: frame.width, height: 60))
        
        header.onTapEmptyWorkout = { [weak self] in
            self?.didTapStartButton?()
        }
        
        tableView.tableHeaderView = header
    }
    
    private func setupTableView(){
        addSubview(tableView)
        
        tableView.snp.makeConstraints { (make) in
            make.edges.equalToSuperview()
        }
    }
    
    func showEmptyState(_ isEmpty: Bool) {
        tableView.backgroundView = isEmpty ? emptyStateView : nil
    }
}
