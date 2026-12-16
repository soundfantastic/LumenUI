import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A waveform editor drawn by a Metal shader: peak and RMS layers, a
/// selection or loop with handles, and a playhead. Zooms smoothly from the
/// whole file down to single samples: the view keeps a min/max/RMS summary
/// of the samples and sends the GPU one entry per pixel column.
///
/// Drag to select, drag a handle to adjust, click or tap to move the
/// playhead. Zoom with pinch (trackpad or touch) or the mouse wheel; scroll
/// with a horizontal swipe (two fingers on iOS).
public final class LumenWaveformView: LumenControlView {

    /// Mono samples, -1...1.
    public var samples: [Float] = [] {
        didSet { buildSummary(); zoomToFit() }
    }

    public var sampleRate: Double = 48_000 { didSet { setNeedsRender() } }

    /// Selected samples (also the loop when `isLooping`).
    public var selection: ClosedRange<Int>? { didSet { setNeedsRender(); updateAccessibility() } }
    public var isLooping = false { didSet { setNeedsRender() } }

    /// Playhead in samples; nil to hide.
    public var playhead: Int? { didSet { if playhead != oldValue { setNeedsRender() } } }

    /// Vertical zoom.
    public var amplitudeScale: Double = 1 { didSet { setNeedsRender() } }

    public var onSelectionChange: ((ClosedRange<Int>?) -> Void)?
    /// Click or tap: the sample to move the playhead to.
    public var onSeek: ((Int) -> Void)?

    /// First visible sample (fractional) and samples per point.
    public private(set) var visibleStart: Double = 0
    public private(set) var samplesPerPoint: Double = 1

    public override var fragmentFunctionName: String { style.waveformFragment }

    static let maxColumns = 4096

    // Summary levels: level k holds blocks of 4^(k+1) samples.
    private var mins: [[Float]] = []
    private var maxs: [[Float]] = []
    private var squares: [[Float]] = []
    private var columnBuffer: MTLBuffer?
    private var columnCount = 0
    private var columnsDirty = true
    private let labels = LumenTextMask()

    // Editing
    private enum Drag { case none, selecting(anchor: Int), lowerHandle, upperHandle }
    private var drag = Drag.none
    private var pressX: CGFloat = 0
    private var moved = false
    private var pinchStartSPP = 1.0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labels.weight = 0.23
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labels.weight = 0.23
        setupPlatform()
    }

    // MARK: Summary

    private func buildSummary() {
        mins = []; maxs = []; squares = []
        var currentMin = samples
        var currentMax = samples
        var currentSq = samples.map { $0 * $0 }
        while currentMin.count > 4 {
            let n = (currentMin.count + 3) / 4
            var nextMin = [Float](repeating: 0, count: n)
            var nextMax = [Float](repeating: 0, count: n)
            var nextSq = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let lo = i * 4
                let hi = min(lo + 4, currentMin.count)
                var mn = Float.greatestFiniteMagnitude, mx = -Float.greatestFiniteMagnitude, sq: Float = 0
                for j in lo..<hi {
                    mn = min(mn, currentMin[j]); mx = max(mx, currentMax[j]); sq += currentSq[j]
                }
                nextMin[i] = mn; nextMax[i] = mx; nextSq[i] = sq
            }
            mins.append(nextMin); maxs.append(nextMax); squares.append(nextSq)
            currentMin = nextMin; currentMax = nextMax; currentSq = nextSq
        }
        columnsDirty = true
    }

    /// Min, max and RMS of samples a ..< b.
    private func summary(_ a: Double, _ b: Double) -> SIMD4<Float> {
        let count = samples.count
        guard count > 0 else { return .zero }
        let lo = min(max(Int(a.rounded(.down)), 0), count - 1)
        let hi = min(max(Int(b.rounded(.up)), lo + 1), count)
        let span = hi - lo
        var mn = Float.greatestFiniteMagnitude, mx = -Float.greatestFiniteMagnitude, sq: Float = 0, n = 0
        var level = -1
        var block = 1
        while level + 1 < mins.count && block * 4 * 2 <= span {
            level += 1
            block *= 4
        }
        if level < 0 {
            // Few samples per column: read them directly, joined to the next
            // sample so zoomed-in waveforms stay continuous.
            for i in lo..<min(hi + 1, count) {
                let v = samples[i]
                mn = min(mn, v); mx = max(mx, v); sq += v * v; n += 1
            }
        } else {
            for i in (lo / block)..<min((hi + block - 1) / block, mins[level].count) {
                mn = min(mn, mins[level][i]); mx = max(mx, maxs[level][i]); sq += squares[level][i]
                n += block
            }
        }
        return SIMD4<Float>(mn, mx, (sq / Float(max(n, 1))).squareRoot(), 0)
    }

    // MARK: Viewing

    private var area: CGRect { bounds.insetBy(dx: 2, dy: 2) }
    private var totalPoints: CGFloat { max(area.width, 1) }
    private var maxSamplesPerPoint: Double { max(Double(samples.count) / Double(totalPoints), 1.0 / 8) }
    private var minSamplesPerPoint: Double { 1.0 / 8 }

    private var isFitted = true

    public func zoomToFit() {
        isFitted = true
        visibleStart = 0
        samplesPerPoint = maxSamplesPerPoint
        columnsDirty = true
        setNeedsRender()
    }

    /// Zooms by `factor` (> 1 zooms in) keeping the sample under `x` in place.
    public func zoom(by factor: Double, around x: CGFloat) {
        let anchor = sample(atX: x)
        samplesPerPoint = min(max(samplesPerPoint / factor, minSamplesPerPoint), maxSamplesPerPoint)
        visibleStart = anchor - Double(x - area.minX) * samplesPerPoint
        isFitted = false
        clampView()
    }

    public func scroll(by points: CGFloat) {
        visibleStart += Double(points) * samplesPerPoint
        isFitted = false
        clampView()
    }

    private func relayout() {
        if isFitted { zoomToFit() } else { clampView() }
    }

    private func clampView() {
        samplesPerPoint = min(max(samplesPerPoint, minSamplesPerPoint), maxSamplesPerPoint)
        let visible = Double(totalPoints) * samplesPerPoint
        visibleStart = min(max(visibleStart, 0), max(Double(samples.count) - visible, 0))
        columnsDirty = true
        setNeedsRender()
    }

    func sample(atX x: CGFloat) -> Double {
        visibleStart + Double(x - area.minX) * samplesPerPoint
    }

    func x(forSample s: Double) -> CGFloat {
        area.minX + CGFloat((s - visibleStart) / samplesPerPoint)
    }

    private func clampedSample(atX x: CGFloat) -> Int {
        min(max(Int(sample(atX: x).rounded()), 0), max(samples.count - 1, 0))
    }

    // MARK: Editing (top-down view coordinates)

    private func pressBegan(at point: CGPoint) {
        guard isEnabled, !samples.isEmpty else { return }
        pressX = point.x
        moved = false
        if let selection {
            if abs(point.x - x(forSample: Double(selection.lowerBound))) < 10 { drag = .lowerHandle; return }
            if abs(point.x - x(forSample: Double(selection.upperBound))) < 10 { drag = .upperHandle; return }
        }
        drag = .selecting(anchor: clampedSample(atX: point.x))
    }

    private func pressMoved(to point: CGPoint) {
        if abs(point.x - pressX) > 3 { moved = true }
        guard moved else { return }
        let s = clampedSample(atX: point.x)
        var newSelection = selection
        switch drag {
        case .selecting(let anchor):
            newSelection = min(anchor, s)...max(anchor, s)
        case .lowerHandle:
            if let selection { newSelection = min(s, selection.upperBound)...selection.upperBound }
        case .upperHandle:
            if let selection { newSelection = selection.lowerBound...max(s, selection.lowerBound) }
        case .none:
            return
        }
        if newSelection != selection {
            selection = newSelection
            onSelectionChange?(selection)
        }
    }

    private func pressEnded(at point: CGPoint) {
        defer { drag = .none }
        guard case .selecting = drag, !moved else { return }
        // A click: move the playhead there and drop the selection.
        let s = clampedSample(atX: point.x)
        if selection != nil {
            selection = nil
            onSelectionChange?(nil)
        }
        playhead = s
        onSeek?(s)
    }

    // MARK: Rendering

    private func updateColumns(scale: CGFloat) {
        let count = min(max(Int(area.width * scale), 1), Self.maxColumns)
        if columnBuffer == nil {
            columnBuffer = LumenRenderer.shared.device.makeBuffer(length: Self.maxColumns * MemoryLayout<SIMD4<Float>>.stride,
                                                                  options: .storageModeShared)
        }
        guard let buffer = columnBuffer, columnsDirty || count != columnCount else { return }
        columnCount = count
        columnsDirty = false
        let pointer = buffer.contents().bindMemory(to: SIMD4<Float>.self, capacity: Self.maxColumns)
        let span = Double(area.width) * samplesPerPoint / Double(count)
        for c in 0..<count {
            let a = visibleStart + Double(c) * span
            pointer[c] = a >= Double(samples.count) ? .zero : summary(a, a + span)
        }
    }

    private func seconds(_ s: Int) -> String {
        String(format: "%.3f s", Double(s) / sampleRate)
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        if isFitted && samplesPerPoint != maxSamplesPerPoint {
            // Resized without a layout pass (offscreen rendering)
            samplesPerPoint = maxSamplesPerPoint
            visibleStart = 0
            columnsDirty = true
        }
        updateColumns(scale: scale)
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5

        let label: String
        if let selection {
            label = "\(seconds(selection.lowerBound)) – \(seconds(selection.upperBound))  (\(seconds(selection.count)))"
        } else {
            label = samples.isEmpty ? "" : String(format: "%.2f s", Double(samples.count) / sampleRate)
        }
        let fontSize = min(max(bounds.height * 0.07, 9), 12)
        let labelWidth = LumenTextAtlas.measure([label], fontSize: fontSize).first ?? 0
        labels.update(texts: [label], centers: [CGPoint(x: area.minX + 16 + labelWidth * 0.5,
                                                         y: bounds.height - area.minY - fontSize - 4)],
                      canvasSize: bounds.size, fontSize: fontSize, scale: scale)

        var info = LUWaveformInfo()
        info.area = SIMD4<Float>(Float(area.minX - halfW), Float(halfH - area.maxY), Float(area.width), Float(area.height))
        if let selection {
            info.selection = SIMD4<Float>(Float(x(forSample: Double(selection.lowerBound)) - halfW),
                                          Float(x(forSample: Double(selection.upperBound)) - halfW),
                                          1, isLooping ? 1 : 0)
        }
        info.labelRect = labels.centeredRect
        if let playhead {
            let px = x(forSample: Double(playhead))
            info.playheadX = px >= area.minX && px <= area.maxX ? Float(px - halfW) : -1e5
        } else {
            info.playheadX = -1e5
        }
        info.columns = Int32(columnCount)
        info.columnWidth = Float(area.width / CGFloat(max(columnCount, 1)))
        info.hasLabels = labels.texture != nil && !label.isEmpty ? 1 : 0
        info.amplitudeScale = Float(amplitudeScale)
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUWaveformInfo>.stride, index: 1)
        if let columnBuffer { encoder.setFragmentBuffer(columnBuffer, offset: 0, index: 2) }
        encoder.setFragmentTexture(labels.texture ?? LumenTextMask.empty, index: 0)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 160) }
    public override func layoutSubviews() {
        super.layoutSubviews()
        relayout()
    }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 160) }
    public override var isFlipped: Bool { true }
    public override func layout() {
        super.layout()
        relayout()
    }
    #endif

    // MARK: Accessibility

    private func updateAccessibility() {
        let value = selection.map { "Selection \(seconds($0.lowerBound)) to \(seconds($0.upperBound))" }
            ?? String(format: "%.2f seconds", Double(samples.count) / sampleRate)
        #if canImport(UIKit)
        accessibilityValue = value
        #else
        setAccessibilityValue(value)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenWaveformView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityLabel = "Waveform"
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:))))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.minimumNumberOfTouches = 2
        addGestureRecognizer(pan)
    }

    @objc private func handlePinch(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began: pinchStartSPP = samplesPerPoint
        case .changed:
            let x = pinch.location(in: self).x
            let anchor = sample(atX: x)
            samplesPerPoint = min(max(pinchStartSPP / Double(pinch.scale), minSamplesPerPoint), maxSamplesPerPoint)
            visibleStart = anchor - Double(x - area.minX) * samplesPerPoint
            isFitted = false
            clampView()
        default: break
        }
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        guard pan.state == .changed else { return }
        scroll(by: -pan.translation(in: self).x)
        pan.setTranslation(.zero, in: self)
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touches.count == 1, event?.allTouches?.count ?? 1 == 1, let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard event?.allTouches?.count ?? 1 == 1, let touch = touches.first else { return }
        pressMoved(to: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressEnded(at: touch.location(in: self))
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        drag = .none
    }
}
#else
extension LumenWaveformView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Waveform")
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public override func mouseDown(with event: NSEvent) { pressBegan(at: convert(event.locationInWindow, from: nil)) }
    public override func mouseDragged(with event: NSEvent) { pressMoved(to: convert(event.locationInWindow, from: nil)) }
    public override func mouseUp(with event: NSEvent) { pressEnded(at: convert(event.locationInWindow, from: nil)) }

    public override func magnify(with event: NSEvent) {
        zoom(by: 1 + Double(event.magnification), around: convert(event.locationInWindow, from: nil).x)
    }

    /// Horizontal swipes scroll; a mouse wheel zooms. Vertical trackpad
    /// scrolling goes on to the enclosing scroll view.
    public override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
            scroll(by: -event.scrollingDeltaX * (event.hasPreciseScrollingDeltas ? 1 : 8))
        } else if !event.hasPreciseScrollingDeltas && event.scrollingDeltaY != 0 {
            zoom(by: event.scrollingDeltaY > 0 ? 1.25 : 0.8, around: convert(event.locationInWindow, from: nil).x)
        } else {
            super.scrollWheel(with: event)
        }
    }
}
#endif
