import AVFoundation

/// Pianoforte sul telefono (banco suoni General MIDI incluso nell'app) + percussioni per il metronomo.
final class Sound {
    private let engine = AVAudioEngine()
    private let sampler = AVAudioUnitSampler()
    private let drums = AVAudioUnitSampler()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        for s in [sampler, drums] {
            engine.attach(s)
            engine.connect(s, to: engine.mainMixerNode, format: nil)
        }
        if let url = Bundle.main.url(forResource: "gs_instruments", withExtension: "dls") {
            try? sampler.loadSoundBankInstrument(at: url, program: 0,   // 0 = Acoustic Grand Piano
                                                 bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                                 bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            try? drums.loadSoundBankInstrument(at: url, program: 0,
                                               bankMSB: UInt8(kAUSampler_DefaultPercussionBankMSB),
                                               bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        }
        try? engine.start()
    }

    func play(_ note: UInt8, velocity: UInt8 = 90, drum: Bool = false) {
        if !engine.isRunning { try? engine.start() }
        (drum ? drums : sampler).startNote(note, withVelocity: velocity, onChannel: drum ? 9 : 0)
    }

    func stop(_ note: UInt8, drum: Bool = false) {
        (drum ? drums : sampler).stopNote(note, onChannel: drum ? 9 : 0)
    }
}
