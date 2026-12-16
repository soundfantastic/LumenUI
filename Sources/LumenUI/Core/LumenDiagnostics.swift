import Foundation
import QuartzCore

/// Render timing for all Lumen views, averaged over one report interval.
public struct LumenRenderStatistics: Equatable, Sendable {
    /// Frames committed per second. Only frames with at least one view to draw
    /// count, so this drops to 0 when nothing changes.
    public var framesPerSecond: Double
    /// Average number of views encoded per frame.
    public var viewsPerFrame: Double
    /// Average main-thread time to encode a frame, in milliseconds. Includes
    /// animation updates and any wait for a drawable.
    public var cpuMilliseconds: Double
    /// Average GPU time per frame, in milliseconds.
    public var gpuMilliseconds: Double
    /// Slowest GPU frame in the interval, in milliseconds.
    public var maxGPUMilliseconds: Double
    /// Times a view skipped a frame because no drawable was free.
    public var missedDrawables: Int
    /// Length of the interval these numbers cover, in seconds.
    public var interval: Double
}

/// Opt-in render statistics.
///
/// Lumen also emits "Frame" and "View" signpost intervals (subsystem
/// "LumenUI", category "Rendering") that show up in Instruments with the
/// os_signpost or Metal System Trace templates, whether or not this is enabled.
@MainActor
public enum LumenDiagnostics {

    /// Collects timing for every frame. Adds a completion handler to each
    /// command buffer, so keep it off unless you are measuring.
    public static var isEnabled = false {
        didSet {
            if isEnabled != oldValue { accumulator = Accumulator() }
        }
    }

    /// Seconds between reports.
    public static var reportInterval: Double = 1

    /// Called on the main thread about once per `reportInterval` while frames
    /// are being drawn.
    public static var onStatistics: ((LumenRenderStatistics) -> Void)?

    /// The most recent report.
    public private(set) static var latest: LumenRenderStatistics?

    // MARK: Collection

    private struct Accumulator {
        var start: CFTimeInterval = 0
        var frames = 0
        var views = 0
        var cpu: Double = 0
        var gpuFrames = 0
        var gpu: Double = 0
        var gpuMax: Double = 0
        var missed = 0
    }

    private static var accumulator = Accumulator()

    static func recordFrame(views: Int, cpuSeconds: Double, now: CFTimeInterval) {
        guard isEnabled else { return }
        if accumulator.start == 0 { accumulator.start = now }
        accumulator.frames += 1
        accumulator.views += views
        accumulator.cpu += cpuSeconds

        let elapsed = now - accumulator.start
        if elapsed >= reportInterval {
            report(elapsed: elapsed)
            accumulator = Accumulator()
            accumulator.start = now
        }
    }

    static func recordGPU(seconds: Double) {
        guard isEnabled, seconds > 0 else { return }
        accumulator.gpuFrames += 1
        accumulator.gpu += seconds
        accumulator.gpuMax = max(accumulator.gpuMax, seconds)
    }

    static func noteMissedDrawable() {
        guard isEnabled else { return }
        accumulator.missed += 1
    }

    private static func report(elapsed: Double) {
        let a = accumulator
        let frames = Double(max(a.frames, 1))
        let gpuFrames = Double(max(a.gpuFrames, 1))
        let statistics = LumenRenderStatistics(
            framesPerSecond: Double(a.frames) / elapsed,
            viewsPerFrame: Double(a.views) / frames,
            cpuMilliseconds: a.cpu / frames * 1000,
            gpuMilliseconds: a.gpu / gpuFrames * 1000,
            maxGPUMilliseconds: a.gpuMax * 1000,
            missedDrawables: a.missed,
            interval: elapsed
        )
        latest = statistics
        onStatistics?(statistics)
    }
}
