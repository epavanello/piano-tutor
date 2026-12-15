import Foundation
import SwiftUI

enum Hand: String, CaseIterable, Identifiable {
    case melody = "Melodia", right = "Destra", left = "Sinistra", both = "Entrambe", none = "Ascolta"
    var id: String { rawValue }
}

struct Step {
    let time: Double
    let pitches: Set<UInt8>
}

/// Motore "modalità attesa": il brano scorre e si ferma finché non suoni le note giuste.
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
    private var autoActive: [(pitch: UInt8, end: Double, isRight: Bool)] = []
    let effects = Effects()
    var scrollVelocity: Double = 0
    var maxFrameGap = 0.0                // diagnostica: fotogramma più lento (per i test)
    var scrubbing = false              // dito sulla timeline: il tempo lo decide il dito

    /// Tasti che "brillano" adesso: quelli premuti e quelli suonati in automatico.
    var glow: [Int: Color] {
        var g: [Int: Color] = [:]
        for a in autoActive { g[Int(a.pitch)] = (a.isRight ? rightColor : leftColor) }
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
        song = s
        title = s.title
        rebuildSteps()
        restart()
        fitKeyboard()
    }

    /// Zoom automatico sulle note della mano che stai studiando.
    func fitKeyboard() {
        let all = song?.notes ?? []
        let ps = (hand == .none ? all : all.filter(isPractice)).map { Int($0.pitch) }
        guard let lo = ps.min(), let hi = ps.max() else { return }
        let a = Double(Keyboard.whiteIndex(lo)), b = Double(Keyboard.whiteIndex(hi))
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
        kbOffset += whites
        clampOffset()
    }

    func clampOffset() {
        kbOffset = min(max(kbOffset, 0), Double(Keyboard.totalWhites) - kbVisible)
    }

    private func rebuildSteps() {
        guard let song else { steps = []; return }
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
    }

    func seek(to t: Double) {
        time = max(0, t)
        stepIndex = Self.lowerBound(steps.count) { steps[$0].time >= time - 0.001 }
        satisfied = []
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
        for a in autoActive { sound.stop(a.pitch) }
        autoActive = []
    }

    /// Il telefono suona le note che non stai studiando (tutto, in modalità "Nessuna").
    private func playAuto(upTo t: Double) {
        guard let notes = song?.notes else { return }
        while autoIndex < notes.count && notes[autoIndex].start <= t {
            let n = notes[autoIndex]
            if !isPractice(n) {
                sound.play(n.pitch, velocity: 75)
                autoActive.append((n.pitch, n.end, n.isRight))
            }
            autoIndex += 1
        }
        autoActive.removeAll { a in
            if a.end <= t { sound.stop(a.pitch); return true }
            return false
        }
    }

    func rewind() { seek(to: time - 5) }

    func togglePlay() {
        if finished { restart() }
        scrollVelocity = 0
        isPlaying.toggle()
        if !isPlaying { stopAuto() }
    }

    // MARK: ciclo per frame

    var isWaiting: Bool {
        isPlaying && stepIndex < steps.count && time >= steps[stepIndex].time - 0.0001
    }

    func tick(now: Date) {
        defer { lastTick = now }
        guard let last = lastTick else { return }
        maxFrameGap = max(maxFrameGap, now.timeIntervalSince(last))
        let dt = min(now.timeIntervalSince(last), 0.1)
        effects.update(dt: dt, glow: glow)
        if abs(scrollVelocity) > 0.05 {                 // inerzia dello scorrimento
            seek(to: min(max(0, time + scrollVelocity * dt), song?.duration ?? 0))
            scrollVelocity *= exp(-1.5 * dt)
            if time <= 0 || time >= (song?.duration ?? 0) { scrollVelocity = 0 }
        } else { scrollVelocity = 0 }
        guard isPlaying, !scrubbing else { return }
        var t = time + dt * speed
        if stepIndex < steps.count {
            t = min(t, steps[stepIndex].time)   // aspetta il giocatore
        } else if let song, t > song.duration + 1 {
            DispatchQueue.main.async { self.isPlaying = false; self.finished = true }
        }
        time = t
        playAuto(upTo: t)
    }

    // MARK: input dalla tastiera

    func noteOn(_ p: UInt8, fromScreen: Bool = false) {
        pressed.insert(p)
        if soundOn || fromScreen { sound.play(p) }
        if !isPlaying && !finished { isPlaying = true }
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
    }

    /// Note attese adesso (per illuminare i tasti da premere).
    var expected: Set<UInt8> {
        guard stepIndex < steps.count else { return [] }
        let s = steps[stepIndex]
        return s.time - time <= earlyTolerance ? s.pitches.subtracting(satisfied) : []
    }
}
