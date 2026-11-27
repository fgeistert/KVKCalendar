//
//  AllDayView.swift
//  KVKCalendar
//
//  Created by Sergei Kviatkovskii on 20.05.2021.
//

#if os(iOS)

import UIKit

final class AllDayView: UIView {
    
    struct PrepareEvents {
        let events: [Event]
        let date: Date?
        let xOffset: CGFloat
        let width: CGFloat
    }
    
    struct Parameters {
        let date: Date
        let prepareEvents: [PrepareEvents]
        let type: CalendarType
        var style: Style
        weak var delegate: TimelineDelegate?
    }
    
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 0
        label.tag = 123
        return label
    }()
    
    private let scrollView = UIScrollView()
    private let linePoints: [CGPoint]
    private var params: Parameters
    private weak var dataSource: DisplayDataSource?

    let items: [[AllDayEvent]]
    
    init(parameters: Parameters, frame: CGRect, dataSource: DisplayDataSource?) {
        self.params = parameters
        self.items = parameters.prepareEvents.compactMap { item -> [AllDayEvent] in
            item.events.compactMap { AllDayEvent(date: $0.start, event: $0, xOffset: item.xOffset, width: item.width) }
        }
        self.linePoints = parameters.prepareEvents.compactMap({ CGPoint(x: $0.xOffset, y: 0) })
        self.dataSource = dataSource
        super.init(frame: frame)
        scrollView.tag = 123
        scrollView.kvkDisableScrollEdgeEffects()
        setUI()
        addSelectDaysGestures()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func calculateFrame(index: Int, countEvents: Int, width: CGFloat, height: CGFloat) -> CGRect {
        var newSize: CGSize
        var newPoint: CGPoint
        let newY = height * CGFloat(index / 2)
        let newWidth = width * 0.5
        
        if countEvents == (index + 1) {
            newSize = CGSize(width: index % 2 == 0 ? width : newWidth, height: height)
            newPoint = CGPoint(x: index % 2 == 0 ? 0 : newWidth, y: newY)
        } else if index % 2 == 0 {
            newSize = CGSize(width: newWidth, height: height)
            newPoint = CGPoint(x: 0, y: newY)
        } else {
            newSize = CGSize(width: newWidth, height: height)
            newPoint = CGPoint(x: newWidth, y: newY)
        }
        
        newSize.width -= params.style.allDay.offsetWidth
        newSize.height -= params.style.allDay.offsetHeight
        newPoint.y += 1
        
        return CGRect(origin: newPoint, size: newSize)
    }
    
    private func setupView() {
        backgroundColor = params.style.allDay.backgroundColor
        subviews.filter { $0.tag == 123 }.forEach { $0.removeFromSuperview() }
        
        titleLabel.frame = CGRect(x: params.style.allDay.offsetX, y: 0,
                                  width: leftOffsetWithAdditionalTime - params.style.allDay.offsetX,
                                  height: params.style.allDay.height)
        titleLabel.font = params.style.allDay.fontTitle
        titleLabel.textColor = params.style.allDay.titleColor
        titleLabel.textAlignment = params.style.allDay.titleAlignment
        titleLabel.text = params.style.allDay.titleText
                
        let x = titleLabel.frame.width + titleLabel.frame.origin.x
        let scrollFrame = CGRect(origin: CGPoint(x: x, y: 0),
                                 size: CGSize(width: bounds.size.width - x, height: bounds.size.height))
        
        let maxItems = CGFloat(items.max(by: { $0.count < $1.count })?.count ?? 0)
        scrollView.frame = scrollFrame
        
        switch params.type {
        case .day:
            scrollView.contentSize = CGSize(width: scrollFrame.width,
                                            height: (maxItems / 2).rounded(.up) * params.style.allDay.height)
        case .week:
            scrollView.contentSize = CGSize(width: scrollFrame.width,
                                            height: maxItems * params.style.allDay.height)
        default:
            break
        }
        
        if let customHeaderCornerView = dataSource?.dequeueAllDayCornerHeader(date: params.date,
                                                                              frame: CGRect(origin: frame.origin, size: CGSize(width: titleLabel.frame.width, height: frame.height))) {
            customHeaderCornerView.tag = 123
            addSubview(customHeaderCornerView)
        } else {
            addSubview(titleLabel)
        }
        
        if #available(iOS 26.0, *) {
            scrollView.topEdgeEffect.isHidden = true
            scrollView.leftEdgeEffect.isHidden = true
            scrollView.rightEdgeEffect.isHidden = true
            scrollView.bottomEdgeEffect.isHidden = true
        }
        
        addSubview(scrollView)
    }
    
    private func createEventViews() {
        switch params.type {
        case .day:
            if let item = items.first {
                item.enumerated().forEach { (event) in
                    let frameEvent = calculateFrame(index: event.offset,
                                                    countEvents: item.count,
                                                    width: scrollView.bounds.width,
                                                    height: params.style.allDay.height)
                    let eventView = createEventView(event: event.element.event, frame: frameEvent)
                    scrollView.addSubview(eventView)
                }
            }
        case .week:
            if params.style.allDay.isSpanningDays {
                weekSpans().forEach { span in
                    let first = span.days[0]
                    let x = span.startColumn == 0 ? 0 : first.xOffset
                    let width = span.days.reduce(0) { $0 + $1.width }
                    let frameEvent = CGRect(origin: CGPoint(x: x, y: params.style.allDay.height * CGFloat(span.row)),
                                            size: CGSize(width: width - params.style.allDay.offsetWidth,
                                                         height: params.style.allDay.height - params.style.allDay.offsetHeight))
                    let eventView = createEventView(event: first.event, frame: frameEvent)
                    scrollView.addSubview(eventView)
                }
            } else {
                items.enumerated().forEach { item in
                    item.element.enumerated().forEach { (event) in
                        let x = item.offset == 0 ? 0 : event.element.xOffset
                        let frameEvent = CGRect(origin: CGPoint(x: x, y: params.style.allDay.height * CGFloat(event.offset)),
                                                size: CGSize(width: event.element.width - params.style.allDay.offsetWidth,
                                                             height: params.style.allDay.height - params.style.allDay.offsetHeight))
                        let eventView = createEventView(event: event.element.event, frame: frameEvent)
                        scrollView.addSubview(eventView)
                    }
                }
            }
            
            if params.style.allDay.isPinned {
                linePoints.enumerated().forEach { (point) in
                    let x = point.offset == 0 ? scrollView.frame.origin.x : (point.element.x + scrollView.frame.origin.x)
                    let line = createVerticalLine(pointX: x)
                    // below the events, so a bar over several days stays whole
                    insertSubview(line, belowSubview: scrollView)
                }
            }
        default:
            break
        }
    }
    
    /// An all-day event over consecutive day columns, drawn as one bar in `row`.
    struct WeekSpan {
        let startColumn: Int
        var days: [AllDayEvent]
        var row = 0
        
        var endColumn: Int { startColumn + days.count - 1 }
    }
    
    /// Joins the days of an event that follow each other into one span, and gives every span the lowest
    /// row that is free on all of its days, so a span keeps its row across the week.
    func weekSpans() -> [WeekSpan] {
        var spans = [WeekSpan]()
        var openSpanByID = [String: Int]()
        for (column, events) in items.enumerated() {
            var nextOpen = [String: Int]()
            for day in events {
                if let index = openSpanByID[day.event.ID], spans[index].endColumn == column - 1 {
                    spans[index].days.append(day)
                    nextOpen[day.event.ID] = index
                } else {
                    spans.append(WeekSpan(startColumn: column, days: [day]))
                    nextOpen[day.event.ID] = spans.count - 1
                }
            }
            openSpanByID = nextOpen
        }
        
        var rowsEndColumn = [Int]()
        for index in spans.indices {
            if let row = rowsEndColumn.firstIndex(where: { $0 < spans[index].startColumn }) {
                spans[index].row = row
                rowsEndColumn[row] = spans[index].endColumn
            } else {
                spans[index].row = rowsEndColumn.count
                rowsEndColumn.append(spans[index].endColumn)
            }
        }
        return spans
    }
    
    // MARK: - Selecting days
    
    /// the columns where a hold began and where the finger is
    private var selection: (anchor: Int, current: Int)?
    private var selectionView: UIView?
    
    private func addSelectDaysGestures() {
        guard params.style.allDay.isEnabledSelectDays else { return }
        
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleSelectDayTap))
        tap.delegate = self
        scrollView.addGestureRecognizer(tap)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(handleSelectDaysHold))
        hold.minimumPressDuration = 0.3
        hold.delegate = self
        scrollView.addGestureRecognizer(hold)
    }
    
    @objc private func handleSelectDayTap(gesture: UITapGestureRecognizer) {
        guard let column = column(atX: gesture.location(in: scrollView).x) else { return }
        params.delegate?.didSelectAllDayDates(dates(from: column, to: column))
    }
    
    @objc private func handleSelectDaysHold(gesture: UILongPressGestureRecognizer) {
        let x = gesture.location(in: scrollView).x
        switch gesture.state {
        case .began:
            guard let column = column(atX: x) else {
                gesture.isEnabled = false
                gesture.isEnabled = true
                return
            }
            selection = (column, column)
            let view = UIView()
            view.backgroundColor = params.style.allDay.selectionColor
            view.layer.cornerRadius = params.style.allDay.eventCornersRadius.width
            view.isUserInteractionEnabled = false
            scrollView.insertSubview(view, at: 0)
            selectionView = view
            layoutSelection()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .changed:
            guard let column = column(atX: x), let current = selection, column != current.current else { return }
            selection = (current.anchor, column)
            layoutSelection()
            UISelectionFeedbackGenerator().selectionChanged()
        case .ended:
            guard let selection else { return }
            self.selection = nil
            removeSelectionView()
            params.delegate?.didSelectAllDayDates(dates(from: min(selection.anchor, selection.current),
                                                        to: max(selection.anchor, selection.current)))
        default:
            selection = nil
            removeSelectionView()
        }
    }
    
    private func layoutSelection() {
        guard let selection, let view = selectionView else { return }
        let first = params.prepareEvents[min(selection.anchor, selection.current)]
        let last = params.prepareEvents[max(selection.anchor, selection.current)]
        let x = first.xOffset
        view.frame = CGRect(x: x + 1, y: 1,
                            width: last.xOffset + last.width - x - params.style.allDay.offsetWidth,
                            height: max(scrollView.bounds.height - 2, params.style.allDay.height - params.style.allDay.offsetHeight))
    }
    
    private func removeSelectionView() {
        guard let view = selectionView else { return }
        selectionView = nil
        UIView.animate(withDuration: 0.2, animations: {
            view.alpha = 0
        }, completion: { _ in
            view.removeFromSuperview()
        })
    }
    
    /// the day column at `x` in the scroll view, the first and last taking what's left and right of them
    private func column(atX x: CGFloat) -> Int? {
        let columns = params.prepareEvents
        guard !columns.isEmpty else { return nil }
        if let index = columns.firstIndex(where: { x >= $0.xOffset && x < $0.xOffset + $0.width }) {
            return index
        }
        return x < (columns.first?.xOffset ?? 0) ? 0 : columns.count - 1
    }
    
    private func dates(from start: Int, to end: Int) -> [Date] {
        (start...end).compactMap { params.prepareEvents[$0].date.map { params.style.calendar.startOfDay(for: $0) } }
    }
    
    private func createEventView(event: Event, frame: CGRect) -> UIView {
        if let customView = dataSource?.dequeueAllDayViewEvent(event, date: event.start, frame: frame) {
            return customView
        } else {
            let eventView = AllDayEventView(style: params.style.allDay, event: event, frame: frame)
            eventView.delegate = self
            return eventView
        }
    }
    
    private func createVerticalLine(pointX: CGFloat) -> VerticalLineView {
        let frame = CGRect(x: pointX, y: 0, width: params.style.timeline.widthLine, height: bounds.height)
        let line = VerticalLineView(frame: frame)
        line.backgroundColor = params.style.timeline.separatorLineColor
        line.isHidden = !params.style.week.showVerticalDayDivider
        return line
    }
}

extension AllDayView: UIGestureRecognizerDelegate {
    
    /// only on the row itself, not on its events
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view === scrollView
    }
    
}

extension AllDayView: AllDayEventDelegate {
    
    func didSelectAllDayEvent(_ event: Event, frame: CGRect?) {
        params.delegate?.didSelectEvent(event, frame: frame)
    }
    
}

extension AllDayView: CalendarSettingProtocol {
    
    var style: Style {
        get {
            params.style
        }
        set {
            params.style = newValue
        }
    }
    
    func reloadFrame(_ frame: CGRect) {
        
    }
    
    func updateStyle(_ style: Style, force: Bool) {
        self.style = style
        setUI(reload: force)
    }
    
    func setUI(reload: Bool = false) {
        setupView()
        createEventViews()
    }
    
}

#endif
