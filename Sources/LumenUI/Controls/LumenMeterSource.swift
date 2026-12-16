import Foundation
import Accelerate

/// Thread-safe mailbox between your audio code and level meters.
/// Push from any thread; meters read the latest values on their next frame.
///
///     let meters = LumenMeterSource()
///     // audio thread, per buffer:
///     meters.push(channels: [leftSamples, rightSamples])   // computes peak + RMS
///     // or, if you measure yourself (linear amplitude, 1.0 = 0 dBFS):
///     meters.push(peaks: [0.8, 0.7], rms: [0.3, 0.25])
public final class LumenMeterSource: @unchecked Sendable {

    struct Snapshot {
        var peaks: [Float]
        var rms: [Float]?
        var version: Int
    }

    private let lock = NSLock()
    private var peaks: [Float] = []
    private var rms: [Float]?
    private var version = 0

    public init() {}

    /// Linear amplitudes per channel (up to 8). With `rms`, meters show RMS
    /// as the bar and the peaks as the hold marker; without, peaks for both.
    public func push(peaks: [Float], rms: [Float]? = nil) {
        lock.lock()
        self.peaks = peaks
        self.rms = rms
        version &+= 1
        lock.unlock()
    }

    /// One buffer of samples per channel (non-interleaved, like
    /// `AVAudioPCMBuffer.floatChannelData`). Computes peak and RMS.
    public func push(channels: [UnsafeBufferPointer<Float>]) {
        var peakValues: [Float] = []
        var rmsValues: [Float] = []
        for channel in channels.prefix(8) {
            guard let base = channel.baseAddress, channel.count > 0 else {
                peakValues.append(0)
                rmsValues.append(0)
                continue
            }
            var peak: Float = 0
            var rmsValue: Float = 0
            vDSP_maxmgv(base, 1, &peak, vDSP_Length(channel.count))
            vDSP_rmsqv(base, 1, &rmsValue, vDSP_Length(channel.count))
            peakValues.append(peak)
            rmsValues.append(rmsValue)
        }
        push(peaks: peakValues, rms: rmsValues)
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return Snapshot(peaks: peaks, rms: rms, version: version)
    }
}
