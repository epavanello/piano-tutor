import SwiftUI

enum FXStyle: CaseIterable { case aura, sparkle, off }

/// Particelle che salgono dai tasti suonati: "aura" (gas colorato) o "sparkle" (polvere argento).
struct Particle {
    let pitch: Int
    var xOff: Double       // in larghezze di tasto, rispetto al centro
    var y: Double          // punti sopra la linea
    var vx: Double, vy: Double
    var life: Double
    let maxLife: Double
    let size: Double
    let color: Color
    let spark: Bool
}

final class Effects {
    var style: FXStyle = .sparkle
    var enabled: Bool { style != .off }
    private(set) var particles: [Particle] = []
    private var spawnAcc: [Int: Double] = [:]

    func cycle() {
        let all = FXStyle.allCases
        style = all[(all.firstIndex(of: style)! + 1) % all.count]
        particles = []
    }

    func update(dt: Double, glow: [Int: Color]) {
        for i in particles.indices {
            particles[i].life -= dt
            particles[i].y += particles[i].vy * dt
            if particles[i].spark {
                // turbolenza: la polvere ondeggia e si apre a ventaglio
                particles[i].vx += Double.random(in: -6...6) * dt
                particles[i].vy *= exp(-0.6 * dt)
            }
            particles[i].xOff += particles[i].vx * dt + sin(particles[i].y * 0.05) * 0.004
        }
        particles.removeAll { $0.life <= 0 }
        guard enabled else { particles = []; return }
        let sparkle = style == .sparkle
        let rate = sparkle ? 160.0 : 70.0
        let cap = sparkle ? 2000 : 700
        for (p, c) in glow {
            var acc = (spawnAcc[p] ?? 0) + dt * rate
            while acc >= 1 && particles.count < cap {
                acc -= 1
                let life = sparkle ? Double.random(in: 0.6...1.8) : Double.random(in: 0.5...1.1)
                particles.append(Particle(
                    pitch: p,
                    xOff: .random(in: -0.35...0.35), y: .random(in: 0...6),
                    vx: sparkle ? .random(in: -1.6...1.6) : .random(in: -0.25...0.25),
                    vy: sparkle ? .random(in: 30...170) : .random(in: 70...160),
                    life: life, maxLife: life,
                    size: sparkle ? .random(in: 0.03...0.09) : .random(in: 0.4...0.85),
                    color: sparkle ? .white : c, spark: sparkle))
            }
            spawnAcc[p] = acc
        }
        spawnAcc = spawnAcc.filter { glow[$0.key] != nil }
    }

    func draw(ctx: GraphicsContext, kb: Keyboard, lineY: CGFloat, glow: [Int: Color]) {
        guard enabled else { return }
        ctx.drawLayer { layer in
            layer.blendMode = .plusLighter
            for (p, c) in glow where kb.onScreen(p) {
                let s = kb.span(p)
                let cx = s.x + s.w / 2, w = max(s.w, 22)
                if style == .sparkle {
                    // bagliore orizzontale bianco sulla linea + nucleo
                    let fw = w * 2.6, fh = w * 0.9
                    layer.fill(Path(ellipseIn: CGRect(x: cx - fw, y: lineY - fh, width: 2 * fw, height: 2 * fh)),
                               with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .white.opacity(0.08), .clear]),
                                                     center: CGPoint(x: cx, y: lineY), startRadius: 0, endRadius: fw))
                    layer.fill(Path(ellipseIn: CGRect(x: cx - w * 0.7, y: lineY - w * 0.5, width: w * 1.4, height: w * 0.8)),
                               with: .radialGradient(Gradient(colors: [.white, .white.opacity(0.3), .clear]),
                                                     center: CGPoint(x: cx, y: lineY - w * 0.1), startRadius: 0, endRadius: w * 0.7))
                } else {
                    let r = w * 1.5
                    layer.fill(Path(ellipseIn: CGRect(x: cx - r, y: lineY - r, width: 2 * r, height: 2 * r)),
                               with: .radialGradient(Gradient(colors: [.white.opacity(0.7), c.opacity(0.6), .clear]),
                                                     center: CGPoint(x: cx, y: lineY), startRadius: 0, endRadius: r))
                }
            }
            for pt in particles where kb.onScreen(pt.pitch) {
                let s = kb.span(pt.pitch)
                let a = pt.life / pt.maxLife                       // 1 → 0
                let w = max(s.w, 22)
                let x = s.x + s.w / 2 + pt.xOff * w
                let y = lineY - pt.y
                if pt.spark {
                    let r = max(0.6, w * pt.size)
                    let twinkle = 0.6 + 0.4 * sin(pt.life * 25 + pt.xOff * 40)
                    layer.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                               with: .color(.white.opacity(min(1, a * 1.3) * twinkle)))
                } else {
                    let r = w * pt.size * (0.6 + (1 - a) * 1.4)
                    layer.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                               with: .radialGradient(Gradient(colors: [pt.color.opacity(0.6 * a), .clear]),
                                                     center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
                }
            }
        }
    }
}
