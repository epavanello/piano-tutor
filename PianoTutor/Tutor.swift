import Foundation
import SwiftUI
import AVFoundation

enum Hand: String, CaseIterable, Identifiable {
    case melody = "Melodia", right = "Destra", left = "Sinistra", both = "Entrambe", none = "Ascolta"
    var id: String { rawValue }
}

private let italianLetters: [Character: String] = ["C": "Do", "D": "Re", "E": "Mi", "F": "Fa", "G": "Sol", "A": "La", "B": "Si"]
/// "F♯" → "Fa♯"
func italian(_ n: String) -> String { (n.first.flatMap { italianLetters[$0] } ?? "") + n.dropFirst() }

struct Step {
    let time: Double
    let pitches: Set<UInt8>
    var cue: Cue? = nil          // lezioni: regola di verifica dello step
    var order: [UInt8] = []      // lezioni: note in ordine di tempo (per "seq")
    var times: [Double] = []     // inizio di ogni nota di order: in "seq" il brano aspetta nota per nota
}

/// Motore "modalità attesa": il brano scorre e si ferma finché non suoni le note giuste.
/// Nelle lezioni ogni step ha una regola (Cue): note esatte, lettera, accordo in qualsiasi
/// ottava/rivolto, zona, sequenza, improvvisazione…
final class Tutor: ObservableObject {
    // Stato che aggiorna i controlli
    @Published var title = ""
    @Published var isPlaying = false
    @Published var speed: Double = 0.6
    @Published var hand: Hand = .melody { didSet { rebuildSteps(); seek(to: time); fitKeyboard() } }
    @Published var devices: [String] = [] { didSet { soundOn = devices.isEmpty } }
    @Published var soundOn = true          // suona dal telefono (automatico se non c'è MIDI)
    @Published var hits = 0
    @Published var misses = 0
    @Published var finished = false
    @Published var hints = true            // lezioni: illumina i tasti e mostra le note che scendono
    @Published var card: Int?              // lezioni: scheda di spiegazione aperta (nil = nessuna)
    @Published var voice = UserDefaults.standard.object(forKey: "voice") as? Bool ?? true { didSet { UserDefaults.standard.set(voice, forKey: "voice"); if !voice { stopDemo() } } }
    /// Lezioni completate: nome file → minimo di errori
    /// Nomi delle note: Do Re Mi oppure C D E. Uno alla volta, ovunque.
    @Published var italianNames = UserDefaults.standard.object(forKey: "italianNames") as? Bool ?? true { didSet { UserDefaults.standard.set(italianNames, forKey: "italianNames") } }
    @Published var endless = false { didSet { round = 1; cleanRuns = 0 } }   // allenamento infinito
    private(set) var round = 1
    private var base: Song?                // la lezione com'è nel file (ogni giro si mescola da qui)
    @Published private(set) var demo: Demo?   // esempio della scheda che sta scendendo
    @Published private(set) var done = UserDefaults.standard.dictionary(forKey: "done") as? [String: Int] ?? [:]
    @Published private(set) var speaking = false
    private(set) var demoKeys = Set<UInt8>()           // note della demo che suonano adesso (letto dal Canvas)
    private var demoItems: [DispatchWorkItem] = []
    private let narrator = Narrator()
    @Published private(set) var isLesson = false
    private(set) var currentURL: URL?

    // Stato per frame (letto dal Canvas, non pubblicato)
    private(set) var song: Song?
    private(set) var time: Double = 0
    private(set) var steps: [Step] = []
    private(set) var stepIndex = 0
    private(set) var satisfied = Set<UInt8>()
    private(set) var pressed = Set<UInt8>()
    private(set) var flash: [UInt8: Bool] = [:]     // ultima pressione: giusta/sbagliata
    private var lastTick: Date?
    private var autoIndex = 0                       // prossima nota da suonare in automatico
    private var autoActive: [(pitch: UInt8, end: Double, isRight: Bool, drum: Bool, hidden: Bool)] = []
    private var endHandled = false
    let effects = Effects()
    var scrollVelocity: Double = 0
    var maxFrameGap = 0.0                // diagnostica: fotogramma più lento (per i test)
    var scrubbing = false              // dito sulla timeline: il tempo lo decide il dito

    // Lezioni
    private(set) var message = ""                   // ultimo commento ("Giusto!", "Quello è C"…)
    private(set) var messageOK = true
    private(set) var messageTime = Date.distantPast
    private var seqPos = 0                          // "seq": prossima nota da suonare
    private var anchor: Int?                        // ultima nota giusta dello step: la guida si sposta lì vicino
    private var recent: [(pitch: UInt8, at: Date)] = []   // "chord": note suonate nell'ultimo secondo
    private var usedVoicings = Set<[UInt8]>()       // "unique"
    private var lastVoicing: [UInt8] = []           // "near"
    private var cleanRuns = 0                       // loop=ramp: giri puliti di fila
    let lessonTolerance = 1.0                       // nelle lezioni puoi anticipare di 1 s

    /// Tasti che "brillano" adesso: quelli premuti e quelli suonati in automatico.
    var glow: [Int: Color] {
        var g: [Int: Color] = [:]
        for a in autoActive where !a.drum && !a.hidden { g[Int(a.pitch)] = (a.isRight ? rightColor : leftColor) }
        for p in pressed {
            let right = hand == .left ? false : (hand == .right || hand == .melody ? true : Int(p) >= 60)
            g[Int(p)] = (flash[p] ?? true) ? (right ? rightColor : leftColor) : .red
        }
        return g
    }

    let lookAhead = 3.0          // secondi di brano visibili sopra la tastiera
    let earlyTolerance = 0.35    // puoi anticipare una nota di così tanto

    // Vista tastiera: primo tasto bianco visibile e quanti tasti bianchi stanno nello schermo
    var kbOffset: Double = 14
    var kbVisible: Double = 24

    private let midi = MIDIInput()
    private let sound = Sound()

    init() {
        midi.onNote = { [weak self] note, on in on ? self?.noteOn(note) : self?.noteOff(note) }
        midi.onDevicesChanged = { [weak self] in self?.devices = $0 }
        midi.connectAll()
        if let url = Bundle.main.url(forResource: "Einaudi - Nuvole Bianche", withExtension: "mid") {
            load(url: url)
        }
        if ProcessInfo.processInfo.arguments.contains("-demo") {   // per i test nel simulatore
            hand = .none; seek(to: 30); isPlaying = true
        }
    }

    func isPractice(_ n: Note) -> Bool {
        if n.isDrum { return false }
        switch hand {
        case .melody: return n.isMelody
        case .right: return n.isRight
        case .left: return !n.isRight
        case .both: return true
        case .none: return false
        }
    }

    func load(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let s = try? Song.load(url: url) else { return }
        stopDemo()
        song = s
        base = s
        endless = false
        viewBefore = nil
        title = s.title
        currentURL = url
        isLesson = s.isLesson
        cleanRuns = 0
        message = ""
        card = s.cards.isEmpty ? nil : 0
        if card == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.explainCard(0) } }
        if s.isLesson && hand != .right { hand = .right }   // nelle lezioni si suona la traccia "Lezione"
        rebuildSteps()
        restart()
        fitKeyboard()
    }

    /// Lezione (o brano) successivo nella libreria.
    func loadNext() {
        let items = LibraryItem.all
        guard let cur = currentURL?.lastPathComponent,
              let i = items.firstIndex(where: { $0.url.lastPathComponent == cur }),
              i + 1 < items.count else { return }
        load(url: items[i + 1].url)
    }

    /// Zoom automatico sulle note della mano che stai studiando.
    func fitKeyboard() {
        let all = (song?.notes ?? []).filter { !$0.isDrum }
        var ps = (hand == .none ? all : all.filter(isPractice)).map { Int($0.pitch) }
        if song?.isLesson == true { ps = [48, 88] }      // lezioni: Do3…Mi6, tutte e tre le zone
        guard let lo = ps.min(), let hi = ps.max() else { return }
        let a = Double(Keyboard.whiteIndex(lo)), b = Double(Keyboard.whiteIndex(hi))
        panTo = nil
        kbVisible = Keyboard.clampVisible(max(b - a + 3, 10))
        kbOffset = a - (kbVisible - (b - a + 1)) / 2
        clampOffset()
    }

    /// Pulsanti: più/meno tasti (centrato) e spostamento di un'ottava.
    func zoomKeys(by delta: Double) {
        let center = kbOffset + kbVisible / 2
        kbVisible = Keyboard.clampVisible(kbVisible + delta)
        kbOffset = center - kbVisible / 2
        clampOffset()
    }

    func shiftKeys(by whites: Double) {
        panTo = nil
        kbOffset += whites
        clampOffset()
    }

    private var panTo: Double?                                      // dove sta scivolando la tastiera
    private var viewBefore: (offset: Double, visible: Double)?      // vista prima che gli esempi la spostassero

    func stopPan() { panTo = nil }

    /// Sposta la tastiera solo se qualcuno di questi tasti è fuori schermo.
    private func reveal(_ ps: [Int]) {
        guard let lo = ps.min(), let hi = ps.max() else { return }
        let a = Double(Keyboard.whiteIndex(lo)), b = Double(Keyboard.whiteIndex(hi)) + 1
        if a >= kbOffset && b <= kbOffset + kbVisible { return }
        kbVisible = Keyboard.clampVisible(max(kbVisible, b - a + 1))
        panTo = min(max((a + b) / 2 - kbVisible / 2, 0), Double(Keyboard.totalWhites) - kbVisible)
        clampOffset()
    }

    func clampOffset() {
        kbOffset = min(max(kbOffset, 0), Double(Keyboard.totalWhites) - kbVisible)
    }

    private func rebuildSteps() {
        guard let song else { steps = []; return }
        if song.isLesson {
            let cues = song.cues
            steps = cues.indices.map { i in
                let c = cues[i]
                let end = i + 1 < cues.count ? cues[i + 1].time : .infinity
                let ns = song.notes.filter { $0.isRight && $0.start >= c.time - 0.01 && $0.start < end - 0.01 }
                return Step(time: c.time, pitches: Set(ns.map(\.pitch)), cue: c, order: ns.map(\.pitch), times: ns.map(\.start))
            }
            return
        }
        var result: [Step] = []
        var curTime = -1.0
        var cur = Set<UInt8>()
        for n in song.notes where isPractice(n) {
            if n.start - curTime < 0.05 { cur.insert(n.pitch) }
            else {
                if !cur.isEmpty { result.append(Step(time: curTime, pitches: cur)) }
                curTime = n.start; cur = [n.pitch]
            }
        }
        if !cur.isEmpty { result.append(Step(time: curTime, pitches: cur)) }
        steps = result
    }

    // MARK: controlli

    func restart() {
        let first = steps.first?.time ?? 0
        seek(to: max(0, first - 2))
        hits = 0; misses = 0; finished = false
        isPlaying = false
        usedVoicings = []; lastVoicing = []
    }

    func seek(to t: Double) {
        time = max(0, t)
        stepIndex = Self.lowerBound(steps.count) { steps[$0].time >= time - 0.001 }
        satisfied = []
        seqPos = 0; recent = []; anchor = nil
        endHandled = false
        if finished { finished = false }      // pubblica solo se cambia: seek gira anche dentro il disegno
        if !autoActive.isEmpty { stopAuto() }
        let notes = song?.notes ?? []
        autoIndex = Self.lowerBound(notes.count) { notes[$0].start >= time - 0.001 }
    }

    /// Ricerca binaria: primo indice per cui la condizione è vera.
    private static func lowerBound(_ count: Int, _ ok: (Int) -> Bool) -> Int {
        var lo = 0, hi = count
        while lo < hi { let mid = (lo + hi) / 2; if ok(mid) { hi = mid } else { lo = mid + 1 } }
        return lo
    }

    private func stopAuto() {
        for a in autoActive { sound.stop(a.pitch, drum: a.drum) }
        autoActive = []
    }

    /// Il telefono suona le note che non stai studiando (tutto, in modalità "Nessuna").
    private func playAuto(upTo t: Double) {
        guard let notes = song?.notes else { return }
        while autoIndex < notes.count && notes[autoIndex].start <= t {
            let n = notes[autoIndex]
            if !isPractice(n) {
                sound.play(n.pitch, velocity: n.isDrum ? 60 : 75, drum: n.isDrum)
                autoActive.append((n.pitch, n.end, n.isRight, n.isDrum, isHidden(n)))
            }
            autoIndex += 1
        }
        autoActive.removeAll { a in
            if a.end <= t { sound.stop(a.pitch, drum: a.drum); return true }
            return false
        }
    }

    func rewind() { seek(to: time - 5) }

    func togglePlay() {
        if card != nil { closeCards() }
        if finished { restart() }
        scrollVelocity = 0
        isPlaying.toggle()
        if !isPlaying { stopAuto() }
    }

    // MARK: ciclo per frame

    /// Dove si ferma il brano per questo step: in "seq" sulla prossima nota da suonare, non sulla prima.
    func waitAt(_ s: Step) -> Double {
        guard s.cue?.mode == "seq", !s.times.isEmpty else { return s.time }
        return s.times[min(seqPos, s.times.count - 1)]
    }

    var isWaiting: Bool {
        isPlaying && stepIndex < steps.count && (steps[stepIndex].cue?.blocks ?? true)
            && time >= waitAt(steps[stepIndex]) - 0.0001
    }

    func tick(now: Date) {
        defer { lastTick = now }
        guard let last = lastTick else { return }
        maxFrameGap = max(maxFrameGap, now.timeIntervalSince(last))
        let dt = min(now.timeIntervalSince(last), 0.1)
        effects.update(dt: dt, glow: glow)
        if let p = panTo {
            kbOffset += (p - kbOffset) * min(1, dt * 10)
            if abs(p - kbOffset) < 0.02 { panTo = nil }
        }
        if abs(scrollVelocity) > 0.05 {                 // inerzia dello scorrimento
            seek(to: min(max(0, time + scrollVelocity * dt), song?.duration ?? 0))
            scrollVelocity *= exp(-1.5 * dt)
            if time <= 0 || time >= (song?.duration ?? 0) { scrollVelocity = 0 }
        } else { scrollVelocity = 0 }
        guard isPlaying, !scrubbing else { return }
        var t = time + dt * speed
        // Gli step "free"/"listen" non fermano il brano: si attraversano
        while stepIndex < steps.count, let c = steps[stepIndex].cue, !c.blocks, steps[stepIndex].time <= t {
            stepIndex += 1
        }
        if stepIndex < steps.count {
            t = max(time, min(t, waitAt(steps[stepIndex])))   // aspetta il giocatore (senza mai tornare indietro)
        } else if let song, t > song.duration + 1, !endHandled {
            endHandled = true
            DispatchQueue.main.async { self.songEnded() }
        }
        time = t
        playAuto(upTo: t)
    }

    private func markDone() {
        // scorrere fino in fondo senza suonare non conta
        guard isLesson, hits > 0, let f = currentURL?.lastPathComponent else { return }
        done[f] = min(done[f] ?? .max, misses)
        UserDefaults.standard.set(done, forKey: "done")
    }

    /// La lezione ricomincia da sola?
    var loops: Bool { endless || song?.info["loop"] == "ramp" }

    /// Da "Lezione completata": si continua con un giro nuovo.
    func practice() {
        endless = true
        shuffle()
        restart()
        isPlaying = true
    }

    /// Riordina gli step per il giro dopo. "mix=n:da:a" (tools/make_lessons.py): i gruppi di n step si
    /// scambiano di posto, quelli fuori da…a restano fermi. Senza "mix" l'ordine è la lezione.
    private func shuffle() {
        guard let b = base, let mix = b.info["mix"], let first = b.cues.first else { return }
        let cs = b.cues
        let m = mix.split(separator: ":").compactMap { Int($0) }
        guard let n = m.first, n > 0 else { return }
        let from = m[safe: 1] ?? 0, to = min(m[safe: 2] ?? cs.count, cs.count)
        var groups = stride(from: from, to: to, by: n).map { Array($0..<min($0 + n, to)) }
        func key(_ g: [Cue]) -> String { g.map { $0.label + $0.say }.joined(separator: ",") }
        let before = from == 0 ? key(Array((song?.cues ?? []).suffix(n))) : ""
        // lo stesso step due volte di fila sembra un blocco: qualche tentativo per evitarlo
        for _ in 0..<20 {
            groups.shuffle()
            let ks = [before] + groups.map { g in key(g.map { cs[$0] }) }
            if zip(ks, ks.dropFirst()).allSatisfy({ $0 != $1 }) { break }
        }
        let order = Array(0..<from) + groups.flatMap { $0 } + Array(to..<cs.count)
        var cues: [Cue] = [], notes: [Note] = []
        var t = first.time
        for i in order {
            let start = cs[i].time
            let end = i + 1 < cs.count ? cs[i + 1].time : b.info["end"].flatMap { Double($0) } ?? b.duration
            var c = cs[i]; c.time = t
            cues.append(c)
            for x in b.notes where x.start >= start - 0.01 && x.start < end - 0.01 {
                var y = x; y.start += t - start; y.end += t - start
                notes.append(y)
            }
            t += end - start
        }
        notes.sort { ($0.start, $0.pitch) < ($1.start, $1.pitch) }
        song?.cues = cues
        song?.notes = notes
        rebuildSteps()
    }

    private func songEnded() {
        if loops {
            if endless { markDone() }
            // Lento per andare veloce: 2 giri puliti → +5% di velocità, un errore → si resta lì
            cleanRuns = misses == 0 && hits > 0 ? cleanRuns + 1 : 0
            if cleanRuns >= 2 {
                cleanRuns = 0
                if !endless { markDone() }  // questa lezione gira all'infinito: il traguardo sono 2 giri puliti
                speed = min(speed + 0.05, 1.2)
                say("2 giri puliti: velocità \(Int(speed * 100))%", true)
            } else {
                say(misses == 0 ? "Giro pulito! Ancora uno e si accelera" : "\(misses) errori: si resta a \(Int(speed * 100))%", misses == 0)
            }
            round += 1
            if endless { shuffle() }
            restart()
            isPlaying = true
        } else {
            isPlaying = false
            finished = true
            markDone()
            if isLesson { say("Lezione completata! ✓\(hits) ✗\(misses)", true) }
        }
    }

    // MARK: input dalla tastiera

    /// Scheda successiva, o si parte se era l'ultima.
    func nextCard() {
        guard let i = card else { return }
        if i + 1 < (song?.cards.count ?? 0) { showCard(i + 1) } else { closeCards(); isPlaying = true }
    }

    /// Tasto più a destra visto sulla tastiera MIDI (61 tasti finiscono a 96, 88 a 108)
    private var topKey = UserDefaults.standard.object(forKey: "topKey") as? Int ?? 96

    /// "Avanti" senza toccare lo schermo: l'ultimo tasto del piano scorre schede e lezioni finite.
    private func shortcut(_ p: Int) -> Bool {
        guard p >= topKey else { return false }
        if p > topKey { topKey = p; UserDefaults.standard.set(p, forKey: "topKey") }
        if finished && isLesson { loadNext() } else if card != nil { nextCard() } else { return false }
        return true
    }

    func noteOn(_ p: UInt8, fromScreen: Bool = false) {
        if !fromScreen && shortcut(Int(p)) { return }
        pressed.insert(p)
        if soundOn || fromScreen { sound.play(p) }
        if card != nil { return }            // stai leggendo la spiegazione: suoni libero, non parte nulla
        if !isPlaying && !finished { isPlaying = true }
        if isLesson { lessonNote(p); return }
        guard stepIndex < steps.count else { return }
        let step = steps[stepIndex]
        if step.pitches.contains(p) && step.time - time <= earlyTolerance {
            satisfied.insert(p)
            flash[p] = true
            if satisfied.isSuperset(of: step.pitches) {
                stepIndex += 1
                satisfied = []
                hits += 1
            }
        } else {
            flash[p] = false
            misses += 1
        }
    }

    func noteOff(_ p: UInt8) {
        pressed.remove(p)
        sound.stop(p)
        // mani staccate: porta sullo schermo le prossime note (magari ti sei spostato, o è cambiata la zona)
        guard pressed.isEmpty, isLesson, isPlaying, hints, stepIndex < steps.count,
              let c = steps[stepIndex].cue, c.blocks, c.hint else { return }
        reveal(c.mode == "seq" ? Array(placement.dropFirst(seqPos)) : placement)
    }

    /// Note attese adesso (per illuminare i tasti da premere).
    var expected: Set<UInt8> {
        guard stepIndex < steps.count else { return [] }
        let s = steps[stepIndex]
        if let c = s.cue {
            guard hints, c.hint, c.blocks, waitAt(s) - time <= lessonTolerance else { return [] }
            switch c.mode {
            case "seq": return seqPos < s.order.count ? [UInt8(placement[seqPos])] : []
            case "chord": return Set(placement.map { UInt8($0) })
            case "word": return []
            default: return s.pitches.subtracting(satisfied)
            }
        }
        return s.time - time <= earlyTolerance ? s.pitches.subtracting(satisfied) : []
    }

    // MARK: guida (posizione suggerita e alternative)

    private func isNear(_ x: Int) -> Bool {
        lastVoicing.isEmpty || lastVoicing.contains { abs(Int($0) - x) <= 3 }
    }

    /// Regole di zona, basso e "muovi poco" di uno step accordo.
    private func fits(_ c: Cue, _ v: [Int]) -> Bool {
        if let z = c.zone, !v.allSatisfy({ z.contains($0) }) { return false }
        if let b = c.opts["bass"].flatMap({ Int($0) }), v[0] % 12 != b { return false }
        return c.opts["near"] == nil || v.allSatisfy(isNear)
    }

    /// Dove la guida mostra lo step (parallelo a order): il posto suggerito, o quello in cui stai suonando.
    var placement: [Int] {
        guard stepIndex < steps.count, let c = steps[stepIndex].cue else { return [] }
        let order = steps[stepIndex].order.map { Int($0) }
        if c.mode == "seq" {
            let shift = seqPos > 0 ? anchor.map { $0 - order[seqPos - 1] } ?? 0 : 0
            return order.map { min(max($0 + shift, 0), 127) }
        }
        if c.mode != "chord" || order.isEmpty || (anchor == nil && fits(c, order)) { return order }
        // tutte le posizioni strette dell'accordo che rispettano le regole
        let pcs = Set(order.map { $0 % 12 })
        let all = (Keyboard.lowest...Keyboard.highest).compactMap { lo -> [Int]? in
            let v = (lo..<min(lo + 12, Keyboard.highest + 1)).filter { pcs.contains($0 % 12) }
            return v.first == lo && v.count == pcs.count && fits(c, v) ? v : nil
        }
        func cost(_ v: [Int]) -> Int { zip(v, order).reduce(0) { $0 + abs($1.0 - $1.1) } }
        for must in [recent.map { Int($0.pitch) }, anchor.map { [$0] } ?? [], []] {
            let ok = all.filter { v in must.allSatisfy { v.contains($0) } }
            if let best = ok.min(by: { cost($0) < cost($1) }) { return best }
        }
        return order
    }

    /// Altri tasti in cui una nota dello step va altrettanto bene (nessuno, una volta scelto il posto).
    private func alternatives(_ c: Cue, _ pitch: Int) -> [Int] {
        guard anchor == nil, ["pc", "seq", "chord"].contains(c.mode) else { return [] }
        if let b = c.opts["bass"].flatMap({ Int($0) }), pitch % 12 != b { return [] }     // si parte dal basso
        let shown = c.mode == "seq" ? [pitch] : placement
        return (Keyboard.lowest...Keyboard.highest).filter { p in
            p % 12 == pitch % 12 && !shown.contains(p) && (c.zone?.contains(p) ?? true)
                && (c.opts["near"] == nil || isNear(p))
        }
    }

    /// Nota che scende → tasto su cui cade, più le corsie fantasma (solo per lo step corrente).
    func lanes(_ n: Note) -> (pitch: Int, ghosts: [Int]) {
        if n.isRight, stepIndex < steps.count, let c = steps[stepIndex].cue, c.blocks {
            let s = steps[stepIndex]
            if let k = s.order.indices.first(where: { s.order[$0] == n.pitch && s.times[$0] == n.start }) {
                let p = placement[safe: k] ?? Int(n.pitch)
                return (p, alternatives(c, p))
            }
        }
        return (Int(n.pitch), [])
    }

    /// Tasti illuminati piano: le stesse note nelle altre ottave.
    var altKeys: Set<UInt8> {
        guard isLesson, stepIndex < steps.count, let c = steps[stepIndex].cue else { return [] }
        return Set(expected.flatMap { alternatives(c, Int($0)) }.map { UInt8($0) })
    }

    /// Quanta libertà lascia lo step.
    func freedom(_ c: Cue) -> String? {
        if c.mode == "exact" { return "Solo questo tasto" }
        guard ["pc", "seq", "chord"].contains(c.mode) else { return nil }
        if c.zone != nil { return "Solo nella zona arancione" }
        if c.opts["near"] != nil { return "Vicino all’accordo di prima" }
        if c.opts["bass"] != nil { return "Qualsiasi ottava, nota in basso fissa" }
        return c.mode == "chord" ? "Qualsiasi ottava e ordine" : "Qualsiasi ottava"
    }

    // MARK: spiegazioni (schede prima della lezione)

    /// Tasti illuminati dalla scheda: durante la demo quelli che suonano, altrimenti quelli di cui si parla.
    var cardKeys: Set<UInt8> {
        guard let i = card, let c = song?.cards[safe: i] else { return [] }
        return demoKeys.isEmpty ? Set(c.keys) : demoKeys
    }

    func stopDemo() {
        demoItems.forEach { $0.cancel() }
        demoItems = []
        demoKeys.forEach { sound.stop($0) }
        if demo != nil { demo = nil }
        demoKeys = []
        narrator.stop()
        if speaking { speaking = false }
    }

    private func after(_ t: Double, _ f: @escaping () -> Void) {
        let w = DispatchWorkItem(block: f)
        demoItems.append(w)
        DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: w)
    }

    /// Fa vedere e ascoltare l'esempio: le note scendono come nell'esercizio, i tasti si accendono a tempo.
    func playCard(_ i: Int? = nil) {
        stopDemo()
        guard let i = i ?? card, let c = song?.cards[safe: i], !c.play.isEmpty else { return }
        if viewBefore == nil { viewBefore = (kbOffset, kbVisible) }
        reveal(c.play.flatMap { $0 }.map { Int($0) })
        var notes: [(pitch: Int, start: Double, end: Double)] = []
        var t = Demo.lead
        for g in c.play {
            let dur = g.count > 1 ? 1.2 : 0.5
            notes += g.map { (Int($0), t, t + dur * 0.95) }
            after(t) { [weak self] in g.forEach { self?.sound.play($0, velocity: 80) }; self?.demoKeys = Set(g) }
            after(t + dur * 0.95) { [weak self] in g.forEach { self?.sound.stop($0) } }
            t += dur
        }
        demo = Demo(notes: notes, start: Date())
        after(t + 0.15) { [weak self] in self?.stopDemo() }
    }

    /// Spiega la scheda: prima la voce (se attiva), poi la demo. Senza voce la demo parte solo se la chiedi (stai leggendo).
    func explainCard(_ i: Int? = nil, asked: Bool = false) {
        stopDemo()
        guard let i = i ?? card, let c = song?.cards[safe: i] else { return }
        guard voice else { if asked { playCard(i) }; return }
        speaking = true
        let speech = text("\(c.title). \(c.text)")
            .replacingOccurrences(of: "♯", with: " diesis").replacingOccurrences(of: "♭", with: " bemolle")
        narrator.speak(speech) { [weak self] in
            guard let self else { return }
            self.speaking = false
            if self.card == i { self.playCard(i) }
        }
    }

    func showCard(_ i: Int) {
        guard let n = song?.cards.count, n > 0 else { return }
        isPlaying = false
        card = min(max(i, 0), n - 1)
        explainCard()
    }

    func closeCards() {
        stopDemo()
        card = nil
        panTo = nil
        if let v = viewBefore { (kbOffset, kbVisible) = v }
        viewBefore = nil
        if stepIndex < steps.count { reveal(steps[stepIndex].pitches.map { Int($0) }) }
    }

    // MARK: lezioni

    /// Step da mostrare a schermo: quello che aspetta, oppure quello in corso (free/listen).
    var cueStep: Step? {
        guard isLesson, !steps.isEmpty else { return nil }
        if stepIndex < steps.count, waitAt(steps[stepIndex]) - time <= lessonTolerance { return steps[stepIndex] }
        let i = Self.lowerBound(steps.count) { steps[$0].time > time + 0.001 } - 1
        return i >= 0 ? steps[i] : steps[0]
    }

    var stepNumber: Int {
        guard let s = cueStep else { return 0 }
        return (steps.firstIndex { $0.time == s.time } ?? 0) + 1
    }

    /// Lezioni: nota da non mostrare (aiuto spento o step "nohint": lì anche la band svelerebbe la risposta).
    func isHidden(_ n: Note) -> Bool {
        guard isLesson else { return false }
        if n.isRight && !hints { return true }
        let i = Self.lowerBound(steps.count) { steps[$0].time > n.start + 0.001 } - 1
        return i >= 0 && steps[i].cue?.hint == false
    }

    var scale: [Int] { song?.scale ?? [0, 2, 4, 5, 7, 9, 11] }

    private func letter(_ pc: Int) -> String {
        let sharp = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "B♭", "B"]
        let flat = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
        let song = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "G♯", "A", "B♭", "B"]
        let names = !isLesson ? song : self.song?.info["key"] == "F" ? flat : sharp
        return names[((pc % 12) + 12) % 12]
    }

    /// Nome della nota nella notazione scelta
    func noteName(_ pc: Int) -> String { label(letter(pc)) }

    /// Divide "Am" in ("A", "m"); nil se non è una nota o un accordo.
    private func chordParts(_ s: String) -> (root: String, quality: String)? {
        var root = s, q = ""
        if let l = root.last, l == "m" || l == "°" { q = String(l); root.removeLast() }
        guard let f = root.first, italianLetters[f] != nil, ["", "♯", "♭"].contains(String(root.dropFirst())) else { return nil }
        return (root, q)
    }

    /// Etichetta grande: "Am" → "La m" (ciò che non è nota o accordo resta com'è)
    func label(_ s: String) -> String {
        guard italianNames, let (root, q) = chordParts(s) else { return s }
        return italian(root) + (q == "m" ? " m" : q)
    }

    /// I testi segnano le note: {G}, {Am} ("La minore"), {Am!} ("La m")
    func text(_ s: String) -> String {
        let parts = s.components(separatedBy: "{")
        return parts[0] + parts.dropFirst().map { part -> String in
            guard let end = part.firstIndex(of: "}") else { return "{" + part }
            var n = String(part[..<end])
            let short = n.hasSuffix("!")
            if short { n.removeLast() }
            let rest = part[part.index(after: end)...]
            if italianNames, !short, let (root, q) = chordParts(n), !q.isEmpty {
                return italian(root) + (q == "m" ? " minore" : " diminuito") + rest
            }
            return label(n) + rest
        }.joined()
    }

    /// I titoli vengono dai nomi dei file: "La scala di G" → "La scala di Sol"
    func titleText(_ s: String) -> String {
        let w = s.components(separatedBy: " ")
        guard w.count > 2, ["di", "in", "nero"].contains(w[w.count - 2]) else { return s }
        return (w.dropLast() + [label(w[w.count - 1])]).joined(separator: " ")
    }

    /// Significato dei simboli dello step: "La minore: La – Do – Mi · 2m = parte dalla nota 2 della scala di Sol"
    func explain(_ c: Cue) -> String? {
        guard c.opts["reveal"] == nil, let (root, q) = chordParts(c.label),      // con reveal il nome è la risposta
              let pc = (0..<12).first(where: { letter($0) == root }) else { return nil }
        let degree = scale.firstIndex(of: pc).map { $0 + 1 }
        let place = "della scala di \(label(song?.info["key"] ?? "C"))"
        if c.mode == "exact" || c.mode == "pc" { return degree.map { "Nota \($0) \(place)" } }
        let steps = q == "m" ? [0, 3, 7] : q == "°" ? [0, 3, 6] : [0, 4, 7]
        let quality = q == "m" ? "minore" : q == "°" ? "diminuito" : "maggiore"
        let notes = steps.map { noteName(pc + $0) }.joined(separator: " – ")
        let number = c.num.isEmpty ? "" : degree.map { " · \(c.num) = parte dalla nota \($0) \(place)" } ?? ""
        return "\(label(root)) \(quality): \(notes)\(number)"
    }

    /// Le 7 triadi della tonalità: classi di nota, nome e numero.
    private var triads: [(pcs: Set<Int>, name: String)] {
        let s = scale
        return (0..<7).map { d in
            let q = [1, 4, 5].contains(d + 1) ? "" : d == 6 ? "°" : "m"
            return (Set([s[d], s[(d + 2) % 7], s[(d + 4) % 7]]), "\(label(letter(s[d]) + q)) (\(d == 6 ? "7°" : "\(d + 1)\(q)"))")
        }
    }

    private func say(_ text: String, _ ok: Bool) {
        message = text; messageOK = ok; messageTime = Date()
    }

    private func wrong(_ p: UInt8, _ text: String) {
        flash[p] = false
        misses += 1
        say(text, false)
    }

    private func pass(_ c: Cue, _ text: String) {
        stepIndex += 1
        hits += 1
        satisfied = []; seqPos = 0; recent = []; anchor = nil
        say(c.opts["reveal"].map { "Giusto: " + self.text($0) } ?? text, true)
    }

    /// Note dell'accordo che stai costruendo: suonate nell'ultimo secondo o ancora tenute.
    private func strike(_ p: UInt8, _ now: Date) {
        recent = recent.filter { $0.pitch != p && (now.timeIntervalSince($0.at) < 1.0 || pressed.contains($0.pitch)) } + [(p, now)]
    }

    private func lessonNote(_ p: UInt8) {
        let pc = Int(p) % 12

        // Step che non blocca in corso (improvvisa / ascolta)?
        let i = Self.lowerBound(steps.count) { steps[$0].time > time + 0.001 } - 1
        let blockingNear = stepIndex < steps.count && (steps[stepIndex].cue?.blocks ?? true)
            && waitAt(steps[stepIndex]) - time <= lessonTolerance
        if !blockingNear, i >= 0, let c = steps[i].cue, !c.blocks {
            if c.mode == "free" {
                if scale.contains(pc) { flash[p] = true; hits += 1 } else { wrong(p, "\(noteName(pc)) è fuori dalla scala") }
            } else {
                wrong(p, "Shh: ascolta, poi tocca a te")
            }
            return
        }
        guard blockingNear, let c = steps[stepIndex].cue else { return }
        let s = steps[stepIndex]
        let target = Set(s.pitches.map { Int($0) % 12 })

        switch c.mode {
        case "exact":
            guard s.pitches.contains(p) else { return wrong(p, "Non è \(label(c.label)): riprova") }
            satisfied.insert(p); flash[p] = true
            if satisfied.isSuperset(of: s.pitches) { pass(c, "Giusto!") }

        case "pc":
            guard target.contains(pc) else { return wrong(p, "Quello è \(noteName(pc))") }
            flash[p] = true
            pass(c, "Giusto: \(noteName(pc))")

        case "seq":
            guard seqPos < s.order.count else { return }
            guard pc == Int(s.order[seqPos]) % 12 else {
                // si resta sulla nota che il brano sta aspettando
                return wrong(p, "Riprova: ora \(noteName(Int(s.order[seqPos]) % 12))")
            }
            flash[p] = true
            anchor = Int(p)
            seqPos += 1
            if seqPos >= s.order.count { pass(c, "Bene, \(label(c.label)) una nota alla volta!") }

        case "word":
            let now = Date()
            strike(p, now)
            let have = Set(recent.map { Int($0.pitch) % 12 })
            guard triads.contains(where: { $0.pcs.isSuperset(of: have) }) else {
                recent = []
                return wrong(p, "Non è una parola della tonalità: riprova")
            }
            flash[p] = true
            if let t = triads.first(where: { $0.pcs == have }) { pass(c, "Hai suonato \(t.name)") }

        default:  // "chord": stesse note in qualsiasi ottava e rivolto (+ zona, basso, unique, near)
            let now = Date()
            guard target.contains(pc) else {
                recent.removeAll { !pressed.contains($0.pitch) }
                return wrong(p, "\(noteName(pc)) non è nella parola \(label(c.label))")
            }
            flash[p] = true
            strike(p, now)
            anchor = Int(p)
            let voicing = Array(Set(recent.map { $0.pitch })).sorted()
            guard Set(voicing.map { Int($0) % 12 }).isSuperset(of: target) else { return }
            recent = []
            anchor = nil                 // se sotto viene rifiutato, la guida torna in un posto valido
            if let z = c.zone, !voicing.allSatisfy({ z.contains(Int($0)) }) {
                return say("Accordo giusto, ma suonalo nella zona arancione", false)
            }
            if let b = c.opts["bass"].flatMap({ Int($0) }), Int(voicing[0]) % 12 != b {
                return say("Giusto, ma con \(noteName(b)) in basso", false)
            }
            if c.opts["unique"] != nil {
                guard !usedVoicings.contains(voicing) else { return say("Già fatto così: cambia rivolto o zona", false) }
                usedVoicings.insert(voicing)
            }
            if c.opts["near"] != nil, !lastVoicing.isEmpty {
                let far = voicing.contains { v in lastVoicing.map { abs(Int($0) - Int(v)) }.min()! > 3 }
                if far { return say("Giusto, ma muovi meno le dita (max 3 semitoni)", false) }
            }
            lastVoicing = voicing
            pass(c, "Giusto! Con \(noteName(Int(voicing[0]) % 12)) in basso")
        }
    }
}

/// Esempio di una scheda: note che scendono con un po' di anticipo, così vedi la forma prima di sentirla.
struct Demo {
    static let lead = 2.0        // secondi tra quando vedi la prima nota e quando la senti
    let notes: [(pitch: Int, start: Double, end: Double)]
    let start: Date
    var time: Double { Date().timeIntervalSince(start) }
}

/// Voce italiana che legge le spiegazioni.
final class Narrator: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var done: (() -> Void)?

    override init() { super.init(); synth.delegate = self }

    func speak(_ text: String, done: @escaping () -> Void) {
        self.done = done
        let u = AVSpeechUtterance(string: text)
        let it = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("it") }
        u.voice = it.first { $0.quality != .default } ?? it.first ?? AVSpeechSynthesisVoice(language: "it-IT")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        synth.speak(u)
    }

    func stop() {
        done = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        let d = done; done = nil
        DispatchQueue.main.async { d?() }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
