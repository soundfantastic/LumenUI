import Foundation
import Accelerate

/// Thread-safe mailbox between your audio code and level meters.
/// Push from any thread; meters read the latest values on their next frame,
/// showing the highest peak since that frame.
///
///     let meters = LumenMeterSource()
///     // audio thread, per buffer:
///     engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
///         guard let channels = buffer.floatChannelData else { return }
///         meters.push(channelData: channels,
///                     channelCount: Int(buffer.format.channelCount),
///                     frameCount: Int(buffer.frameLength))
///     }
///     // or, if you measure yourself (linear amplitude, 1.0 = 0 dBFS):
///     meters.push(peaks: [0.8, 0.7], rms: [0.3, 0.25])
public final class LumenMeterSource: @unchecked Sendable {

    struct Snapshot {
        var peaks: [Float]
        var rms: [Float]?
        var version: Int
    }

    static let maxChannels = 8
    static let historyLength = 256
    private var history = [SIMD8<Float>](repeating: SIMD8<Float>(), count: historyLength)
    let lock = NSLock()
    private var peaks = SIMD8<Float>()
    private var peakCount = 0
    private var rms = SIMD8<Float>()
    private var rmsCount = 0
    private var hasRMS = false
    private var version = 0

    public init() {}

    /// Linear amplitudes per channel (up to 8). With `rms`, meters show RMS
    /// as the bar and the peaks as the hold marker; without, peaks for both.
    /// It waits for the lock, so a single push is never lost; for analysis
    /// queues and the main thread.
    public func push(peaks: [Float], rms: [Float]? = nil) {
        var peakValues = SIMD8<Float>()
        var rmsValues = SIMD8<Float>()
        for (index, value) in peaks.prefix(Self.maxChannels).enumerated() {
            peakValues[index] = value
        }
        if let rms {
            for (index, value) in rms.prefix(Self.maxChannels).enumerated() {
                rmsValues[index] = value
            }
        }
        lock.lock()
        defer { lock.unlock() }
        store(peaks: peakValues, rms: rmsValues,
              peakCount: min(peaks.count, Self.maxChannels),
              rmsCount: min(rms?.count ?? 0, Self.maxChannels),
              hasRMS: rms != nil)
    }

    /// One buffer of samples per channel (non-interleaved, like
    /// `AVAudioPCMBuffer.floatChannelData`). Computes peak and RMS. For the
    /// audio thread: it never waits or allocates, and returns false when a
    /// block was skipped because the lock was held.
    @discardableResult
    public func push(channels: [UnsafeBufferPointer<Float>]) -> Bool {
        let count = min(channels.count, Self.maxChannels)
        var peakValues = SIMD8<Float>()
        var rmsValues = SIMD8<Float>()
        for index in 0..<count {
            let channel = channels[index]
            var peak: Float = 0
            var rmsValue: Float = 0
            measure(channel.baseAddress, count: channel.count, peak: &peak, rms: &rmsValue)
            peakValues[index] = peak
            rmsValues[index] = rmsValue
        }
        guard lock.try() else { return false }
        defer { lock.unlock() }
        store(peaks: peakValues, rms: rmsValues, peakCount: count, rmsCount: count, hasRMS: true)
        return true
    }

    /// The channels of an `AVAudioPCMBuffer`: `floatChannelData`, channel
    /// count and frame length. Computes peak and RMS. For the audio thread.
    @discardableResult
    public func push(channelData: UnsafePointer<UnsafeMutablePointer<Float>>, channelCount: Int, frameCount: Int) -> Bool {
        let count = min(max(channelCount, 0), Self.maxChannels)
        var peakValues = SIMD8<Float>()
        var rmsValues = SIMD8<Float>()
        if frameCount > 0 {
            for index in 0..<count {
                var peak: Float = 0
                var rmsValue: Float = 0
                measure(channelData[index], count: frameCount, peak: &peak, rms: &rmsValue)
                peakValues[index] = peak
                rmsValues[index] = rmsValue
            }
        }
        guard lock.try() else { return false }
        defer { lock.unlock() }
        store(peaks: peakValues, rms: rmsValues, peakCount: count, rmsCount: count, hasRMS: true)
        return true
    }

    /// Peak and RMS of one channel. An empty channel or a missing base
    /// address gives 0 and 0. No allocation; call without the lock.
    private func measure(_ base: UnsafePointer<Float>?, count: Int, peak: inout Float, rms: inout Float) {
        guard let base, count > 0 else {
            peak = 0
            rms = 0
            return
        }
        vDSP_maxmgv(base, 1, &peak, vDSP_Length(count))
        vDSP_rmsqv(base, 1, &rms, vDSP_Length(count))
    }

    /// Call with the lock held.
    private func store(peaks: SIMD8<Float>, rms: SIMD8<Float>, peakCount: Int, rmsCount: Int, hasRMS: Bool) {
        self.peaks = peaks
        self.rms = rms
        self.peakCount = peakCount
        self.rmsCount = rmsCount
        self.hasRMS = hasRMS
        version &+= 1
        history[version % Self.historyLength] = peaks
    }

    /// Call with the lock held.
    private func makeSnapshot() -> Snapshot {
        Snapshot(peaks: (0..<peakCount).map { peaks[$0] },
                 rms: hasRMS ? (0..<rmsCount).map { rms[$0] } : nil,
                 version: version)
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return makeSnapshot()
    }

    /// The data as it is now, or nil when nothing arrived since `version`.
    /// Peaks are the highest of every block since then; RMS is that of the
    /// latest block. A new reader (`version < 0`) gets the latest block only.
    func snapshot(ifNewerThan version: Int) -> Snapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard version >= 0 else { return makeSnapshot() }
        guard version < self.version else { return nil }
        let first = max(version + 1, self.version - Self.historyLength + 1)
        let aggregatedPeaks = (0..<peakCount).map { channel in
            var highest: Float = 0
            for blockVersion in first...self.version {
                highest = max(highest, history[blockVersion % Self.historyLength][channel])
            }
            return highest
        }
        return Snapshot(peaks: aggregatedPeaks,
                        rms: hasRMS ? (0..<rmsCount).map { rms[$0] } : nil,
                        version: self.version)
    }
}