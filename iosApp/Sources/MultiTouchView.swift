import SwiftUI
import UIKit

/// Reports every finger on the screen separately (SwiftUI's DragGesture tracks only one). Each finger gets a stable
/// slot number from 0 to 9 for as long as it stays on the screen.
struct MultiTouchView: UIViewRepresentable {
    /// The third argument is the touch timestamp in seconds of system uptime.
    let onDown: (Int, CGPoint, TimeInterval) -> Void
    let onMove: (Int, CGPoint) -> Void
    let onUp: (Int) -> Void
    let onCancel: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onDown = onDown
        view.onMove = onMove
        view.onUp = onUp
        view.onCancel = onCancel
    }

    final class TouchView: UIView {
        var onDown: (Int, CGPoint, TimeInterval) -> Void = { _, _, _ in }
        var onMove: (Int, CGPoint) -> Void = { _, _ in }
        var onUp: (Int) -> Void = { _ in }
        var onCancel: () -> Void = {}

        private var slots: [ObjectIdentifier: Int] = [:]
        private static let slotCount = 10

        private func slot(for touch: UITouch) -> Int? {
            let key = ObjectIdentifier(touch)
            if let existing = slots[key] { return existing }

            let used = Set(slots.values)
            guard let free = (0..<TouchView.slotCount).first(where: { !used.contains($0) }) else { return nil }
            slots[key] = free
            return free
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            // Fingers that land in the same event are reported in the order they touched.
            for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
                if let id = slot(for: touch) { onDown(id, touch.location(in: self), touch.timestamp) }
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                if let id = slots[ObjectIdentifier(touch)] { onMove(id, touch.location(in: self)) }
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                if let id = slots.removeValue(forKey: ObjectIdentifier(touch)) { onUp(id) }
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            slots.removeAll()
            onCancel()
        }
    }
}
