//
//  ScrollableWeekHeaderView.swift
//  KVKCalendar
//
//  Created by Sergei Kviatkovskii on 3/27/22.
//

#if os(iOS)

import UIKit

final class ScrollableWeekHeaderTitleView: UIView {
        
    var style: Style? {
        didSet {
            if let item = style {
                titleLabel.textAlignment = item.headerScroll.titleDateAlignment
                titleLabel.textColor = item.headerScroll.titleDateColor
                titleLabel.font = item.headerScroll.titleDateFont
                accessoryView.image = item.headerScroll.titleDateAccessoryImage?.withRenderingMode(.alwaysTemplate)
                accessoryView.tintColor = item.headerScroll.titleDateColor
                accessoryView.isHidden = accessoryView.image == nil
                setNeedsLayout()
            }
        }
    }
    
    var date: Date? {
        didSet {
            if let dt = date, let item = style {
                titleLabel.text = dt.titleForLocale(item.locale, formatter: item.headerScroll.titleFormatter)
                accessibilityLabel = titleLabel.text
                setNeedsLayout()
                if let oldDate = oldValue {
                    animateTitleIfNeeded(isPreviousDate: dt < oldDate)
                }
            }
        }
    }
    
    /// the title and the accessory, moved together by the title animation
    private let contentView = UIView()
    
    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.adjustsFontSizeToFitWidth = true
        return lbl
    }()
    
    private let accessoryView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.isHidden = true
        return view
    }()
    
    private let accessorySpacing: CGFloat = 4
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.frame = bounds
        contentView.addSubview(titleLabel)
        contentView.addSubview(accessoryView)
        addSubview(contentView)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        // not the frame, which is undefined while the title animation transforms the view
        contentView.bounds = CGRect(origin: .zero, size: bounds.size)
        contentView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        guard accessoryView.image != nil else {
            titleLabel.frame = bounds
            return
        }
        
        // the accessory follows the title, and both are aligned like the title
        let side = min(titleLabel.font.capHeight + 4, bounds.height)
        let accessoryWidth = side + accessorySpacing
        let titleWidth = min(titleLabel.sizeThatFits(bounds.size).width, max(bounds.width - accessoryWidth, 0))
        let totalWidth = titleWidth + accessoryWidth
        let originX: CGFloat
        switch titleLabel.textAlignment {
        case .center:
            originX = (bounds.width - totalWidth) / 2
        case .right:
            originX = bounds.width - totalWidth
        default:
            originX = 0
        }
        titleLabel.frame = CGRect(x: originX, y: 0, width: titleWidth, height: bounds.height)
        accessoryView.frame = CGRect(x: titleLabel.frame.maxX + accessorySpacing,
                                     y: (bounds.height - side) / 2,
                                     width: side, height: side)
    }
    
    private func animateTitleIfNeeded(isPreviousDate: Bool) {
        if style?.headerScroll.isAnimateTitleDate == true {
            let value: CGFloat
            if isPreviousDate {
                value = -40
            } else {
                value = 40
            }
            contentView.transform = CGAffineTransform(translationX: value, y: 0)
            UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseInOut, animations: {
                self.contentView.transform = CGAffineTransform.identity
            })
        }
    }
    
}

#endif
