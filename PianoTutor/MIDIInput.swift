import Foundation
import CoreMIDI

/// Ascolta tutte le sorgenti MIDI collegate (tastiera USB / interfaccia USB-MIDI).
final class MIDIInput {
    var onNote: ((UInt8, Bool) -> Void)?          // (nota, premuta?)
    var onDevicesChanged: (([String]) -> Void)?

    private var client = MIDIClientRef()
    private var port = MIDIPortRef()

    init() {
        MIDIClientCreateWithBlock("PianoTutor" as CFString, &client) { [weak self] notif in
            if notif.pointee.messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.connectAll() }
            }
        }
        MIDIInputPortCreateWithProtocol(client, "Input" as CFString, ._1_0, &port) { [weak self] list, _ in
            self?.handle(list)
        }
    }

    func connectAll() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            MIDIPortDisconnectSource(port, src)
            MIDIPortConnectSource(port, src, nil)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &name)
            names.append((name?.takeRetainedValue() as String?) ?? "MIDI")
        }
        onDevicesChanged?(names)
    }

    private func handle(_ list: UnsafePointer<MIDIEventList>) {
        var events: [(UInt8, Bool)] = []
        for packet in list.unsafeSequence() {
            let count = Int(packet.pointee.wordCount)
            var words = packet.pointee.words
            withUnsafeBytes(of: &words) { buf in
                let w = buf.bindMemory(to: UInt32.self)
                var i = 0
                while i < count {
                    let word = w[i]
                    let mt = word >> 28
                    if mt == 2 { // MIDI 1.0 channel voice
                        let status = (word >> 16) & 0xF0
                        let note = UInt8((word >> 8) & 0x7F)
                        let vel = word & 0x7F
                        if status == 0x90 && vel > 0 { events.append((note, true)) }
                        else if status == 0x80 || (status == 0x90 && vel == 0) { events.append((note, false)) }
                    }
                    i += (mt == 3 || mt == 4) ? 2 : (mt == 5 ? 4 : 1)
                }
            }
        }
        guard !events.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            for e in events { self?.onNote?(e.0, e.1) }
        }
    }
}
