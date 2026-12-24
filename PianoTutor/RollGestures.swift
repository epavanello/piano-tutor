import SwiftUI
import UIKit

/// Gesti sulla zona note (UIKit, come Mappe):
/// 2 dita = zoom + spostamento insieme (il punto tra le dita resta fermo),
/// 1 dito orizzontale = sposta tasti, 1 dito verticale = scorri nel brano (con inerzia).
struct RollGestures: UIViewRepresentable {
    let tutor: Tutor
    let rollHeight: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TouchStopView {
        let v = TouchStopView()
        let c = context.coordinator
        v.onTouchDown = { [weak c] in c?.tutor?.scrollVelocity = 0; c?.tutor?.stopPan(); c?.tutor?.maxFrameGap = 0 }
        let pinch = UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch(_:)))
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        pinch.delegate = c; pan.delegate = c
        v.addGestureRecognizer(pinch); v.addGestureRecognizer(pan)
        return v
    }

    func updateUIView(_ v: TouchStopView, context: Context) {
        context.coordinator.tutor = tutor
        context.coordinator.rollHeight = rollHeight
    }

    final class TouchStopView: UIView {
        var onTouchDown: () -> Void = {}
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            onTouchDown(); super.touchesBegan(touches, with: event)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var tutor: Tutor?
        var rollHeight: CGFloat = 300
        private var pinching = false
        private var baseVisible = 0.0, anchorWhite = 0.0
        private enum Axis { case none, horizontal, vertical }
        private var axis = Axis.none
        private var startOffset = 0.0, startTime = 0.0

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            guard let t = tutor, let v = g.view, v.bounds.width > 0 else { return }
            let f = Double(g.location(in: v).x / v.bounds.width)
            switch g.state {
            case .began:
                pinching = true; axis = .none
                baseVisible = t.kbVisible
                anchorWhite = t.kbOffset + f * t.kbVisible
            case .changed:
                guard g.numberOfTouches >= 2 else { return }
                let vis = Keyboard.clampVisible(baseVisible / Double(g.scale))
                t.kbVisible = vis
                t.kbOffset = anchorWhite - f * vis          // il punto tra le dita segue le dita
                t.clampOffset()
            default:
                pinching = false
            }
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let t = tutor, let v = g.view, !pinching else { axis = .none; return }
            let tr = g.translation(in: v)
            switch g.state {
            case .began:
                axis = .none
                startOffset = t.kbOffset; startTime = t.time
            case .changed:
                if axis == .none {
                    guard max(abs(tr.x), abs(tr.y)) > 6 else { return }
                    axis = abs(tr.y) > abs(tr.x) ? .vertical : .horizontal
                    if axis == .vertical { t.scrubbing = true }
                    startOffset = t.kbOffset; startTime = t.time
                    g.setTranslation(.zero, in: v); return
                }
                if axis == .horizontal {
                    let whiteW = v.bounds.width / t.kbVisible
                    t.kbOffset = startOffset - Double(tr.x / whiteW)
                    t.clampOffset()
                } else {
                    t.seek(to: min(startTime + Double(tr.y / pps(t)), t.song?.duration ?? 0))
                }
            case .ended:
                t.scrubbing = false
                if axis == .vertical {
                    let vy = Double(g.velocity(in: v).y / pps(t))
                    if abs(vy) > 0.3 { t.scrollVelocity = vy * 3 }      // lancio amplificato: brani lunghi
                }
                axis = .none
            default:
                t.scrubbing = false
                axis = .none
            }
        }

        private func pps(_ t: Tutor) -> CGFloat { rollHeight / t.lookAhead }
    }
}
