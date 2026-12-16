import Foundation
import Accelerate
import LumenUI

/// Synthetic audio for the scope demo: a sawtooth-ish chord whose root sweeps
/// an octave, plus a little noise. Each frame it renders one FFT window,
/// runs a real vDSP FFT and pushes the result into the scope sources,
/// exactly like an audio tap would.
final class DemoSignal {
    let spectrum = LumenScopeSource()
    let waveform = LumenScopeSource()
    let stereoMeters = LumenMeterSource()
    let busMeters = LumenMeterSource()

    private let sampleRate = 48_000.0
    private let log2n: vDSP_Length = 11
    private let fftSize = 2048
    private let setup: FFTSetup
    private var window: [Float]
    private var startTime: Double?

    init() {
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    /// Renders the signal at `time` (seconds) and pushes spectrum + waveform.
    func update(time: Double) {
        // Work relative to the first update: absolute dates are too large for
        // precise sine phases.
        let start = startTime ?? time
        startTime = start
        let relative = time - start
        let samples = render(at: relative)
        spectrum.pushSpectrum(fft(samples), sampleRate: sampleRate)
        waveform.pushWaveform(triggered(samples, length: 1024))
        pushMeters(samples, time: relative)
    }

    /// Stereo meters pump with a slow LFO, and the left channel overshoots
    /// for a moment every 7 s to light the clip indicator.
    /// The 8-channel bus gives each channel its own movement.
    private func pushMeters(_ samples: [Float], time: Double) {
        var peak: Float = 0
        var rms: Float = 0
        vDSP_maxmgv(samples, 1, &peak, vDSP_Length(samples.count))
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))

        func pump(_ phase: Double) -> Float {
            Float(0.35 + 0.65 * pow(max(0, sin(time * 2.3 + phase)), 2))
        }
        let spike: Float = time.truncatingRemainder(dividingBy: 7) < 0.12 ? 2.6 : 1
        let left = pump(0) * spike
        let right = pump(0.6)
        stereoMeters.push(peaks: [peak * left, peak * right], rms: [rms * left, rms * right])

        let bus = (0..<8).map { channel -> Float in
            let wave = 0.5 + 0.5 * sin(time * (0.7 + 0.23 * Double(channel)) + Double(channel))
            return Float(0.15 + 0.85 * wave * wave)
        }
        busMeters.push(peaks: bus.map { $0 * peak }, rms: bus.map { $0 * rms })
    }

    private func render(at time: Double) -> [Float] {
        let root = 110 * pow(2, (sin(time * 0.35) + 1) * 0.5)
        let brightness = 0.5 + 0.5 * sin(time * 0.9)
        let voices: [(ratio: Double, gain: Double)] = [(1, 1), (1.5, 0.55), (2, 0.4)]

        var partials: [(omega: Double, gain: Double)] = []
        for voice in voices {
            for harmonic in 1...10 {
                let rolloff = pow(Double(harmonic), -(1.6 - brightness))
                partials.append((2 * .pi * root * voice.ratio * Double(harmonic), voice.gain * rolloff))
            }
        }

        var samples = [Float](repeating: 0, count: fftSize)
        for n in 0..<fftSize {
            let t = time + Double(n) / sampleRate
            var s = 0.0
            for partial in partials {
                s += partial.gain * sin(partial.omega * t)
            }
            s += Double.random(in: -1...1) * 0.015
            samples[n] = Float(s * 0.18)
        }
        return samples
    }

    private func fft(_ samples: [Float]) -> [Float] {
        let half = fftSize / 2
        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)

        real.withUnsafeMutableBufferPointer { realPointer in
            imag.withUnsafeMutableBufferPointer { imagPointer in
                var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imagPointer.baseAddress!)
                windowed.withUnsafeBufferPointer { windowedPointer in
                    windowedPointer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }

        magnitudes[0] = 0
        var scale = 1 / Float(fftSize)
        vDSP_vsmul(magnitudes, 1, &scale, &magnitudes, 1, vDSP_Length(half))
        return magnitudes
    }

    /// Starts at the first rising zero crossing so the waveform stands still.
    private func triggered(_ samples: [Float], length: Int) -> [Float] {
        let searchEnd = max(samples.count - length - 1, 1)
        var start = 0
        for index in 1..<searchEnd where samples[index - 1] < 0 && samples[index] >= 0 {
            start = index
            break
        }
        return Array(samples[start..<min(start + length, samples.count)])
    }
}

/// Synthetic stereo for the vectorscope demo: a wide pad of detuned voices
/// whose stereo width breathes, folding to mono and, every 12 s, briefly
/// out of phase so the correlation meter swings negative.
final class DemoStereo {
    let source = LumenStereoSource()

    private let sampleRate = 48_000.0
    private var startTime: Double?
    private var rendered = 0

    func update(time: Double) {
        let start = startTime ?? time
        startTime = start
        let target = Int((time - start) * sampleRate)
        // Catch up at most 100 ms (after a pause), as an audio tap would.
        let count = min(max(target - rendered, 0), 4800)
        rendered = target
        guard count > 0 else { return }

        var left = [Float](repeating: 0, count: count)
        var right = [Float](repeating: 0, count: count)
        let voices: [(freq: Double, pan: Double)] = [(220, -0.8), (277.2, 0.7), (329.6, -0.3), (440.5, 0.4), (110, 0)]
        for n in 0..<count {
            let t = Double(target - count + n) / sampleRate
            let width = 0.5 + 0.5 * sin(t * 0.6)
            let flip = t.truncatingRemainder(dividingBy: 12) > 10.5 ? -1.0 : 1.0
            var l = 0.0, r = 0.0
            for voice in voices {
                let s = sin(2 * .pi * voice.freq * t + voice.pan * 2) * 0.16
                let pan = voice.pan * width
                l += s * (1 - pan) * 0.7
                r += s * (1 + pan) * 0.7
            }
            left[n] = Float(l)
            right[n] = Float(r * flip)
        }
        source.push(left: left, right: right)
    }
}
