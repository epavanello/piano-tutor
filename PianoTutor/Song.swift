import Foundation
import AudioToolbox

struct Note {
    let pitch: UInt8
    let start: Double   // secondi
    let end: Double
    let isRight: Bool   // mano destra?
    var isMelody = false // nota più acuta della destra in quell'istante (melodia a un dito)
}

struct Song {
    let title: String
    let notes: [Note]   // ordinate per inizio
    let minPitch: UInt8
    let maxPitch: UInt8
    var duration: Double { notes.map(\.end).max() ?? 0 }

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

        var raw: [[(UInt8, Double, Double)]] = []
        var trackCount: UInt32 = 0
        MusicSequenceGetTrackCount(seq, &trackCount)
        for i in 0..<trackCount {
            var track: MusicTrack?
            MusicSequenceGetIndTrack(seq, i, &track)
            var itOpt: MusicEventIterator?
            guard let track, NewMusicEventIterator(track, &itOpt) == noErr, let it = itOpt else { continue }
            defer { DisposeMusicEventIterator(it) }

            var list: [(UInt8, Double, Double)] = []
            var has: DarwinBoolean = false
            MusicEventIteratorHasCurrentEvent(it, &has)
            while has.boolValue {
                var ts: MusicTimeStamp = 0
                var type: MusicEventType = 0
                var data: UnsafeRawPointer?
                var size: UInt32 = 0
                MusicEventIteratorGetEventInfo(it, &ts, &type, &data, &size)
                if type == kMusicEventType_MIDINoteMessage, let data {
                    let msg = data.assumingMemoryBound(to: MIDINoteMessage.self).pointee
                    var s: Float64 = 0, e: Float64 = 0
                    MusicSequenceGetSecondsForBeats(seq, ts, &s)
                    MusicSequenceGetSecondsForBeats(seq, ts + MusicTimeStamp(msg.duration), &e)
                    if msg.velocity > 0 { list.append((msg.note, s, max(e, s + 0.05))) }
                }
                MusicEventIteratorNextEvent(it)
                MusicEventIteratorHasCurrentEvent(it, &has)
            }
            if !list.isEmpty { raw.append(list) }
        }

        // Mano destra = traccia con altezza media più alta.
        // Se c'è una sola traccia, divido al Do centrale.
        var notes: [Note] = []
        if raw.count >= 2 {
            let avgs = raw.map { t in Double(t.map { Int($0.0) }.reduce(0, +)) / Double(t.count) }
            let rightIdx = avgs.indices.max { avgs[$0] < avgs[$1] }!
            for (i, t) in raw.enumerated() {
                notes += t.map { Note(pitch: $0.0, start: $0.1, end: $0.2, isRight: i == rightIdx) }
            }
        } else if let t = raw.first {
            notes = t.map { Note(pitch: $0.0, start: $0.1, end: $0.2, isRight: $0.0 >= 60) }
        }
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

        let pitches = notes.map(\.pitch)
        return Song(title: LibraryItem.parts(url).title,
                    notes: notes,
                    minPitch: pitches.min() ?? 48,
                    maxPitch: pitches.max() ?? 72)
    }
}
