import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Multichannel level meter rendered by `lumen_meter_fragment`.
/// Reads a `LumenMeterSource` every frame while `isLive`. Bars rise
/// instantly and fall at `releaseRate` dB/s; peaks hold for `peakHoldTime`
/// then fall. Reaching `clipThreshold` latches the clip light until the
/// meter is tapped / clicked or `resetClips()` is called.
/// Usable directly from UIKit / AppKit, or through `LumenMeter` in SwiftUI.
public final class LumenMeterView: LumenControlView {

    public enum Orientation {
        case vertical
        case horizontal
    }

    public var orientation: Orientation = .vertical {
        didSet { if orientation != oldValue { setNeedsRender() } }
    }

    public var source: LumenMeterSource? {
        didSet {
            lastVersion = -1
            latest = nil
            setNeedsRender()
        }
    }

    public var isLive = true {
        didSet { if isLive { setNeedsRender() } }
    }

    /// Number of segments, or 0 for a smooth bar.
    public var segments = 24 {
        didSet { if segments != oldValue { setNeedsRender() } }
    }

    public var minDecibels: Double = -60 {
        didSet { if minDecibels != oldValue { setNeedsRender() } }
    }
    public var maxDecibels: Double = 0 {
        didSet { if maxDecibels != oldValue { setNeedsRender() } }
    }
    /// Where the warning color starts.
    public var warningDecibels: Double = -12 {
        didSet { if warningDecibels != oldValue { setNeedsRender() } }
    }
    /// Where the clip color starts.
    public var clipZoneDecibels: Double = -3 {
        didSet { if clipZoneDecibels != oldValue { setNeedsRender() } }
    }
    /// Peaks at or above this latch the clip light.
    public var clipThreshold: Double = -0.1

    /// Bar fall speed, dB per second.
    public var releaseRate: Double = 24
    public var peakHoldTime: Double = 1.5
    public var showsClipLight = true {
        didSet { if showsClipLight != oldValue { setNeedsRender() } }
    }

    public var label: String = "Level" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onClipChange: ((Bool) -> Void)?

    public private(set) var isClipping = false

    private static let maxChannels = 8
    private var display: [Double] = []      // dB
    private var holds: [Double] = []        // dB
    private var holdAges: [Double] = []
    private var clipLatched: [Bool] = []
    private var clipLights: [Float] = []
    private var lastTime: CFTimeInterval = 0
    private var lastVersion = -1
    private var latest: LumenMeterSource.Snapshot?

    public override var fragmentFunctionName: String { style.meterFragment }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Behavior

    public func resetClips() {
        for index in clipLatched.indices { clipLatched[index] = false }
        updateClipping()
        setNeedsRender()
    }

    private func updateClipping() {
        let clipping = clipLatched.contains(true)
        if clipping != isClipping {
            isClipping = clipping
            onClipChange?(clipping)
        }
    }

    private func decibels(_ amplitude: Float) -> Double {
        20 * log10(max(Double(amplitude), 1e-9))
    }

    private func normalized(_ db: Double) -> Float {
        Float(min(max((db - minDecibels) / max(maxDecibels - minDecibels, 1), 0), 1))
    }

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        var fresh = false
        if let source, let newSnapshot = source.snapshot(ifNewerThan: lastVersion) {
            lastVersion = newSnapshot.version
            latest = newSnapshot
            fresh = true
        }
        let peaks = Array((latest?.peaks ?? []).prefix(Self.maxChannels))
        let bars = Array((latest?.rms ?? latest?.peaks ?? []).prefix(Self.maxChannels))
        let count = max(peaks.count, bars.count)

        if display.count != count {
            display = [Double](repeating: minDecibels, count: count)
            holds = display
            holdAges = [Double](repeating: 0, count: count)
            clipLatched = [Bool](repeating: false, count: count)
            clipLights = [Float](repeating: 0, count: count)
        }

        var moving = false
        for index in 0..<count {
            let barDB = decibels(index < bars.count ? bars[index] : 0)
            let peakDB = decibels(index < peaks.count ? peaks[index] : 0)

            if barDB >= display[index] {
                display[index] = barDB
            } else {
                display[index] = max(barDB, display[index] - releaseRate * dt)
                moving = moving || display[index] > minDecibels
            }

            if peakDB >= holds[index] {
                holds[index] = peakDB
                holdAges[index] = 0
            } else {
                holdAges[index] += dt
                if holdAges[index] > peakHoldTime {
                    holds[index] = max(peakDB, holds[index] - releaseRate * 1.5 * dt)
                }
                moving = moving || holds[index] > minDecibels
            }
            holds[index] = max(holds[index], display[index])

            if peakDB >= clipThreshold { clipLatched[index] = true }
            let target: Float = clipLatched[index] ? 1 : 0
            clipLights[index] += (target - clipLights[index]) * Float(reduceMotion ? 1 : 1 - exp(-dt * 20))
            if abs(target - clipLights[index]) > 0.002 { moving = true }
        }
        updateClipping()

        if !isLive && !moving { lastTime = 0 }
        contentUnchanged = !base && !moving && !fresh
        return base || isLive || moving
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let pad: CGFloat = 3
        let left = Float(-bounds.width * 0.5 + pad)
        let right = Float(bounds.width * 0.5 - pad)
        let bottom = Float(-bounds.height * 0.5 + pad)
        let top = Float(bounds.height * 0.5 - pad)

        func eight(_ values: [Float]) -> (Float, Float, Float, Float, Float, Float, Float, Float) {
            var v = Array(values.prefix(8))
            while v.count < 8 { v.append(0) }
            return (v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7])
        }

        let across = orientation == .vertical ? bounds.width : bounds.height
        let along = orientation == .vertical ? bounds.height : bounds.width
        let clipLength = showsClipLight ? Float(min(max(across * 0.25, 4), along * 0.08)) : 0
        let range = max(maxDecibels - minDecibels, 1)

        var info = LUMeterInfo(
            area: SIMD4<Float>(left, bottom, right, top),
            warnColor: style.warningColor,
            clipColor: style.clipColor,
            levels: eight(display.map(normalized)),
            peaks: eight(holds.map(normalized)),
            clips: eight(clipLights),
            channels: Int32(max(display.count, 1)),
            segments: Int32(max(segments, 0)),
            vertical: orientation == .vertical ? 1 : 0,
            warnStart: Float((warningDecibels - minDecibels) / range),
            clipStart: Float((clipZoneDecibels - minDecibels) / range),
            clipLight: clipLength,
            padding: (0, 0)
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUMeterInfo>.stride, index: 1)
    }

    private var accessibilityDescription: String {
        guard !display.isEmpty else { return "No signal" }
        let levels = display.map { "\(Int(max($0, minDecibels).rounded())) dB" }.joined(separator: ", ")
        return isClipping ? "\(levels), clipping" : levels
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        isAccessibilityElement = true
        accessibilityTraits = [.updatesFrequently]
        accessibilityLabel = label
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        resetClips()
    }

    public override var accessibilityValue: String? {
        get { accessibilityDescription }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityActivate() -> Bool {
        resetClips()
        return true
    }

    // MARK: - AppKit

    #else
    private func setupInteraction() {}

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseUp(with event: NSEvent) {
        resetClips()
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .levelIndicator }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValueDescription() -> String? { accessibilityDescription }

    public override func accessibilityPerformPress() -> Bool {
        resetClips()
        return true
    }
    #endif
}
