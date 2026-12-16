import Foundation

/// Thread-safe mailbox between your audio code and one or more scopes.
/// Push from any thread (an audio tap, an analysis queue); scopes read the
/// latest data on their next frame. Pushing never blocks for long: it copies
/// the data under a lock.
///
///     let source = LumenScopeSource()
///     // audio thread
///     source.pushSpectrum(magnitudes, sampleRate: 48_000)
///     source.pushWaveform(samples)
public final class LumenScopeSource: @unchecked Sendable {

    struct Snapshot {
        var spectrum: [Float]
        var sampleRate: Double
        var levels: [Float]?
        var waveform: [Float]
        var version: Int
    }

    private let lock = NSLock()
    private var spectrum: [Float] = []
    private var sampleRate: Double = 48_000
    private var levels: [Float]?
    private var waveform: [Float] = []
    private var version = 0

    public init() {}

    /// Linear FFT magnitudes for bins 0 ..< count, spanning 0 Hz to Nyquist.
    /// Amplitude 1.0 is 0 dBFS. Scopes map them to log-spaced bands.
    public func pushSpectrum(_ magnitudes: UnsafeBufferPointer<Float>, sampleRate: Double) {
        lock.lock()
        spectrum = Array(magnitudes)
        self.sampleRate = sampleRate
        levels = nil
        version &+= 1
        lock.unlock()
    }

    public func pushSpectrum(_ magnitudes: [Float], sampleRate: Double) {
        magnitudes.withUnsafeBufferPointer { pushSpectrum($0, sampleRate: sampleRate) }
    }

    /// Bands you have already computed, 0...1, drawn left to right as given.
    public func pushLevels(_ levels: [Float]) {
        lock.lock()
        self.levels = levels
        version &+= 1
        lock.unlock()
    }

    /// Audio samples, -1...1, for waveform scopes.
    public func pushWaveform(_ samples: UnsafeBufferPointer<Float>) {
        lock.lock()
        waveform = Array(samples)
        version &+= 1
        lock.unlock()
    }

    public func pushWaveform(_ samples: [Float]) {
        samples.withUnsafeBufferPointer { pushWaveform($0) }
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return Snapshot(spectrum: spectrum, sampleRate: sampleRate, levels: levels,
                        waveform: waveform, version: version)
    }
}
