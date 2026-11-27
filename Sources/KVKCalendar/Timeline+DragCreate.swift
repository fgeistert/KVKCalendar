//
//  Timeline+DragCreate.swift
//  KVKCalendar
//
//  Creating an event by holding on an empty slot and dragging to set its start and end
//  (`TimelineStyle.CreateNewEventMethod.drag`).
//

#if os(iOS)

import UIKit

struct DragCreateState {
    let day: Date
    let column: CGRect
    /// minutes since the start of `day` where the press began, snapped to `EventStyle.newEventStep`
    let anchor: Int
    let startY: CGFloat
    var start: Int
    var end: Int
    var hasMoved = false
    /// the finger in the timeline's coordinates, for scrolling near the edges
    var location: CGPoint
    let preview: UIView
    let label: UILabel
}

extension TimelineView {
    
    private var minutesInDay: Int { 24 * 60 }
    
    private var dragStep: Int { max(style.event.newEventStep, 1) }
    
    private var hourHeight: CGFloat { calculatedTimeY + style.timeline.heightTime }
    
    /// the distance to the timeline's top or bottom edge where dragging starts scrolling
    private var dragScrollEdge: CGFloat { 50 }
    
    @objc func handleDragCreate(gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: scrollView)
        
        switch gesture.state {
        case .began:
            removeDragCreatePreview(animated: false)
            guard isEmptySlot(gesture.location(in: self)),
                  let (day, column) = dragColumn(pointX: point.x),
                  let minutes = minutes(atY: point.y) else {
                // ends this press without creating anything
                gesture.isEnabled = false
                gesture.isEnabled = true
                return
            }
            
            let anchor = min(max(minutes / dragStep * dragStep, 0), minutesInDay - dragStep)
            let end = min(anchor + max(style.event.newEventDefaultDuration, dragStep), minutesInDay)
            let (preview, label) = makeDragPreview()
            scrollView.addSubview(preview)
            dragCreate = DragCreateState(day: day, column: column, anchor: anchor, startY: point.y,
                                         start: anchor, end: end, location: gesture.location(in: self),
                                         preview: preview, label: label)
            layoutDragPreview()
            scrollView.isScrollEnabled = false
            startDragScrolling()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            
        case .changed:
            dragCreate?.location = gesture.location(in: self)
            updateDragCreate(at: point)
            
        case .ended:
            guard let drag = dragCreate else { return }
            finishDragCreate()
            // stays until the new event is deselected, e.g. when its sheet closes
            dragCreatePreview = drag.preview
            
            var event = Event(ID: Event.idForNewEvent)
            event.title = TextEvent(timeline: style.event.textForNewEvent)
            event.start = date(drag.day, plus: drag.start)
            event.end = date(drag.day, plus: drag.end)
            let hour = drag.start / 60
            let minute = drag.start % 60
            guard let newEvent = delegate?.willAddNewEvent(event, minute: minute, hour: hour, point: point) else {
                removeDragCreatePreview(animated: true)
                return
            }
            delegate?.didAddNewEvent(newEvent, minute: minute, hour: hour, point: point)
            
        case .cancelled, .failed:
            let preview = dragCreate?.preview
            finishDragCreate()
            preview?.removeFromSuperview()
            
        default:
            break
        }
    }
    
    func removeDragCreatePreview(animated: Bool) {
        guard let preview = dragCreatePreview else { return }
        dragCreatePreview = nil
        guard animated else {
            preview.removeFromSuperview()
            return
        }
        UIView.animate(withDuration: 0.2, animations: {
            preview.alpha = 0
        }, completion: { _ in
            preview.removeFromSuperview()
        })
    }
    
    private func updateDragCreate(at point: CGPoint) {
        guard var drag = dragCreate else { return }
        if abs(point.y - drag.startY) > 4 {
            drag.hasMoved = true
        }
        guard drag.hasMoved, let minutes = minutes(atY: point.y) else {
            dragCreate = drag
            return
        }
        
        let finger = min(max(Int((Double(minutes) / Double(dragStep)).rounded()) * dragStep, 0), minutesInDay)
        let (start, end) = finger > drag.anchor
            ? (drag.anchor, max(finger, drag.anchor + dragStep))
            : (finger, drag.anchor + dragStep)
        if start != drag.start || end != drag.end {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        drag.start = start
        drag.end = end
        dragCreate = drag
        layoutDragPreview()
    }
    
    private func finishDragCreate() {
        dragCreateDisplayLink?.invalidate()
        dragCreateDisplayLink = nil
        dragCreate = nil
        scrollView.isScrollEnabled = style.timeline.scrollDirections.contains(.vertical)
    }
    
    // MARK: - Scrolling near the edges
    
    private func startDragScrolling() {
        dragCreateDisplayLink?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(scrollWhileDragging))
        link.add(to: .main, forMode: .common)
        dragCreateDisplayLink = link
    }
    
    @objc private func scrollWhileDragging() {
        guard let drag = dragCreate, drag.hasMoved else { return }
        
        let top = scrollView.frame.minY + scrollView.adjustedContentInset.top
        let bottom = scrollView.frame.maxY - scrollView.adjustedContentInset.bottom
        let speed: CGFloat
        if drag.location.y < top + dragScrollEdge {
            speed = -min(top + dragScrollEdge - drag.location.y, dragScrollEdge) / dragScrollEdge * 10
        } else if drag.location.y > bottom - dragScrollEdge {
            speed = min(drag.location.y - (bottom - dragScrollEdge), dragScrollEdge) / dragScrollEdge * 10
        } else {
            return
        }
        
        let minOffset = -scrollView.adjustedContentInset.top
        let maxOffset = max(scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom, minOffset)
        let offset = min(max(scrollView.contentOffset.y + speed, minOffset), maxOffset)
        guard offset != scrollView.contentOffset.y else { return }
        
        scrollView.contentOffset.y = offset
        updateDragCreate(at: convert(drag.location, to: scrollView))
    }
    
    // MARK: - Helpers
    
    /// Only on the timeline itself, not on an event, the all-day row or the time labels.
    private func isEmptySlot(_ point: CGPoint) -> Bool {
        guard point.x >= leftOffsetWithAdditionalTime else { return false }
        var view = hitTest(point, with: nil)
        while let current = view, current !== self {
            if current is EventViewGeneral || current is AllDayView || current is StubStackView {
                return false
            }
            view = current.superview
        }
        return true
    }
    
    private func dragColumn(pointX: CGFloat) -> (Date, CGRect)? {
        switch paramaters.type {
        case .day:
            let x = leftOffsetWithAdditionalTime
            let day = dates.first ?? selectedDate
            return (style.calendar.startOfDay(for: day),
                    CGRect(x: x, y: 0, width: bounds.width - x, height: scrollView.contentSize.height))
        case .week:
            guard let value = moveShadowView(pointX: pointX), let day = value.date else { return nil }
            return (style.calendar.startOfDay(for: day), value.frame)
        default:
            return nil
        }
    }
    
    /// The minutes since midnight at `y`; the hour lines sit at the vertical centre of their labels.
    private func minutes(atY y: CGFloat) -> Int? {
        guard let base = timeLabels.first, hourHeight > 0 else { return nil }
        return base.hashTime * 60 + Int(((y - base.frame.midY) / hourHeight * 60).rounded(.down))
    }
    
    private func y(atMinutes minutes: Int) -> CGFloat? {
        guard let base = timeLabels.first else { return nil }
        return base.frame.midY + CGFloat(minutes - base.hashTime * 60) / 60 * hourHeight
    }
    
    private func date(_ day: Date, plus minutes: Int) -> Date {
        style.calendar.date(byAdding: .minute, value: minutes, to: day) ?? day
    }
    
    private func makeDragPreview() -> (UIView, UILabel) {
        let preview = UIView()
        preview.backgroundColor = style.event.newEventPreviewColor
        preview.layer.cornerRadius = 4
        preview.clipsToBounds = true
        let label = UILabel()
        label.font = style.timeline.eventFont
        label.textColor = style.event.newEventPreviewTextColor
        label.numberOfLines = 2
        preview.addSubview(label)
        return (preview, label)
    }
    
    private func layoutDragPreview() {
        guard let drag = dragCreate, let top = y(atMinutes: drag.start), let bottom = y(atMinutes: drag.end) else { return }
        drag.preview.frame = CGRect(x: drag.column.minX + 1, y: top,
                                    width: max(drag.column.width - 2, 0), height: max(bottom - top, 1))
        drag.label.text = "\(timeLabelFormatter.string(from: date(drag.day, plus: drag.start)))\n\(timeLabelFormatter.string(from: date(drag.day, plus: drag.end)))"
        drag.label.frame = drag.preview.bounds.insetBy(dx: 4, dy: 2)
        drag.label.sizeToFit()
    }
    
}

#endif
