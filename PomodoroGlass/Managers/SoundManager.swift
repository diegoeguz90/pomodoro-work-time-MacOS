import AVFoundation
import Foundation

@MainActor
final class SoundManager {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var isEngineConfigured = false

    var volume: Float = 0.7 {
        didSet {
            player.volume = isMuted ? 0.0 : max(0.0, min(1.0, volume))
        }
    }

    var isMuted: Bool = false {
        didSet {
            player.volume = isMuted ? 0.0 : max(0.0, min(1.0, volume))
        }
    }

    private lazy var focusStartBuffer: AVAudioPCMBuffer? = synthesizeChord(
        frequencies: [523.25, 659.25, 783.99, 1046.50], // C5, E5, G5, C6
        duration: 1.25,
        stagger: 0.09,
        amplitude: 0.36
    )

    private lazy var breakChimeBuffer: AVAudioPCMBuffer? = synthesizeFocusEndAlarm()

    private lazy var transitionBuffer: AVAudioPCMBuffer? = synthesizeChord(
        frequencies: [783.99, 1046.50, 1318.51], // G5, C6, E6
        duration: 1.0,
        stagger: 0.11,
        amplitude: 0.36
    )

    private lazy var tickBuffer: AVAudioPCMBuffer? = synthesizeTick(
        frequency: 1100.0,
        duration: 0.025,
        amplitude: 0.06
    )

    init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    }

    func playFocusStart() {
        play(buffer: focusStartBuffer)
    }

    func playBreakChime() {
        play(buffer: breakChimeBuffer)
    }

    func playTransition() {
        play(buffer: transitionBuffer)
    }

    func playTick() {
        play(buffer: tickBuffer)
    }

    private func ensureEngineRunning() -> Bool {
        if !isEngineConfigured {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            player.volume = isMuted ? 0.0 : max(0.0, min(1.0, volume))
            isEngineConfigured = true
        }

        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                return false
            }
        }
        return true
    }

    private func play(buffer: AVAudioPCMBuffer?) {
        guard !isMuted, volume > 0.001, let buffer else { return }
        guard ensureEngineRunning() else { return }

        player.volume = max(0.0, min(1.0, volume))
        player.scheduleBuffer(buffer, at: nil, options: [.interrupts], completionHandler: nil)
        if !player.isPlaying {
            player.play()
        }
    }

    // MARK: - Procedural Harmonic Synthesis

    /// Three-strike resonant alarm sequence designed to cleanly break deep focus
    /// without harshness, using bright bell harmonics and ascending intervals.
    private func synthesizeFocusEndAlarm() -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let duration = 3.2
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }
        buffer.frameLength = frameCount
        guard let channelData = buffer.floatChannelData?[0] else { return nil }

        let strikes: [(time: Double, freqs: [Double], decay: Double)] = [
            (0.00, [587.33, 880.00], 3.2),          // D5 + A5
            (0.62, [739.99, 1108.73], 3.0),         // F#5 + C#6
            (1.24, [880.00, 1174.66, 1760.00], 1.7) // A5 + D6 + A6 (long finish)
        ]

        let partials: [(ratio: Double, weight: Double, decayMul: Double)] = [
            (1.0, 1.00, 1.0),
            (2.0, 0.55, 1.4),
            (3.0, 0.30, 2.0),
            (4.2, 0.14, 2.8)
        ]

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            var sample: Double = 0.0

            for strike in strikes where t >= strike.time {
                let localT = t - strike.time
                let attack = min(1.0, localT / 0.006)
                var strikeSum: Double = 0.0

                for freq in strike.freqs {
                    for partial in partials {
                        let env = exp(-localT * strike.decay * partial.decayMul)
                        strikeSum += partial.weight * sin(2.0 * .pi * (freq * partial.ratio) * localT) * env
                    }
                }
                sample += (strikeSum / Double(strike.freqs.count)) * attack
            }

            // Soft limiter / warm saturation for clear presence without clipping
            let scaled = Float(sample * 0.42)
            channelData[i] = tanh(scaled) * 0.92
        }

        return buffer
    }

    private func synthesizeChord(
        frequencies: [Double],
        duration: Double,
        stagger: Double,
        amplitude: Float
    ) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }
        buffer.frameLength = frameCount
        guard let channelData = buffer.floatChannelData?[0] else { return nil }

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            var sample: Double = 0.0

            for (index, freq) in frequencies.enumerated() {
                let noteStart = Double(index) * stagger
                if t >= noteStart {
                    let localT = t - noteStart
                    let attack = min(1.0, localT / 0.012)
                    let decay = exp(-localT * 3.4)
                    let fundamental = sin(2.0 * .pi * freq * localT)
                    let overtone = 0.35 * sin(2.0 * .pi * (freq * 2.0) * localT) * exp(-localT * 5.0)
                    sample += (fundamental + overtone) * attack * decay
                }
            }

            let normalized = Float(sample / Double(max(1, frequencies.count))) * amplitude
            channelData[i] = max(-0.95, min(0.95, normalized))
        }

        return buffer
    }

    private func synthesizeTick(
        frequency: Double,
        duration: Double,
        amplitude: Float
    ) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }
        buffer.frameLength = frameCount
        guard let channelData = buffer.floatChannelData?[0] else { return nil }

        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let attack = min(1.0, t / 0.0015)
            let decay = exp(-t * 140.0)
            let wave = sin(2.0 * .pi * frequency * t)
            channelData[i] = Float(wave * attack * decay) * amplitude
        }

        return buffer
    }
}
