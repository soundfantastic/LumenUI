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

    let lock = NSLock()
    private var spectrum: UnsafeMutableBufferPointer<Float>
    private var spectrumCount = 0
    private var waveform: UnsafeMutableBufferPointer<Float>
    private var waveformCount = 0
    private var sampleRate: Double = 48_000
    private var levels: [Float] = []
    private var usesLevels = false
    private var version = 0

    /// `capacity`: the largest block you will push, in samples or bins.
    /// A larger block still works, but makes the source allocate once.
    public init(capacity: Int = 8192) {
        spectrum = Self.makeStorage(capacity)
        waveform = Self.makeStorage(capacity)
    }

    deinit {
        spectrum.deallocate()
        waveform.deallocate()
    }

    private static func makeStorage(_ count: Int) -> UnsafeMutableBufferPointer<Float> {
        let storage = UnsafeMutableBufferPointer<Float>.allocate(capacity: max(count, 1))
        storage.initialize(repeating: 0)
        return storage
    }

    private static func copy(_ source: UnsafeBufferPointer<Float>,
                             to storage: inout UnsafeMutableBufferPointer<Float>, count: inout Int) {
        if source.count > storage.count {
            storage.deallocate()
            storage = makeStorage(source.count)
        }
        if let from = source.baseAddress, let to = storage.baseAddress {
            to.update(from: from, count: source.count)
        }
        count = source.count
    }

    /// Call with the lock held.
    private func storeSpectrum(_ magnitudes: UnsafeBufferPointer<Float>, sampleRate: Double) {
        Self.copy(magnitudes, to: &spectrum, count: &spectrumCount)
        self.sampleRate = sampleRate
        usesLevels = false
        version &+= 1
    }

    /// Call with the lock held.
    private func storeWaveform(_ samples: UnsafeBufferPointer<Float>) {
        Self.copy(samples, to: &waveform, count: &waveformCount)
        version &+= 1
    }

    /// Linear FFT magnitudes for bins 0 ..< count, spanning 0 Hz to Nyquist.
    /// Amplitude 1.0 is 0 dBFS. Scopes map them to log-spaced bands.
    /// For the audio thread: it never waits, and returns false when a block
    /// was skipped because the lock was held.
    @discardableResult
    public func pushSpectrum(_ magnitudes: UnsafeBufferPointer<Float>, sampleRate: Double) -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        storeSpectrum(magnitudes, sampleRate: sampleRate)
        return true
    }

    /// Linear FFT magnitudes for bins 0 ..< count, spanning 0 Hz to Nyquist.
    /// Amplitude 1.0 is 0 dBFS. Scopes map them to log-spaced bands. It waits
    /// for the lock, so a single push is never lost; for analysis queues and
    /// the main thread.
    @discardableResult
    public func pushSpectrum(_ magnitudes: [Float], sampleRate: Double) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        magnitudes.withUnsafeBufferPointer { storeSpectrum($0, sampleRate: sampleRate) }
        return true
    }

    /// Bands you have already computed, 0...1, drawn left to right as given.
    /// It waits for the lock, so a single push is never lost; for analysis
    /// queues and the main thread.
    public func pushLevels(_ levels: [Float]) {
        lock.lock()
        defer { lock.unlock() }
        self.levels = levels
        usesLevels = true
        version &+= 1
    }

    /// Audio samples, -1...1, for waveform scopes. For the audio thread: it
    /// never waits, and returns false when a block was skipped because the
    /// lock was held.
    @discardableResult
    public func pushWaveform(_ samples: UnsafeBufferPointer<Float>) -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        storeWaveform(samples)
        return true
    }

    /// Audio samples, -1...1, for waveform scopes. It waits for the lock, so
    /// a single push is never lost; for analysis queues and the main thread.
    @discardableResult
    public func pushWaveform(_ samples: [Float]) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        samples.withUnsafeBufferPointer { storeWaveform($0) }
        return true
    }

    /// Call with the lock held.
    private func makeSnapshot() -> Snapshot {
        Snapshot(spectrum: Array(spectrum[0..<spectrumCount]), sampleRate: sampleRate,
                 levels: usesLevels ? levels : nil,
                 waveform: Array(waveform[0..<waveformCount]), version: version)
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return makeSnapshot()
    }

    /// The data as it is now, or nil when nothing arrived since `version`.
    func snapshot(ifNewerThan version: Int) -> Snapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard self.version != version else { return nil }
        return makeSnapshot()
    }
}