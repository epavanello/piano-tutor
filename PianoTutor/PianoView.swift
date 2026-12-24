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

let rightColor = Color(red: 0.35, green: 0.85, blue: 0.45)
let leftColor = Color(red: 0.35, green: 0.6, blue: 1.0)
let lessonBlue = Color(red: 0.07, green: 0.71, blue: 0.91)     // gradi maggiori (come nel video)
let lessonPurple = Color(red: 0.64, green: 0.42, blue: 1.0)    // gradi minori
let lessonOrange = Color(red: 1.0, green: 0.62, blue: 0.11)    // il 5 e le zone
let nextAmber = Color(red: 0.98, green: 0.75, blue: 0.14)      // prossima nota da suonare
let cardViolet = Color(red: 0.65, green: 0.55, blue: 0.98)     // spiegazioni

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
        .overlay(alignment: .top) {
            if let i = tutor.card, let cards = tutor.song?.cards, i < cards.count {
                Group {
                    if tutor.demo != nil {                  // l'esempio sta scendendo: fagli spazio
                        HStack {
                            Text(tutor.text(cards[i].title)).font(.subheadline.bold()).lineLimit(1)
                            Spacer()
                            Button { tutor.stopDemo() } label: { Label("Testo", systemImage: "text.alignleft") }.buttonStyle(.bordered)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 6).frame(maxWidth: 560)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    } else {
                        CardView(tutor: tutor, card: cards[i], index: i, count: cards.count)
                    }
                }
                    .padding(.horizontal, 12).padding(.top, 52)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(i)
            }
        }
        .overlay {
            if tutor.finished && tutor.isLesson {
                VStack(spacing: 14) {
                    Text("★ Lezione completata").font(.title.bold())
                    Text("✓ \(tutor.hits)   ✗ \(tutor.misses)").font(.title3.monospacedDigit())
                    if let recap = tutor.song?.recap, !recap.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("COSA HAI IMPARATO").font(.caption2.bold()).foregroundStyle(cardViolet)
                            ForEach(recap, id: \.self) { Text("• " + tutor.text($0)).font(.subheadline) }
                        }
                        .frame(maxWidth: 360, alignment: .leading)
                        .padding(12)
                        .background(cardViolet.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Button { tutor.practice() } label: { Label("Continua ad allenarti", systemImage: "infinity") }
                        .buttonStyle(.bordered).tint(.orange)
                    HStack(spacing: 12) {
                        Button { tutor.restart(); tutor.isPlaying = true } label: { Label("Ripeti", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(.bordered)
                        Button { tutor.loadNext() } label: { Label("Lezione successiva", systemImage: "arrow.right") }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .background(Color(white: 0.08))
        .sheet(isPresented: $importing) {
            LibraryView(current: tutor.title, done: tutor.done, titleText: tutor.titleText) { tutor.load(url: $0) }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button { importing = true } label: { Image(systemName: "music.note.list") }
            Text(tutor.isLesson ? tutor.titleText(tutor.title) : tutor.title).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            if tutor.isLesson {
                if !(tutor.song?.cards.isEmpty ?? true) {
                    Button { tutor.card == nil ? tutor.showCard(0) : tutor.closeCards() } label: {
                        Image(systemName: "book.fill")
                    }
                    .tint(tutor.card == nil ? .gray : cardViolet)
                }
                Button { tutor.hints.toggle() } label: {
                    Label(tutor.hints ? "Aiuto" : "Senza aiuto", systemImage: tutor.hints ? "lightbulb.fill" : "lightbulb.slash")
                }
                .tint(tutor.hints ? .yellow : .gray)
                if tutor.song?.info["loop"] != "ramp" {
                    Button { tutor.endless.toggle() } label: { Image(systemName: "infinity") }
                        .tint(tutor.endless ? .orange : .gray)
                        .accessibilityLabel("Allenamento infinito")
                }
            } else {
            Picker("Parte", selection: $tutor.hand) {
                Label("Melodia (1 dito)", systemImage: "hand.point.up.left").tag(Hand.melody)
                Label("Mano destra", systemImage: "hand.raised").tag(Hand.right)
                Label("Mano sinistra (bassi)", systemImage: "hand.raised.fill").tag(Hand.left)
                Label("Entrambe le mani", systemImage: "hands.clap").tag(Hand.both)
                Label("Ascolta", systemImage: "headphones").tag(Hand.none)
            }
            .pickerStyle(.menu).fixedSize()
            }
            Button { tutor.italianNames.toggle() } label: { Text(tutor.italianNames ? "Do" : "C").font(.body.bold()).frame(width: 28) }
                .accessibilityLabel("Nomi delle note")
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
        if let demo = tutor.demo {
            drawDemo(demo, ctx: ctx, kb: kb, rollH: rollH)
        } else if let song = tutor.song {
            for n in song.notes {
                if n.end < t { continue }
                if n.start > t + tutor.lookAhead { break }
                if n.isDrum || tutor.isHidden(n) { continue }
                let (pitch, ghosts) = tutor.lanes(n)
                let yBottom = min(rollH, rollH - (n.start - t) * pps)
                let yTop = rollH - (n.end - t) * pps
                // stessa nota, altre ottave: vanno bene uguale
                for p in ghosts where kb.onScreen(p) {
                    let g = kb.span(p)
                    let path = Path(roundedRect: CGRect(x: g.x + 2, y: yTop, width: g.w - 4, height: max(yBottom - yTop - 1, 4)),
                                    cornerRadius: min(g.w / 2.5, 6))
                    ctx.fill(path, with: .color(nextAmber.opacity(0.13)))
                    ctx.stroke(path, with: .color(nextAmber.opacity(0.35)), lineWidth: 1)
                }
                guard kb.onScreen(pitch) else { continue }
                let s = kb.span(pitch)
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
                        let name = tutor.noteName(pitch)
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
        // "Prossima" nota: ambra con bordo che pulsa e un pallino, mai verde come il tasto che stai premendo
        let expected = tutor.card == nil ? tutor.expected : []
        let alt = tutor.card == nil ? tutor.altKeys : []
        let demo = tutor.cardKeys
        let glow = tutor.glow
        let pulse = 0.55 + 0.45 * sin(Date().timeIntervalSinceReferenceDate * 5.5)
        func keyColor(_ p: Int, black: Bool) -> Color {
            let u = UInt8(p)
            if tutor.pressed.contains(u) { return (tutor.flash[u] ?? true) ? .green : .red }
            if demo.contains(u) { return black ? Color(red: 0.49, green: 0.23, blue: 0.93) : Color(red: 0.87, green: 0.84, blue: 1) }
            if expected.contains(u) { return black ? Color(red: 0.57, green: 0.25, blue: 0.05) : Color(red: 0.99, green: 0.9, blue: 0.54) }
            if alt.contains(u) { return black ? Color(red: 0.27, green: 0.1, blue: 0.01) : Color(red: 1, green: 0.976, blue: 0.906) }
            if let g = glow[p] {
                return tutor.effects.style == .sparkle ? Color(red: 0.8, green: 0.88, blue: 1) : g.opacity(0.85)
            }
            return black ? Color(white: 0.1) : .white
        }
        func ring(_ p: Int, _ r: CGRect) {
            guard !tutor.pressed.contains(UInt8(p)) else { return }
            if alt.contains(UInt8(p)) {
                ctx.stroke(Path(roundedRect: r.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 3), with: .color(nextAmber.opacity(0.45)), lineWidth: 1.5)
            }
            guard expected.contains(UInt8(p)) else { return }
            let lw = max(3, r.width * 0.12)
            ctx.stroke(Path(roundedRect: r.insetBy(dx: lw / 2, dy: lw / 2), cornerRadius: 3),
                       with: .color(nextAmber.opacity(pulse)), lineWidth: lw)
            let d = min(r.width * 0.36, 12)
            let up = labelHeight(p, r.width)       // subito sopra le scritte
            ctx.fill(Path(ellipseIn: CGRect(x: r.midX - d / 2, y: r.maxY - max(up, lw + 4) - 2 - d, width: d, height: d)),
                     with: .color(nextAmber))
        }
        for p in Keyboard.lowest...Keyboard.highest where !Keyboard.isBlack(p) && kb.onScreen(p) {
            let s = kb.span(p)
            let r = CGRect(x: s.x + 0.5, y: rollH, width: s.w - 1, height: keyH - 2)
            ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(keyColor(p, black: false)))
            ring(p, r)
        }
        for p in Keyboard.lowest...Keyboard.highest where Keyboard.isBlack(p) && kb.onScreen(p) {
            let s = kb.span(p)
            let r = CGRect(x: s.x, y: rollH, width: s.w, height: keyH * 0.62)
            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(keyColor(p, black: true)))
            ring(p, r)
        }
        if tutor.isLesson { drawLesson(ctx: ctx, kb: kb, size: size, rollH: rollH, keyH: keyH) }
        drawLabels(ctx: ctx, kb: kb, rollH: rollH, keyH: keyH)
    }

    /// Esempio della scheda aperta: note viola, con due secondi di anticipo.
    private func drawDemo(_ demo: Demo, ctx: GraphicsContext, kb: Keyboard, rollH: CGFloat) {
        let t = demo.time, pps = rollH / Demo.lead
        for n in demo.notes where n.end >= t && n.start <= t + Demo.lead && kb.onScreen(n.pitch) {
            let s = kb.span(n.pitch)
            let yBottom = min(rollH, rollH - (n.start - t) * pps)
            let h = max(yBottom - (rollH - (n.end - t) * pps) - 1, 4)
            ctx.fill(Path(roundedRect: CGRect(x: s.x + 1.5, y: yBottom - h, width: s.w - 3, height: h), cornerRadius: min(s.w / 2.5, 6)),
                     with: .color(cardViolet))
            if h > 22 && s.w > 18 {
                ctx.draw(Text(tutor.noteName(n.pitch)).font(.system(size: min(12, s.w * 0.4), weight: .semibold)).foregroundColor(.black.opacity(0.7)),
                         at: CGPoint(x: s.x + s.w / 2, y: yBottom - 10))
            }
        }
    }

    // Scritte in fondo a ogni tasto: numero nella scala (lezioni) sopra il nome della nota.
    /// "Sol♯" non entra in un tasto nero stretto: il segno va a capo.
    private func keyLabel(_ p: Int, _ w: CGFloat) -> (lines: [String], size: CGFloat) {
        let name = tutor.noteName(p), black = Keyboard.isBlack(p)
        if !black || !tutor.italianNames { return ([name], degreeSize(w, black: black)) }
        return w < 24 ? ([String(name.dropLast()), String(name.suffix(1))], min(10, w * 0.54)) : ([name], min(14, w * 0.41))
    }

    private func degreeSize(_ w: CGFloat, black: Bool) -> CGFloat { black ? min(14, w * 0.56) : min(16, w * 0.46) }

    /// Lezioni senza aiuto: tasti nudi, come su un piano vero (le schede di spiegazione le tengono).
    private func showLabels(_ w: CGFloat) -> Bool {
        w > 12 && (!tutor.isLesson || tutor.hints || tutor.card != nil)
    }

    private func labelHeight(_ p: Int, _ w: CGFloat) -> CGFloat {
        guard showLabels(w) else { return 0 }
        let l = keyLabel(p, w)
        return 7 + l.size * 1.05 * CGFloat(l.lines.count) + (tutor.isLesson ? degreeSize(w, black: Keyboard.isBlack(p)) * 1.05 : 0)
    }

    private func drawLabels(ctx: GraphicsContext, kb: Keyboard, rollH: CGFloat, keyH: CGFloat) {
        for p in Keyboard.lowest...Keyboard.highest where kb.onScreen(p) {
            let s = kb.span(p), black = Keyboard.isBlack(p)
            guard showLabels(s.w) else { continue }
            let l = keyLabel(p, s.w)
            let degree = tutor.isLesson ? tutor.scale.firstIndex(of: p % 12) : nil
            let alpha = tutor.isLesson && degree == nil ? 0.4 : 1.0     // fuori dalla scala: in secondo piano
            let x = s.x + s.w / 2
            var y = rollH + (black ? keyH * 0.62 : keyH - 2) - 5
            for line in l.lines.reversed() {
                ctx.draw(Text(line).font(.system(size: l.size, weight: .bold))
                            .foregroundColor((black ? Color.white : Color(white: 0.1)).opacity(alpha)),
                         at: CGPoint(x: x, y: y - l.size * 0.5))
                y -= l.size * 1.05
            }
            if let degree {
                let size = degreeSize(s.w, black: black)
                ctx.draw(Text("\(degree + 1)").font(.system(size: size, weight: .bold))
                            .foregroundColor(black ? lessonBlue : Color(red: 0.01, green: 0.52, blue: 0.78)),
                         at: CGPoint(x: x, y: y - size * 0.5))
            }
        }
    }

    /// Lezioni: zona arancione, pannello con parola/numero/consiglio.
    private func drawLesson(ctx: GraphicsContext, kb: Keyboard, size: CGSize, rollH: CGFloat, keyH: CGFloat) {
        let cue = tutor.cueStep?.cue
        if let z = cue?.zone {
            let x0 = kb.span(z.lowerBound).x, x1 = kb.span(z.upperBound).x + kb.span(z.upperBound).w
            let r = CGRect(x: x0, y: rollH - 26, width: x1 - x0, height: keyH + 26)
            ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(lessonOrange.opacity(0.22)))
            ctx.fill(Path(CGRect(x: x0, y: rollH - 26, width: x1 - x0, height: 22)), with: .color(lessonOrange))
            ctx.draw(Text("zona").font(.system(size: 13, weight: .heavy)).foregroundColor(.white),
                     at: CGPoint(x: (x0 + x1) / 2, y: rollH - 15))
        }
        // pannello (nascosto mentre leggi la spiegazione)
        guard let cue, tutor.card == nil else { return }
        var y: CGFloat = 50
        let x: CGFloat = 18
        if let goal = tutor.song?.info["goal"], tutor.time < (tutor.steps.first?.time ?? 0) + 0.5 {
            ctx.draw(Text(tutor.text(goal)).font(.system(size: 15)).foregroundColor(.white.opacity(0.75)),
                     at: CGPoint(x: x, y: 14), anchor: .topLeading)
        }
        let big = Text(tutor.label(cue.label)).font(.system(size: 58, weight: .bold, design: .rounded)).foregroundColor(.white)
        let num = Text("  " + cue.num).font(.system(size: 36, weight: .bold, design: .rounded)).foregroundColor(numColor(cue.num))
        ctx.draw(Text("\(big)\(num)"), at: CGPoint(x: x, y: y), anchor: .topLeading)
        y += 70
        if let meaning = tutor.explain(cue) {
            ctx.draw(Text(meaning).font(.system(size: 15)).foregroundColor(.white.opacity(0.75)),
                     at: CGPoint(x: x, y: y), anchor: .topLeading)
            y += 22
        }
        ctx.draw(Text(tutor.text(cue.say)).font(.system(size: 19, weight: .semibold)).foregroundColor(.white),
                 at: CGPoint(x: x, y: y), anchor: .topLeading)
        y += 28
        if tutor.hints, let freedom = tutor.freedom(cue) {
            ctx.draw(Text(freedom).font(.system(size: 13, weight: .medium)).foregroundColor(nextAmber),
                     at: CGPoint(x: x, y: y), anchor: .topLeading)
            y += 20
        }
        ctx.draw(Text("step \(tutor.stepNumber) di \(tutor.steps.count)" + (tutor.loops ? " · ∞ giro \(tutor.round)" : "")).font(.system(size: 13)).foregroundColor(.gray),
                 at: CGPoint(x: x, y: y), anchor: .topLeading)
        y += 22
        if Date().timeIntervalSince(tutor.messageTime) < 4 {
            ctx.draw(Text(tutor.message).font(.system(size: 19, weight: .heavy))
                        .foregroundColor(tutor.messageOK ? .green : Color(red: 1, green: 0.4, blue: 0.4)),
                     at: CGPoint(x: x, y: y), anchor: .topLeading)
        }
    }

    private func numColor(_ n: String) -> Color {
        n.contains("m") || n.contains("°") ? lessonPurple : n == "5" ? lessonOrange : lessonBlue
    }
}

/// Scheda di spiegazione: titolo, testo, voce + esempio da ascoltare, avanti/indietro, poi si parte.
struct CardView: View {
    @ObservedObject var tutor: Tutor
    let card: Card
    let index: Int
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "book.fill")
                Text("SPIEGAZIONE \(index + 1)/\(count)")
                Spacer()
                ForEach(0..<count, id: \.self) { k in
                    Capsule().fill(k <= index ? cardViolet : Color.white.opacity(0.12)).frame(width: 14, height: 5)
                }
            }
            .font(.caption2.bold()).foregroundStyle(cardViolet)
            Text(tutor.text(card.title)).font(.title3.bold())
            Text(tutor.text(card.text)).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !card.keys.isEmpty {
                Text("I tasti viola sono quelli di cui si parla: prova a suonarli.")
                    .font(.caption).foregroundStyle(cardViolet)
            }
            HStack(spacing: 10) {
                Button { tutor.explainCard(asked: true) } label: {
                    Label(tutor.speaking ? "Sto spiegando…" : card.play.isEmpty ? "Rileggi" : "Ascolta", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(.bordered)
                Button { tutor.voice.toggle() } label: { Image(systemName: tutor.voice ? "mic.fill" : "mic.slash") }
                    .tint(tutor.voice ? cardViolet : .gray)
                Spacer()
                if index > 0 {
                    Button { tutor.showCard(index - 1) } label: { Image(systemName: "arrow.left") }
                }
                if index == count - 1 {
                    Button { tutor.nextCard() } label: { Label("Inizia", systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { tutor.nextCard() } label: { Label("Avanti", systemImage: "arrow.right") }
                        .buttonStyle(.borderedProminent)
                }
            }
            if !tutor.devices.isEmpty {
                Text("Ultimo tasto a destra del piano = avanti").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: 560)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
    }
}
