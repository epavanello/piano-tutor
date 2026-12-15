import AVFoundation

/// Pianoforte sul telefono (banco suoni General MIDI incluso nell'app).
final class Sound {
    private let engine = AVAudioEngine()
    private let sampler = AVAudioUnitSampler()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        engine.attach(sampler)
        engine.connect(sampler, to: engine.mainMixerNode, format: nil)
        if let url = Bundle.main.url(forResource: "gs_instruments", withExtension: "dls") {
            try? sampler.loadSoundBankInstrument(at: url, program: 0,   // 0 = Acoustic Grand Piano
                                                 bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                                 bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        }
        try? engine.start()
    }

    func play(_ note: UInt8, velocity: UInt8 = 90) {
        if !engine.isRunning { try? engine.start() }
        sampler.startNote(note, withVelocity: velocity, onChannel: 0)
    }

    func stop(_ note: UInt8) {
        sampler.stopNote(note, onChannel: 0)
    }
}
