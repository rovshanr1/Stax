//
//  HomeUiView.swift
//  Stax
//
//  Created by Rovshan Rasulov on 02.12.25.
//

import UIKit
import SnapKit

class HomeUIView: UIView {
    var headerMoreButtonOnTap: (() -> Void)?
    
    lazy var collectionView: UICollectionView = {
        
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        collectionView.backgroundColor = .systemGroupedBackground
        
        
        return collectionView
    }()
    
    let uploadStatusView = UploadStatusView()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground
        
        setupUI()
        
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupUI(){
        addSubview(collectionView)
        collectionView.snp.makeConstraints { (make) in
            make.edges.equalToSuperview()
        }
        
        addSubview(uploadStatusView)
        uploadStatusView.snp.makeConstraints { (make) in
            make.top.equalTo(safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
        }
    }
    
    func configureUploadStatus(_ status: UploadStatus) {
        uploadStatusView.configure(status)
        
        // The message is taller than the line, so the list moves down to stay readable
        let inset = uploadStatusView.isShowingMessage ? UploadStatusView.messageHeight : 0
        guard collectionView.contentInset.top != inset else { return }
        
        let isAtTop = collectionView.contentOffset.y <= -collectionView.adjustedContentInset.top
        collectionView.contentInset.top = inset
        if isAtTop {
            collectionView.contentOffset.y = -collectionView.adjustedContentInset.top
        }
    }
    
    func updateCollectionViewLayout(_ layout: UICollectionViewLayout) {
        collectionView.setCollectionViewLayout(layout, animated: false)
    }
}
