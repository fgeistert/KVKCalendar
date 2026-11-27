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
    let preview: UIView
    let label: UILabel
}

extension TimelineView {
    
    private var minutesInDay: Int { 24 * 60 }
    
    private var dragStep: Int { max(style.event.newEventStep, 1) }
    
    private var hourHeight: CGFloat { calculatedTimeY + style.timeline.heightTime }
    
    @objc func handleDragCreate(gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: scrollView)
        
        switch gesture.state {
        case .began:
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
                                         start: anchor, end: end, preview: preview, label: label)
            layoutDragPreview()
            scrollView.isScrollEnabled = false
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            
        case .changed:
            guard var drag = dragCreate else { return }
            if abs(point.y - drag.startY) > 4 {
                drag.hasMoved = true
            }
            guard drag.hasMoved, let minutes = minutes(atY: point.y) else { return }
            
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
            
        case .ended:
            guard let drag = dragCreate else { return }
            finishDragCreate()
            
            var event = Event(ID: Event.idForNewEvent)
            event.title = TextEvent(timeline: style.event.textForNewEvent)
            event.start = date(drag.day, plus: drag.start)
            event.end = date(drag.day, plus: drag.end)
            let hour = drag.start / 60
            let minute = drag.start % 60
            guard let newEvent = delegate?.willAddNewEvent(event, minute: minute, hour: hour, point: point) else { return }
            delegate?.didAddNewEvent(newEvent, minute: minute, hour: hour, point: point)
            
        case .cancelled, .failed:
            finishDragCreate()
            
        default:
            break
        }
    }
    
    private func finishDragCreate() {
        if let preview = dragCreate?.preview {
            UIView.animate(withDuration: 0.25, delay: 0.3, options: [], animations: {
                preview.alpha = 0
            }, completion: { _ in
                preview.removeFromSuperview()
            })
        }
        dragCreate = nil
        scrollView.isScrollEnabled = style.timeline.scrollDirections.contains(.vertical)
    }
    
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
        drag.label.frame = drag.preview.bounds.insetBy(dx: 3, dy: 2)
        drag.label.sizeToFit()
    }
    
}

#endif
