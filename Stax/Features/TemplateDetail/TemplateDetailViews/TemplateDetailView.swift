//
//  TemplateDetailView.swift
//  Stax
//

import UIKit
import SnapKit

final class TemplateDetailView: UIView {
    var didTapStartButton: (() -> Void)?
    
    let countsLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = .secondaryLabel
        return label
    }()
    
    let tableView: UITableView = {
        let tableView = UITableView()
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.allowsSelection = false
        tableView.register(TemplateExerciseCell.self, forCellReuseIdentifier: TemplateExerciseCell.reuseIdentifier)
        return tableView
    }()
    
    private let startButton = StaxButton(title: "Start Workout", systemImage: "play.fill")
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        
        startButton.addTarget(self, action: #selector(didTapButton), for: .touchUpInside)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupUI() {
        backgroundColor = .systemBackground
        addSubview(countsLabel)
        addSubview(tableView)
        addSubview(startButton)
        
        countsLabel.snp.makeConstraints { make in
            make.top.equalTo(safeAreaLayoutGuide).offset(8)
            make.leading.trailing.equalToSuperview().inset(16)
        }
        
        tableView.snp.makeConstraints { make in
            make.top.equalTo(countsLabel.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(startButton.snp.top).offset(-12)
        }
        
        startButton.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(16)
            make.bottom.equalTo(safeAreaLayoutGuide).inset(12)
            make.height.equalTo(50)
        }
    }
    
    @objc private func didTapButton() {
        didTapStartButton?()
    }
}
