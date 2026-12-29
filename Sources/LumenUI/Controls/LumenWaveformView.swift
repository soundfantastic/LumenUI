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
/// whole file down to single samples: the samples live in a GPU buffer and
/// a compute kernel sums them up per pixel column (min, max, RMS) whenever
/// the view moves.
///
/// Drag to select, drag a handle to adjust, click or tap to move the
/// playhead. Zoom with pinch (trackpad or touch) or the mouse wheel; scroll
/// with a horizontal swipe (two fingers on iOS).
public final class LumenWaveformView: LumenControlView {

    /// Mono samples, -1...1.
    public var samples: [Float] = [] {
        didSet { uploadSamples(); zoomToFit() }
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

    private var sampleBuffer: MTLBuffer?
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

    override func dragHold(at start: CGPoint) -> DragHold { .horizontal }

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

    // MARK: Samples

    private func uploadSamples() {
        sampleBuffer = samples.isEmpty ? nil
            : LumenRenderer.shared.device.makeBuffer(bytes: samples, length: samples.count * MemoryLayout<Float>.stride,
                                                     options: .storageModeShared)
        columnsDirty = true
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

    /// Recomputes the column summaries on the GPU when the view moved.
    /// Committed at once, ahead of the frame that draws them.
    private func updateColumns(scale: CGFloat) {
        let count = min(max(Int(area.width * scale), 1), Self.maxColumns)
        if columnBuffer == nil {
            columnBuffer = LumenRenderer.shared.device.makeBuffer(length: Self.maxColumns * MemoryLayout<SIMD4<Float>>.stride,
                                                                  options: .storageModePrivate)
        }
        guard let columnBuffer, columnsDirty || count != columnCount else { return }
        guard let sampleBuffer, !samples.isEmpty else {
            columnCount = 0
            return
        }
        guard let pipeline = try? LumenRenderer.shared.computePipeline("lumen_waveform_columns"),
              let commandBuffer = LumenRenderer.shared.commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        columnCount = count
        columnsDirty = false

        let start = max(visibleStart, 0).rounded(.down)
        var info = LUWaveformColumnsInfo()
        info.start = UInt32(start)
        info.startFraction = Float(visibleStart - start)
        info.span = Float(Double(area.width) * samplesPerPoint / Double(count))
        info.columns = UInt32(count)
        info.sampleCount = UInt32(samples.count)

        commandBuffer.label = "Lumen.waveformColumns"
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(sampleBuffer, offset: 0, index: 0)
        encoder.setBuffer(columnBuffer, offset: 0, index: 1)
        encoder.setBytes(&info, length: MemoryLayout<LUWaveformColumnsInfo>.stride, index: 2)
        encoder.dispatchThreadgroups(MTLSize(width: (count + 63) / 64, height: 1, depth: 1),
                                     threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
        encoder.endEncoding()
        commandBuffer.commit()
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
