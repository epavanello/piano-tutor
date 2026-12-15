import SwiftUI
import UniformTypeIdentifiers

@main
struct PianoTutorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        }
    }
}

// MARK: - Geometria tastiera (88 tasti, zoomabile e scorrevole)

struct Keyboard {
    static let lowest = 21, highest = 108          // La0 … Do8
    static let blackSet: Set<Int> = [1, 3, 6, 8, 10]
    static func isBlack(_ p: Int) -> Bool { blackSet.contains(p % 12) }
    /// quanti tasti bianchi ci sono prima della nota p
    static let whiteTable: [Int] = {
        var t = [Int](repeating: 0, count: 129); var c = 0
        for p in 0..<129 { t[p] = c; if p >= lowest && p <= highest && !isBlack(p) { c += 1 } }
        return t
    }()
    static func whiteIndex(_ p: Int) -> Int { whiteTable[max(0, min(128, p))] }
    static let totalWhites = whiteTable[128]
    static func clampVisible(_ v: Double) -> Double { min(max(v, 7), Double(totalWhites)) }

    let offset: Double, visible: Double, width: CGFloat
    var whiteW: CGFloat { width / visible }

    func span(_ p: Int) -> (x: CGFloat, w: CGFloat) {
        let x = (Double(Keyboard.whiteIndex(p)) - offset) * whiteW
        if Keyboard.isBlack(p) { let w = whiteW * 0.6; return (x - w / 2, w) }
        return (x, whiteW)
    }

    func onScreen(_ p: Int) -> Bool { let s = span(p); return s.x + s.w > 0 && s.x < width }

    func pitch(at pt: CGPoint, keyTop: CGFloat, keyH: CGFloat) -> Int? {
        if pt.y < keyTop + keyH * 0.62 {
            for p in Keyboard.lowest...Keyboard.highest where Keyboard.isBlack(p) {
                let s = span(p); if pt.x >= s.x && pt.x <= s.x + s.w { return p }
            }
        }
        for p in Keyboard.lowest...Keyboard.highest where !Keyboard.isBlack(p) {
            let s = span(p); if pt.x >= s.x && pt.x < s.x + s.w { return p }
        }
        return nil
    }
}

let noteNames = ["Do", "Do♯", "Re", "Mi♭", "Mi", "Fa", "Fa♯", "Sol", "Sol♯", "La", "Si♭", "Si"]
let rightColor = Color(red: 0.35, green: 0.85, blue: 0.45)
let leftColor = Color(red: 0.35, green: 0.6, blue: 1.0)

// MARK: - Schermata

struct ContentView: View {
    @StateObject private var tutor = Tutor()
    @State private var importing = false
    @State private var fxStyle: FXStyle = .sparkle
    private var fxIcon: String {
        switch fxStyle { case .aura: "flame"; case .sparkle: "sparkles"; case .off: "sparkle" }
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            GeometryReader { geo in
                TimelineView(.animation) { tl in
                    Canvas { ctx, size in
                        tutor.tick(now: tl.date)
                        draw(ctx: ctx, size: size)
                    }
                    .overlay(alignment: .bottomLeading) {      // solo per i test automatici
                        Text(String(format: "%.2f %.2f %.3f", tutor.time, tutor.scrollVelocity, tutor.maxFrameGap)).font(.system(size: 1)).opacity(0.01)
                            .accessibilityIdentifier("debugTime")
                    }
                }
                .overlay(alignment: .top) {
                    RollGestures(tutor: tutor, rollHeight: geo.size.height * 0.73)
                        .frame(height: geo.size.height * 0.73)
                }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 6) {
                        keyButton(fxIcon) { tutor.effects.cycle(); fxStyle = tutor.effects.style }
                        keyButton("minus.magnifyingglass") { tutor.zoomKeys(by: 3) }
                        keyButton("plus.magnifyingglass") { tutor.zoomKeys(by: -3) }
                        keyButton("chevron.left") { tutor.shiftKeys(by: -7) }
                        keyButton("chevron.right") { tutor.shiftKeys(by: 7) }
                    }
                    .padding(8)
                }
                .overlay(alignment: .bottom) {
                    let keyH = geo.size.height * 0.27
                    MultiTouchKeys(
                        pitchAt: { keyboard(geo.size).pitch(at: $0, keyTop: 0, keyH: keyH) },
                        noteOn: { tutor.noteOn(UInt8($0), fromScreen: true) },
                        noteOff: { tutor.noteOff(UInt8($0)) })
                    .frame(height: keyH)
                }
            }
        }
        .background(Color(white: 0.08))
        .sheet(isPresented: $importing) {
            LibraryView(current: tutor.title) { tutor.load(url: $0) }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button { importing = true } label: { Image(systemName: "music.note.list") }
            Text(tutor.title).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker("Parte", selection: $tutor.hand) {
                Label("Melodia (1 dito)", systemImage: "hand.point.up.left").tag(Hand.melody)
                Label("Mano destra", systemImage: "hand.raised").tag(Hand.right)
                Label("Mano sinistra (bassi)", systemImage: "hand.raised.fill").tag(Hand.left)
                Label("Entrambe le mani", systemImage: "hands.clap").tag(Hand.both)
                Label("Ascolta", systemImage: "headphones").tag(Hand.none)
            }
            .pickerStyle(.menu).fixedSize()
            HStack(spacing: 4) {
                Image(systemName: "tortoise.fill").font(.caption)
                Slider(value: $tutor.speed, in: 0.2...1.2).frame(width: 90)
                Text("\(Int(tutor.speed * 100))%").font(.caption.monospacedDigit()).frame(width: 40)
            }
            Button { tutor.restart() } label: { Image(systemName: "backward.end.fill") }
            Button { tutor.rewind() } label: { Image(systemName: "gobackward.5") }
            Button { tutor.togglePlay() } label: {
                Image(systemName: tutor.isPlaying ? "pause.fill" : "play.fill").frame(width: 24)
            }
            Text("✓\(tutor.hits) ✗\(tutor.misses)").font(.caption.monospacedDigit()).fixedSize()
            Button { tutor.fitKeyboard() } label: { Image(systemName: "arrow.left.and.right.square") }
            Button { tutor.soundOn.toggle() } label: {
                Image(systemName: tutor.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill").frame(width: 26)
            }
            Circle().fill(tutor.devices.isEmpty ? .red : .green).frame(width: 10, height: 10)
                .help(tutor.devices.joined(separator: ", "))
        }
        .font(.body)
        .padding(.horizontal, 20).padding(.vertical, 6)
        .background(Color(white: 0.14))
    }

    private func keyButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.body.weight(.semibold))
                .frame(width: 38, height: 34)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func keyboard(_ size: CGSize) -> Keyboard {
        Keyboard(offset: tutor.kbOffset, visible: tutor.kbVisible, width: size.width)
    }

    private func draw(ctx: GraphicsContext, size: CGSize) {
        let kb = keyboard(size)
        let keyH = size.height * 0.27
        let rollH = size.height - keyH
        let pps = rollH / tutor.lookAhead
        if tutor.effects.style == .sparkle {
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
        }
        let t = tutor.time

        // Linee guida sui Do
        for p in Keyboard.lowest...Keyboard.highest where p % 12 == 0 && kb.onScreen(p) {
            let x = kb.span(p).x
            ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: rollH)), with: .color(.white.opacity(0.08)))
        }

        // Note che scendono
        if let song = tutor.song {
            for n in song.notes {
                if n.end < t { continue }
                if n.start > t + tutor.lookAhead { break }
                guard kb.onScreen(Int(n.pitch)) else { continue }
                let s = kb.span(Int(n.pitch))
                let yBottom = min(rollH, rollH - (n.start - t) * pps)
                let yTop = rollH - (n.end - t) * pps
                let rect = CGRect(x: s.x + 1.5, y: yTop, width: s.w - 3, height: max(yBottom - yTop - 1, 4))
                let practice = tutor.isPractice(n) || tutor.hand == .none
                let silver = tutor.effects.style == .sparkle
                let base = silver ? (n.isRight ? Color(white: 0.88) : Color(red: 0.72, green: 0.78, blue: 0.9))
                                  : (n.isRight ? rightColor : leftColor)
                let path = Path(roundedRect: rect, cornerRadius: silver ? min(rect.width / 2.5, 8) : 5)
                if practice && silver {
                    ctx.fill(path, with: .linearGradient(Gradient(colors: [base.opacity(0.75), base]),
                                                         startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                         endPoint: CGPoint(x: rect.maxX, y: rect.minY)))
                } else {
                    ctx.fill(path, with: .color(practice ? base : Color.gray.opacity(0.25)))
                }
                if practice && !silver {
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(.white.opacity(0.35)), lineWidth: 1)
                    if rect.height > 22 && s.w > 18 {
                        let name = noteNames[Int(n.pitch) % 12]
                        ctx.draw(Text(name).font(.system(size: min(12, s.w * 0.4), weight: .bold)).foregroundColor(.black.opacity(0.7)),
                                 at: CGPoint(x: rect.midX, y: rect.maxY - 9))
                    }
                }
            }
        }

        // Effetti aura/gas
        tutor.effects.draw(ctx: ctx, kb: kb, lineY: rollH, glow: tutor.glow)

        // Linea di battuta
        if tutor.effects.style == .sparkle {
            ctx.fill(Path(CGRect(x: 0, y: rollH - 6, width: size.width, height: 6)),
                     with: .linearGradient(Gradient(colors: [.clear, (tutor.isWaiting ? Color.orange : .white).opacity(0.35)]),
                                           startPoint: CGPoint(x: 0, y: rollH - 6), endPoint: CGPoint(x: 0, y: rollH)))
            ctx.fill(Path(CGRect(x: 0, y: rollH - 1.5, width: size.width, height: 1.5)),
                     with: .color(tutor.isWaiting ? .orange : .white.opacity(0.8)))
        } else {
            ctx.fill(Path(CGRect(x: 0, y: rollH - 3, width: size.width, height: 3)),
                     with: .color(tutor.isWaiting ? .orange : .red.opacity(0.7)))
        }

        // Tastiera
        let expected = tutor.expected
        let glow = tutor.glow
        let expColor = tutor.hand == .left ? leftColor : rightColor
        func keyColor(_ p: Int, black: Bool) -> Color {
            let u = UInt8(p)
            if tutor.pressed.contains(u) { return (tutor.flash[u] ?? true) ? .green : .red }
            if expected.contains(u) { return expColor.opacity(0.75) }
            if let g = glow[p] {
                return tutor.effects.style == .sparkle ? Color(red: 0.8, green: 0.88, blue: 1) : g.opacity(0.85)
            }
            return black ? Color(white: 0.1) : .white
        }
        for p in Keyboard.lowest...Keyboard.highest where !Keyboard.isBlack(p) && kb.onScreen(p) {
            let s = kb.span(p)
            let r = CGRect(x: s.x + 0.5, y: rollH, width: s.w - 1, height: keyH - 2)
            ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(keyColor(p, black: false)))
            if p % 12 == 0 && s.w > 16 {
                ctx.draw(Text("Do\(p / 12 - 1)").font(.system(size: 10)).foregroundColor(.gray),
                         at: CGPoint(x: r.midX, y: r.maxY - 10))
            }
        }
        for p in Keyboard.lowest...Keyboard.highest where Keyboard.isBlack(p) && kb.onScreen(p) {
            let s = kb.span(p)
            let r = CGRect(x: s.x, y: rollH, width: s.w, height: keyH * 0.62)
            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(keyColor(p, black: true)))
        }
    }
}
