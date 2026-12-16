import Foundation
import AudioToolbox

struct Note {
    let pitch: UInt8
    let start: Double   // secondi
    let end: Double
    let isRight: Bool   // mano destra? (nelle lezioni: traccia "Lezione")
    var isMelody = false // nota più acuta della destra in quell'istante (melodia a un dito)
    var isDrum = false   // canale 10: metronomo/percussioni, non si suona e non si disegna
}

/// Uno step di lezione, dal marker MIDI "@modo|etichetta|numero|frase|k=v;k=v".
struct Cue {
    let time: Double
    let mode: String        // exact, pc, seq, chord, word, free, listen
    let label: String
    let num: String
    let say: String
    let opts: [String: String]

    /// Gli step "free" e "listen" non fermano il brano.
    var blocks: Bool { mode != "free" && mode != "listen" }
    var hint: Bool { opts["nohint"] == nil }
    var zone: ClosedRange<Int>? {
        let p = (opts["zone"] ?? "").split(separator: "-").compactMap { Int($0) }
        return p.count == 2 ? p[0]...p[1] : nil
    }

    init?(time: Double, text: String) {
        let f = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count >= 4 else { return nil }
        self.time = time
        mode = f[0]; label = f[1]; num = f[2]; say = f[3]
        var o: [String: String] = [:]
        if f.count > 4 {
            for kv in f[4].split(separator: ";") {
                let p = kv.split(separator: "=", maxSplits: 1).map(String.init)
                o[p[0]] = p.count > 1 ? p[1] : "1"
            }
        }
        opts = o
    }
}

/// Scheda di spiegazione prima della lezione: "@card|titolo|testo|play=55+59+62,67;keys=55+59+62".
struct Card {
    let title: String
    let text: String
    let play: [[UInt8]]     // gruppi suonati uno dopo l'altro (più note = accordo)
    let keys: [UInt8]       // tasti illuminati mentre la scheda è aperta

    init(_ text: String) {
        let f = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        title = f.count > 0 ? f[0] : ""
        self.text = f.count > 1 ? f[1] : ""
        var o: [String: String] = [:]
        for kv in (f.count > 2 ? f[2] : "").split(separator: ";") {
            let p = kv.split(separator: "=", maxSplits: 1).map(String.init)
            if p.count == 2 { o[p[0]] = p[1] }
        }
        let nums = { (s: String) in s.split(separator: "+").compactMap { UInt8($0) } }
        play = (o["play"] ?? "").split(separator: ",").map { nums(String($0)) }.filter { !$0.isEmpty }
        keys = nums(o["keys"] ?? "")
    }
}

struct Song {
    let title: String
    let notes: [Note]   // ordinate per inizio
    let minPitch: UInt8
    let maxPitch: UInt8
    var cues: [Cue] = []                 // vuoto = brano normale
    var info: [String: String] = [:]     // lezione: key, goal, loop
    var cards: [Card] = []               // spiegazioni prima di suonare
    var recap: [String] = []             // "cosa hai imparato" a fine lezione
    var isLesson: Bool { !cues.isEmpty }
    var duration: Double { max(notes.map(\.end).max() ?? 0, (cues.last?.time ?? -2) + 2) }

    /// Note della scala maggiore della tonalità della lezione (classi 0…11).
    var scale: [Int] {
        let names = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        let tonic = names[info["key"] ?? "C"] ?? 0
        return [0, 2, 4, 5, 7, 9, 11].map { (tonic + $0) % 12 }
    }

    /// Legge un file .mid con AudioToolbox (nessuna libreria esterna).
    static func load(url: URL) throws -> Song {
        var seqOpt: MusicSequence?
        NewMusicSequence(&seqOpt)
        guard let seq = seqOpt else { throw NSError(domain: "MIDI", code: 1) }
        defer { DisposeMusicSequence(seq) }

        let status = MusicSequenceFileLoad(seq, url as CFURL, .midiType, [])
        guard status == noErr else {
            throw NSError(domain: "MIDI", code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "File MIDI non leggibile (\(status))"])
        }

        typealias Raw = (pitch: UInt8, start: Double, end: Double, drum: Bool)
        var raw: [[Raw]] = []
        var rawTrack: [Int] = []              // per ogni elemento di raw: indice della traccia
        var cueTracks: [Int] = []             // tracce che contengono marker
        var metas: [(Double, String)] = []

        var tracks: [MusicTrack] = []
        var tempo: MusicTrack?
        MusicSequenceGetTempoTrack(seq, &tempo)
        if let tempo { tracks.append(tempo) }
        var trackCount: UInt32 = 0
        MusicSequenceGetTrackCount(seq, &trackCount)
        for i in 0..<trackCount {
            var track: MusicTrack?
            MusicSequenceGetIndTrack(seq, i, &track)
            if let track { tracks.append(track) }
        }

        for (ti, track) in tracks.enumerated() {
            var itOpt: MusicEventIterator?
            guard NewMusicEventIterator(track, &itOpt) == noErr, let it = itOpt else { continue }
            defer { DisposeMusicEventIterator(it) }

            var list: [Raw] = []
            var hasCues = false
            var has: DarwinBoolean = false
            MusicEventIteratorHasCurrentEvent(it, &has)
            while has.boolValue {
                var ts: MusicTimeStamp = 0
                var type: MusicEventType = 0
                var data: UnsafeRawPointer?
                var size: UInt32 = 0
                MusicEventIteratorGetEventInfo(it, &ts, &type, &data, &size)
                if type == kMusicEventType_MIDINoteMessage, let data, ti > 0 || tempo == nil {
                    let msg = data.assumingMemoryBound(to: MIDINoteMessage.self).pointee
                    var s: Float64 = 0, e: Float64 = 0
                    MusicSequenceGetSecondsForBeats(seq, ts, &s)
                    MusicSequenceGetSecondsForBeats(seq, ts + MusicTimeStamp(msg.duration), &e)
                    if msg.velocity > 0 { list.append((msg.note, s, max(e, s + 0.05), msg.channel == 9)) }
                } else if type == kMusicEventType_Meta, let data {
                    // MIDIMetaEvent: tipo (1 byte), 3 di riempimento, lunghezza (4), poi il testo
                    let kind = data.load(as: UInt8.self)
                    let len = Int(data.load(fromByteOffset: 4, as: UInt32.self))
                    if kind == 0x01 || kind == 0x06, len > 1, Int(size) >= 8 + len {
                        let text = String(decoding: UnsafeRawBufferPointer(start: data + 8, count: len), as: UTF8.self)
                        if text.hasPrefix("@") {
                            var s: Float64 = 0
                            MusicSequenceGetSecondsForBeats(seq, ts, &s)
                            metas.append((s, String(text.dropFirst())))
                            hasCues = true
                        }
                    }
                }
                MusicEventIteratorNextEvent(it)
                MusicEventIteratorHasCurrentEvent(it, &has)
            }
            if hasCues { cueTracks.append(ti) }
            if !list.isEmpty { raw.append(list); rawTrack.append(ti) }
        }

        // Marker di lezione
        var cues: [Cue] = []
        var info: [String: String] = [:]
        var cards: [Card] = []
        var recap: [String] = []
        // ordine stabile: a parità di tempo vale l'ordine nel file
        let ordered = metas.enumerated().sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }.map { $0.element }
        for (t, text) in ordered {
            if text.hasPrefix("lesson|") {
                for kv in text.dropFirst(7).split(separator: "|") {
                    let p = kv.split(separator: "=", maxSplits: 1).map(String.init)
                    if p.count == 2 { info[p[0]] = p[1] }
                }
            } else if text.hasPrefix("card|") {
                cards.append(Card(String(text.dropFirst(5))))
            } else if text.hasPrefix("recap|") {
                recap.append(String(text.dropFirst(6)))
            } else if let c = Cue(time: t, text: text) {
                cues.append(c)
            }
        }

        var notes: [Note] = []
        if !cues.isEmpty {
            // Lezione: si suona la traccia con i marker. Se AudioToolbox li ha spostati
            // nella traccia del tempo, è la prima traccia del file (make_lessons.py la scrive per prima).
            let li = cueTracks.first { $0 > 0 || tempo == nil } ?? (tempo == nil ? 0 : 1)
            for (r, t) in raw.enumerated() {
                let i = rawTrack[r]
                notes += t.map { Note(pitch: $0.pitch, start: $0.start, end: $0.end,
                                      isRight: i == li && !$0.drum, isMelody: i == li && !$0.drum, isDrum: $0.drum) }
            }
            notes.sort { $0.start < $1.start }
        } else {
            // Mano destra = traccia con altezza media più alta.
            // Se c'è una sola traccia, divido al Do centrale.
            let tonal = raw.map { $0.filter { !$0.drum } }.filter { !$0.isEmpty }
            if tonal.count >= 2 {
                let avgs = tonal.map { t in Double(t.map { Int($0.pitch) }.reduce(0, +)) / Double(t.count) }
                let rightIdx = avgs.indices.max { avgs[$0] < avgs[$1] }!
                for (i, t) in tonal.enumerated() {
                    notes += t.map { Note(pitch: $0.pitch, start: $0.start, end: $0.end, isRight: i == rightIdx) }
                }
            } else if let t = tonal.first {
                notes = t.map { Note(pitch: $0.pitch, start: $0.start, end: $0.end, isRight: $0.pitch >= 60) }
            }
            notes += raw.joined().filter { $0.drum }.map { Note(pitch: $0.pitch, start: $0.start, end: $0.end, isRight: false, isDrum: true) }
            notes.sort { $0.start < $1.start }

            // Melodia facile: per ogni attacco della destra, solo la nota più acuta
            var i = 0
            let right = notes.indices.filter { notes[$0].isRight }
            while i < right.count {
                var j = i, best = right[i]
                while j < right.count && notes[right[j]].start - notes[right[i]].start < 0.05 {
                    if notes[right[j]].pitch > notes[best].pitch { best = right[j] }
                    j += 1
                }
                notes[best].isMelody = true
                i = j
            }
        }

        let pitches = notes.filter { !$0.isDrum }.map(\.pitch)
        return Song(title: LibraryItem.parts(url).title,
                    notes: notes,
                    minPitch: pitches.min() ?? 48,
                    maxPitch: pitches.max() ?? 72,
                    cues: cues, info: info, cards: cards, recap: recap)
    }
}
