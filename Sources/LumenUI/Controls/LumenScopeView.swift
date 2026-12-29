import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Spectrum analyzer / oscilloscope rendered by `lumen_scope_fragment`.
/// Reads its data from a `LumenScopeSource` every frame while `isLive`.
///
/// - `.bars` and `.line` map FFT magnitudes to log-spaced bands between
///   `minFrequency` and Nyquist, in decibels between `minDecibels` and
///   `maxDecibels`, with fast attack, slow release and peak hold.
/// - `.waveform` draws the latest samples as a glowing line.
///
/// Usable directly from UIKit / AppKit, or through `LumenScope` in SwiftUI.
public final class LumenScopeView: LumenControlView {

    public enum Mode {
        case bars
        case line
        case waveform
    }

    public var mode: Mode = .bars {
        didSet {
            guard mode != oldValue else { return }
            display = []
            settingsChanged = true
            setNeedsRender()
        }
    }

    public var source: LumenScopeSource? {
        didSet {
            lastVersion = -1
            latest = nil
            settingsChanged = true
            setNeedsRender()
        }
    }

    /// Redraw every frame. Turn off to freeze the display.
    public var isLive = true {
        didSet { if isLive { setNeedsRender() } }
    }

    /// Bands for `.bars` and `.line` (1...256).
    public var bandCount = 48 {
        didSet { if bandCount != oldValue { settingsChanged = true; setNeedsRender() } }
    }

    public var minFrequency: Double = 20 {
        didSet { if minFrequency != oldValue { settingsChanged = true; setNeedsRender() } }
    }
    /// nil = Nyquist.
    public var maxFrequency: Double? {
        didSet { if maxFrequency != oldValue { settingsChanged = true; setNeedsRender() } }
    }
    public var minDecibels: Double = -80 {
        didSet { if minDecibels != oldValue { settingsChanged = true; setNeedsRender() } }
    }
    public var maxDecibels: Double = 0 {
        didSet { if maxDecibels != oldValue { settingsChanged = true; setNeedsRender() } }
    }

    public var showsPeaks = true {
        didSet { if showsPeaks != oldValue { setNeedsRender() } }
    }

    /// Rise and fall rates, per second.
    public var attackSpeed: Double = 30
    public var releaseSpeed: Double = 5

    public var label: String = "Spectrum" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    private var display: [Float] = []
    private var peakValues: [Float] = []
    private var peakAges: [Double] = []
    private var waveform: [Float] = []
    private var gridX: [Float] = []
    private var lastTime: CFTimeInterval = 0
    private var lastVersion = -1
    private var latest: LumenScopeSource.Snapshot?
    private var target: [Float] = []
    private var settingsChanged = true
    private var waveformWidth: CGFloat = -1

    public override var fragmentFunctionName: String { style.scopeFragment }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupAccessibility()
    }

    // MARK: Data

    private func targetLevels(_ snapshot: LumenScopeSource.Snapshot, count n: Int) -> [Float] {
        if let levels = snapshot.levels, !levels.isEmpty {
            gridX = [0.25, 0.5, 0.75]
            return (0..<n).map { index in
                let position = Double(index) / Double(max(n - 1, 1)) * Double(levels.count - 1)
                return min(max(levels[Int(position.rounded())], 0), 1)
            }
        }

        let bins = snapshot.spectrum
        guard bins.count > 1 else {
            gridX = []
            return [Float](repeating: 0, count: n)
        }

        let nyquist = snapshot.sampleRate * 0.5
        let binHz = nyquist / Double(bins.count)
        let fMax = min(maxFrequency ?? nyquist, nyquist)
        let fMin = min(max(minFrequency, binHz), fMax * 0.5)
        let ratio = fMax / fMin
        let decibelRange = max(maxDecibels - minDecibels, 1)

        gridX = [50, 100, 200, 500, 1_000, 2_000, 5_000, 10_000]
            .filter { $0 > fMin && $0 < fMax }
            .map { Float(log($0 / fMin) / log(ratio)) }

        var out = [Float](repeating: 0, count: n)
        for index in 0..<n {
            let f0 = fMin * pow(ratio, Double(index) / Double(n))
            let f1 = fMin * pow(ratio, Double(index + 1) / Double(n))
            let b0 = f0 / binHz
            let b1 = f1 / binHz

            var magnitude: Float
            if b1 - b0 < 1 {
                let center = (b0 + b1) * 0.5
                let k = min(Int(center), bins.count - 1)
                let t = Float(center - Double(k))
                let a = bins[k]
                let b = bins[min(k + 1, bins.count - 1)]
                magnitude = a + (b - a) * t
            } else {
                let lower = min(Int(b0), bins.count - 1)
                let upper = min(Int(b1), bins.count - 1)
                magnitude = bins[lower...upper].max() ?? 0
            }

            let decibels = 20 * log10(max(Double(magnitude), 1e-9))
            out[index] = Float(min(max((decibels - minDecibels) / decibelRange, 0), 1))
        }
        return out
    }

    private func updateWaveform(_ samples: [Float]) {
        gridX = (1..<8).map { Float($0) / 8 }
        let maxCount = max(min(1000, Int(bounds.width * 2)), 2)
        guard samples.count > maxCount else {
            waveform = samples
            return
        }
        let stride = Double(samples.count - 1) / Double(maxCount - 1)
        waveform = (0..<maxCount).map { samples[Int((Double($0) * stride).rounded())] }
    }

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        guard let source else {
            lastTime = 0
            return base
        }

        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        if let fresh = source.snapshot(ifNewerThan: lastVersion) {
            lastVersion = fresh.version
            latest = fresh
            settingsChanged = true
        }
        let dirty = settingsChanged
        settingsChanged = false
        var moved = dirty

        if mode == .waveform {
            if dirty || waveformWidth != bounds.width {
                waveformWidth = bounds.width
                updateWaveform(latest?.waveform ?? [])
                moved = true
            }
        } else if let latest {
            let n = min(max(bandCount, 1), 256)
            if dirty || target.count != n { target = targetLevels(latest, count: n) }
            if display.count != n {
                display = target
                peakValues = target
                peakAges = [Double](repeating: 0, count: n)
                moved = true
            }

            let attackK = Float(1 - exp(-dt * attackSpeed))
            let releaseK = Float(1 - exp(-dt * releaseSpeed))
            for index in 0..<n {
                let t = target[index]
                let oldDisplay = display[index]
                let oldPeak = peakValues[index]
                display[index] += (t - display[index]) * (t > display[index] ? attackK : releaseK)

                if display[index] >= peakValues[index] {
                    peakValues[index] = display[index]
                    peakAges[index] = 0
                } else {
                    peakAges[index] += dt
                    if peakAges[index] > 0.8 {
                        peakValues[index] = max(display[index], peakValues[index] - Float(dt * 0.6))
                    }
                }
                if abs(display[index] - oldDisplay) > 1e-5 || abs(peakValues[index] - oldPeak) > 1e-5 {
                    moved = true
                }
            }
        }
        contentUnchanged = !base && !moved

        if !isLive { lastTime = 0 }
        return base || isLive
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let pad: CGFloat = 6
        let left = Float(-bounds.width * 0.5 + pad)
        let right = Float(bounds.width * 0.5 - pad)
        let bottom = Float(-bounds.height * 0.5 + pad)
        let top = Float(bounds.height * 0.5 - pad)

        var values = mode == .waveform ? waveform : display
        if values.isEmpty { values = [0] }
        var peaks = mode == .waveform ? [] : peakValues
        if peaks.count != values.count { peaks = [Float](repeating: 0, count: values.count) }

        var grid: [Float] = Array(gridX.prefix(8))
        let gridCount = grid.count
        while grid.count < 8 { grid.append(0) }

        let modeIndex: Int32
        switch mode {
        case .bars: modeIndex = 0
        case .line: modeIndex = 1
        case .waveform: modeIndex = 2
        }

        var info = LUScopeInfo(
            area: SIMD4<Float>(left, bottom, right, top),
            gridX: (grid[0], grid[1], grid[2], grid[3], grid[4], grid[5], grid[6], grid[7]),
            count: Int32(values.count),
            mode: modeIndex,
            gridXCount: Int32(gridCount),
            barGap: 0.28,
            showPeaks: showsPeaks && mode != .waveform ? 1 : 0,
            padding: (0, 0, 0)
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUScopeInfo>.stride, index: 1)
        encoder.setFragmentBytes(values, length: MemoryLayout<Float>.stride * values.count, index: 2)
        encoder.setFragmentBytes(peaks, length: MemoryLayout<Float>.stride * peaks.count, index: 3)
    }

    // MARK: Accessibility

    #if canImport(UIKit)
    private func setupAccessibility() {
        isAccessibilityElement = true
        accessibilityTraits = [.image, .updatesFrequently]
        accessibilityLabel = label
    }
    #else
    private func setupAccessibility() {}

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .image }
    public override func accessibilityLabel() -> String? { label }
    #endif
}
