//
//  TemplateExerciseCell.swift
//  Stax
//

import UIKit
import SnapKit

final class TemplateExerciseCell: UITableViewCell {
    static let reuseIdentifier: String = "TemplateExerciseCell"
    
    private let exerciseInfoView = ExerciseInfoView()
    
    private let setsLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        label.textColor = .label
        label.textAlignment = .right
        return label
    }()
    
    private let restLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        label.textColor = .secondaryLabel
        label.textAlignment = .right
        return label
    }()
    
    private lazy var detailStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [setsLabel, restLabel])
        stack.axis = .vertical
        stack.spacing = 2
        return stack
    }()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupUI() {
        backgroundColor = .clear
        contentView.addSubview(exerciseInfoView)
        contentView.addSubview(detailStackView)
        
        // Long exercise names wrap instead of pushing the numbers out
        [setsLabel, restLabel].forEach {
            $0.setContentCompressionResistancePriority(.required, for: .horizontal)
            $0.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        }
        
        exerciseInfoView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(8)
            make.leading.equalToSuperview().inset(16)
        }
        
        detailStackView.snp.makeConstraints { make in
            make.leading.equalTo(exerciseInfoView.snp.trailing).offset(12)
            make.trailing.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
        }
    }
    
    func configure(with item: TemplateExercisePresentationItem) {
        exerciseInfoView.configure(title: item.exerciseName, image: item.imageURL)
        setsLabel.text = item.setsText
        restLabel.text = item.restText
        restLabel.isHidden = item.restText == nil
    }
}
