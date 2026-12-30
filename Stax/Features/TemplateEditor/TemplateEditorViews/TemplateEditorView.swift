//
//  TemplateEditorView.swift
//  Stax
//

import UIKit
import SnapKit

final class TemplateEditorView: UIView {
    var didTapAddButton: (() -> Void)?
    
    let nameTextField: StaxTextField = {
        let textField = StaxTextField(type: .username, placeholderText: "Template name")
        textField.font = .systemFont(ofSize: 20, weight: .semibold)
        textField.autocapitalizationType = .words
        textField.returnKeyType = .done
        return textField
    }()
    
    let tableView: UITableView = {
        let tableView = UITableView()
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.allowsSelection = false
        tableView.keyboardDismissMode = .onDrag
        tableView.register(TemplateEditorCell.self, forCellReuseIdentifier: TemplateEditorCell.reuseIdentifier)
        return tableView
    }()
    
    private let emptyLabel: UILabel = {
        let label = UILabel()
        label.text = "Add the exercises you want to do."
        label.font = .systemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()
    
    private let addButton = StaxButton(title: "Add Exercise", systemImage: "plus")
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        
        addButton.addTarget(self, action: #selector(didTapButton), for: .touchUpInside)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupUI() {
        backgroundColor = .systemBackground
        addSubview(nameTextField)
        addSubview(tableView)
        addSubview(addButton)
        
        nameTextField.snp.makeConstraints { make in
            make.top.equalTo(safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalToSuperview().inset(16)
            make.height.equalTo(48)
        }
        
        tableView.snp.makeConstraints { make in
            make.top.equalTo(nameTextField.snp.bottom).offset(12)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(addButton.snp.top).offset(-12)
        }
        
        addButton.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(16)
            make.bottom.equalTo(keyboardLayoutGuide.snp.top).offset(-12)
            make.height.equalTo(50)
        }
    }
    
    func showEmptyState(_ isEmpty: Bool) {
        tableView.backgroundView = isEmpty ? emptyLabel : nil
    }
    
    @objc private func didTapButton() {
        didTapAddButton?()
    }
}
