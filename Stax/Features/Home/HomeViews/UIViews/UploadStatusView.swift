//
//  UploadStatusView.swift
//  Stax
//

import UIKit
import SnapKit

/// A thin moving line while workouts are uploading, and a message with a retry button if some are left
final class UploadStatusView: UIView {
    static let messageHeight: CGFloat = 44
    private static let lineHeight: CGFloat = 3
    
    var retryButtonTapped: (() -> Void)?
    
    var isShowingMessage: Bool { !messageStack.isHidden }
    
    private let lineView: UIView = {
        let view = UIView()
        view.clipsToBounds = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Uploading workouts"
        return view
    }()
    
    private let segmentView: UIView = {
        let view = UIView()
        view.backgroundColor = .activeItems
        view.layer.cornerRadius = UploadStatusView.lineHeight / 2
        return view
    }()
    
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14, weight: .regular)
        label.textColor = .secondaryLabel
        return label
    }()
    
    private let retryButton: UIButton = {
        var config = UIButton.Configuration.plain()
        config.title = "Retry"
        config.baseForegroundColor = .activeItems
        
        let button = UIButton()
        button.configuration = config
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }()
    
    private lazy var messageStack: UIStackView = {
        let stackView = UIStackView(arrangedSubviews: [messageLabel, retryButton])
        stackView.axis = .horizontal
        stackView.alignment = .center
        return stackView
    }()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        configure(.idle)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupUI() {
        addSubview(messageStack)
        addSubview(lineView)
        lineView.addSubview(segmentView)
        
        snp.makeConstraints { make in
            make.height.equalTo(Self.messageHeight)
        }
        
        lineView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(Self.lineHeight)
        }
        
        messageStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalToSuperview().inset(16)
            make.trailing.equalToSuperview().inset(4)
        }
        
        retryButton.addTarget(self, action: #selector(handleRetry), for: .touchUpInside)
    }
    
    func configure(_ status: UploadStatus) {
        lineView.isHidden = status != .uploading
        messageStack.isHidden = true
        backgroundColor = .clear
        // Only the retry button may take touches from the list below
        isUserInteractionEnabled = false
        
        if case .waiting(let count) = status {
            messageLabel.text = count == 1 ? "1 workout not backed up" : "\(count) workouts not backed up"
            messageStack.isHidden = false
            backgroundColor = .systemGroupedBackground
            isUserInteractionEnabled = true
        }
        
        setNeedsLayout()
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        let width = bounds.width * 0.3
        segmentView.frame = CGRect(x: 0, y: 0, width: width, height: Self.lineHeight)
        animateLine(segmentWidth: width)
    }
    
    private func animateLine(segmentWidth: CGFloat) {
        segmentView.layer.removeAllAnimations()
        guard !lineView.isHidden else { return }
        
        let animation = CABasicAnimation(keyPath: "transform.translation.x")
        animation.fromValue = -segmentWidth
        animation.toValue = bounds.width
        animation.duration = 1.2
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // Otherwise the line would stand still after returning from the background
        animation.isRemovedOnCompletion = false
        segmentView.layer.add(animation, forKey: "progress")
    }
    
    @objc private func handleRetry() {
        retryButtonTapped?()
    }
}
