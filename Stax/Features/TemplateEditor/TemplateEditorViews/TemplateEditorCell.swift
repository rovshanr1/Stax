//
//  TemplateEditorCell.swift
//  Stax
//

import UIKit
import SnapKit

final class TemplateEditorCell: UITableViewCell {
    static let reuseIdentifier: String = "TemplateEditorCell"
    
    //Closures
    var onSetCountChanged: ((Int) -> Void)?
    var onTapRest: (() -> Void)?
    var onMove: ((Int) -> Void)?
    var onRemove: (() -> Void)?
    
    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 12
        return view
    }()
    
    private let exerciseInfoView = ExerciseInfoView()
    
    private let menuButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        button.tintColor = .label
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = "Exercise options"
        return button
    }()
    
    private let setsLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        label.textColor = .label
        return label
    }()
    
    private let setStepper: UIStepper = {
        let stepper = UIStepper()
        stepper.minimumValue = 1
        stepper.maximumValue = 99
        stepper.accessibilityLabel = "Sets"
        return stepper
    }()
    
    private let restButton: UIButton = {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "timer")
        config.imagePadding = 6
        config.baseForegroundColor = .label
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 0)
        return UIButton(configuration: config)
    }()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
        
        setStepper.addTarget(self, action: #selector(stepperChanged), for: .valueChanged)
        restButton.addTarget(self, action: #selector(restTapped), for: .touchUpInside)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupUI() {
        backgroundColor = .clear
        contentView.addSubview(cardView)
        [exerciseInfoView, menuButton, setsLabel, setStepper, restButton].forEach(cardView.addSubview)
        
        cardView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(4)
            make.leading.trailing.equalToSuperview().inset(16)
        }
        
        exerciseInfoView.snp.makeConstraints { make in
            make.top.leading.equalToSuperview().inset(12)
            make.trailing.equalTo(menuButton.snp.leading).offset(-8)
        }
        
        menuButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().inset(4)
            make.centerY.equalTo(exerciseInfoView)
            make.size.equalTo(44)
        }
        
        setStepper.snp.makeConstraints { make in
            make.top.equalTo(exerciseInfoView.snp.bottom).offset(12)
            make.leading.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().inset(12)
        }
        
        setsLabel.snp.makeConstraints { make in
            make.leading.equalTo(setStepper.snp.trailing).offset(12)
            make.centerY.equalTo(setStepper)
        }
        
        restButton.snp.makeConstraints { make in
            make.leading.greaterThanOrEqualTo(setsLabel.snp.trailing).offset(8)
            make.trailing.equalToSuperview().inset(16)
            make.centerY.equalTo(setStepper)
        }
    }
    
    func configure(with item: TemplateEditorPresentationItem) {
        exerciseInfoView.configure(title: item.exerciseName, image: item.imageURL)
        setStepper.value = Double(item.setCount)
        setsLabel.text = item.setCount == 1 ? "1 set" : "\(item.setCount) sets"
        
        restButton.configuration?.title = item.restTime > 0 ? item.restTime.formatDuration() : "Off"
        restButton.accessibilityLabel = "Rest timer"
        restButton.accessibilityValue = restButton.configuration?.title
        
        menuButton.menu = makeMenu(isFirst: item.isFirst, isLast: item.isLast)
    }
    
    private func makeMenu(isFirst: Bool, isLast: Bool) -> UIMenu {
        let up = UIAction(title: "Move Up", image: UIImage(systemName: "arrow.up"), attributes: isFirst ? .disabled : []) { [weak self] _ in
            self?.onMove?(-1)
        }
        let down = UIAction(title: "Move Down", image: UIImage(systemName: "arrow.down"), attributes: isLast ? .disabled : []) { [weak self] _ in
            self?.onMove?(1)
        }
        let remove = UIAction(title: "Remove Exercise", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.onRemove?()
        }
        return UIMenu(children: [up, down, remove])
    }
    
    @objc private func stepperChanged() {
        onSetCountChanged?(Int(setStepper.value))
    }
    
    @objc private func restTapped() {
        onTapRest?()
    }
}
