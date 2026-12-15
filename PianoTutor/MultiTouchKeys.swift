import SwiftUI
import UIKit

/// Area tasti multitouch: ogni dito suona la sua nota (accordi, glissando).
struct MultiTouchKeys: UIViewRepresentable {
    var pitchAt: (CGPoint) -> Int?
    var noteOn: (Int) -> Void
    var noteOff: (Int) -> Void

    func makeUIView(context: Context) -> TouchView { TouchView() }
    func updateUIView(_ v: TouchView, context: Context) {
        v.pitchAt = pitchAt; v.noteOn = noteOn; v.noteOff = noteOff
    }

    final class TouchView: UIView {
        var pitchAt: (CGPoint) -> Int? = { _ in nil }
        var noteOn: (Int) -> Void = { _ in }
        var noteOff: (Int) -> Void = { _ in }
        private var held: [ObjectIdentifier: Int] = [:]

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
        }
        required init?(coder: NSCoder) { fatalError() }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { update(t) }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { update(t) }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { release(t) }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { release(t) }
        }

        private func update(_ t: UITouch) {
            let id = ObjectIdentifier(t)
            let p = pitchAt(t.location(in: self))
            guard p != held[id] else { return }
            if let old = held[id] { noteOff(old) }
            held[id] = p
            if let p { noteOn(p) }
        }
        private func release(_ t: UITouch) {
            if let old = held.removeValue(forKey: ObjectIdentifier(t)) { noteOff(old) }
        }
    }
}
