import MusicCore
import SwiftUI

/// One song in the queue: its place, and an ID that stays with it as others move (a song queued
/// twice has two).
struct QueueRow: Identifiable, Equatable {
    let id: String
    let index: Int
    let item: MediaItem

    static func rows(_ items: [MediaItem]) -> [QueueRow] {
        var seen: [String: Int] = [:]
        return items.enumerated().map { index, item in
            seen[item.id, default: 0] += 1
            return QueueRow(id: "\(item.id)#\(seen[item.id] ?? 1)", index: index, item: item)
        }
    }
}

/// A song being dragged by its bars: the order shown meanwhile, saved when the finger lifts.
struct QueueDrag {
    enum List { case queued, after }

    var list: List?
    var order: [QueueRow] = []
    /// How many places the song has moved.
    var steps = 0

    func shown(_ rows: [QueueRow], in list: List) -> [QueueRow] { self.list == list ? order : rows }
}

/// The three bars: a drag on them moves the song up or down at once, a place for each row's height.
struct DragBars: View {
    let title: String
    let row: QueueRow
    let rows: [QueueRow]
    let list: QueueDrag.List
    @Binding var drag: QueueDrag
    let move: (IndexSet, Int) -> Void
    @State private var held = false

    private static let rowHeight: CGFloat = 64

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(held ? Color.white : Color.secondary)
            .frame(width: 44, height: 48)
            .contentShape(Rectangle())
            .overlay(UpDownDrag { phase, distance in
                switch phase {
                case .began, .changed:
                    held = true
                    follow(distance)
                case .ended:
                    held = false
                    drop()
                default:
                    // Cut off (a call, the sheet closing): the song goes back.
                    held = false
                    if drag.list == list { drag = QueueDrag() }
                }
            })
            .sensoryFeedback(.selection, trigger: drag.steps)
            .accessibilityLabel("Reorder \(title)")
    }

    private func follow(_ distance: CGFloat) {
        let steps = min(max(Int((distance / Self.rowHeight).rounded()), -row.index), rows.count - 1 - row.index)
        guard drag.list != list || drag.steps != steps else { return }
        var order = rows
        order.remove(at: row.index)
        order.insert(row, at: row.index + steps)
        withAnimation(.snappy(duration: 0.2)) { drag = QueueDrag(list: list, order: order, steps: steps) }
    }

    private func drop() {
        let steps = drag.list == list ? drag.steps : 0
        drag = QueueDrag()
        if steps != 0 { move(IndexSet(integer: row.index), row.index + steps + (steps > 0 ? 1 : 0)) }
    }
}

/// A drag that only takes up and down, before the list scrolls or lifts the row; a sideways one is
/// left to the row's swipes, so a swipe can start on the bars too. A view of its own over the bars:
/// as a SwiftUI gesture the list took the drag first.
private struct UpDownDrag: UIViewRepresentable {
    let onChange: (UIGestureRecognizer.State, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.dragged))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.onChange = onChange }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onChange: ((UIGestureRecognizer.State, CGFloat) -> Void)?

        @objc func dragged(_ pan: UIPanGestureRecognizer) {
            // In the window: the row itself moves while it is dragged.
            onChange?(pan.state, pan.translation(in: nil).y)
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: nil)
            return abs(speed.y) >= abs(speed.x)
        }

        /// Scrolling, the sheet's pull and iOS's hold to reorder all wait for this one.
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

/// One of the buttons at the queue's end.
struct QueueTool: View {
    let title: String
    let icon: String
    let on: Bool

    init(_ title: String, _ icon: String, on: Bool) {
        self.title = title
        self.icon = icon
        self.on = on
    }

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title3).frame(minHeight: 24)
            Text(title).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(on ? Color.appAccent : Color.white)
        .padding(.vertical, 6)
        .frame(maxWidth: 72, minHeight: 56)
        .background(Color.chip, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }
}
