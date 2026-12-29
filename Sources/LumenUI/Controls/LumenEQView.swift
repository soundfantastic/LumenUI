import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// One band of a parametric EQ.
public struct LumenEQBand: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case peak, lowShelf, highShelf, lowCut, highCut
    }

    public var kind: Kind
    /// Center or corner frequency in Hz.
    public var frequency: Double
    /// Gain in dB (ignored by the cut filters).
    public var gain: Double
    public var q: Double
    public var isEnabled: Bool

    public init(_ kind: Kind = .peak, frequency: Double, gain: Double = 0, q: Double = 0.9, isEnabled: Bool = true) {
        self.kind = kind
        self.frequency = frequency
        self.gain = gain
        self.q = q
        self.isEnabled = isEnabled
    }

    /// Normalized biquad coefficients (Robert Bristow-Johnson's cookbook):
    /// b0, b1, b2, a1, a2 with a0 = 1.
    public func coefficients(sampleRate: Double) -> (b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        let f = min(max(frequency, 1), sampleRate * 0.49)
        let a = pow(10, gain / 40)
        let w0 = 2 * Double.pi * f / sampleRate
        let cw = cos(w0)
        let alpha = sin(w0) / (2 * max(q, 0.05))
        let shelf = 2 * a.squareRoot() * alpha
        var b0 = 1.0, b1 = 0.0, b2 = 0.0, a0 = 1.0, a1 = 0.0, a2 = 0.0
        switch kind {
        case .peak:
            b0 = 1 + alpha * a; b1 = -2 * cw; b2 = 1 - alpha * a
            a0 = 1 + alpha / a; a1 = -2 * cw; a2 = 1 - alpha / a
        case .lowShelf:
            b0 = a * ((a + 1) - (a - 1) * cw + shelf)
            b1 = 2 * a * ((a - 1) - (a + 1) * cw)
            b2 = a * ((a + 1) - (a - 1) * cw - shelf)
            a0 = (a + 1) + (a - 1) * cw + shelf
            a1 = -2 * ((a - 1) + (a + 1) * cw)
            a2 = (a + 1) + (a - 1) * cw - shelf
        case .highShelf:
            b0 = a * ((a + 1) + (a - 1) * cw + shelf)
            b1 = -2 * a * ((a - 1) + (a + 1) * cw)
            b2 = a * ((a + 1) + (a - 1) * cw - shelf)
            a0 = (a + 1) - (a - 1) * cw + shelf
            a1 = 2 * ((a - 1) - (a + 1) * cw)
            a2 = (a + 1) - (a - 1) * cw - shelf
        case .lowCut:
            b0 = (1 + cw) / 2; b1 = -(1 + cw); b2 = (1 + cw) / 2
            a0 = 1 + alpha; a1 = -2 * cw; a2 = 1 - alpha
        case .highCut:
            b0 = (1 - cw) / 2; b1 = 1 - cw; b2 = (1 - cw) / 2
            a0 = 1 + alpha; a1 = -2 * cw; a2 = 1 - alpha
        }
        return (b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)
    }

    /// Gain of this band in dB at `frequency`.
    public func response(at frequency: Double, sampleRate: Double) -> Double {
        guard isEnabled else { return 0 }
        let c = coefficients(sampleRate: sampleRate)
        let w = 2 * Double.pi * frequency / sampleRate
        let nr = c.b0 + c.b1 * cos(w) + c.b2 * cos(2 * w)
        let ni = -(c.b1 * sin(w) + c.b2 * sin(2 * w))
        let dr = 1 + c.a1 * cos(w) + c.a2 * cos(2 * w)
        let di = -(c.a1 * sin(w) + c.a2 * sin(2 * w))
        return 10 * log10(max(nr * nr + ni * ni, 1e-24) / max(dr * dr + di * di, 1e-24))
    }

    var hasGain: Bool { kind == .peak || kind == .lowShelf || kind == .highShelf }
}

/// A parametric EQ editor drawn by a Metal shader. The response is computed
/// exactly, per pixel column, from each band's biquad, over an optional live
/// spectrum. Drag a node to change frequency and gain; scroll over it (Mac)
/// or pinch (iOS) to change Q; double-tap it to reset its gain.
public final class LumenEQView: LumenControlView {

    /// Up to 8 bands.
    public var bands: [LumenEQBand] = [] {
        didSet { setNeedsRender(); updateAccessibility() }
    }

    public var sampleRate: Double = 48_000 { didSet { setNeedsRender() } }
    public var minFrequency: Double = 20 { didSet { if minFrequency != oldValue { lastVersion = -1; remapsSpectrum = true; setNeedsRender() } } }
    public var maxFrequency: Double = 20_000 { didSet { if maxFrequency != oldValue { lastVersion = -1; remapsSpectrum = true; setNeedsRender() } } }
    /// The plot spans ±rangeDB.
    public var rangeDB: Double = 18 { didSet { setNeedsRender() } }

    /// Live spectrum behind the curve (FFT magnitudes or ready-made levels).
    public var source: LumenScopeSource? { didSet { lastVersion = -1; setNeedsRender() } }
    public var isLive = true { didSet { if isLive { setNeedsRender() } } }

    public var onChange: (([LumenEQBand]) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var selectedBand: Int?
    public private(set) var isTracking = false

    public override var fragmentFunctionName: String { style.eqFragment }

    static let maxBands = Int(LU_EQ_MAX_BANDS)
    static let spectrumBins = Int(LU_EQ_SPECTRUM)

    private var spectrum = [Float](repeating: 0, count: Int(LU_EQ_SPECTRUM))
    private var lastVersion = -1
    private var remapsSpectrum = false
    private var lastTime: CFTimeInterval = 0
    private let labels = LumenTextMask()
    private var dragOffset = CGSize.zero
    private var lastTapTime: CFTimeInterval = 0
    private var lastTapBand: Int?
    private var pinchStartQ = 1.0

    /// Only a drag of a node; elsewhere the page scrolls.
    override func dragHold(at start: CGPoint) -> DragHold {
        isTracking || band(near: start) != nil ? .all : .none
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labels.weight = 0.23
        setupPlatform()
        updateAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labels.weight = 0.23
        setupPlatform()
        updateAccessibility()
    }

    // MARK: Geometry (top-down view coordinates)

    private var plot: CGRect { bounds.insetBy(dx: 2, dy: 2) }

    func x(forFrequency f: Double) -> CGFloat {
        let t = log(max(f, minFrequency) / minFrequency) / log(maxFrequency / minFrequency)
        return plot.minX + CGFloat(t) * plot.width
    }

    func frequency(atX x: CGFloat) -> Double {
        let t = Double(min(max((x - plot.minX) / max(plot.width, 1), 0), 1))
        return minFrequency * pow(maxFrequency / minFrequency, t)
    }

    func y(forGain db: Double) -> CGFloat {
        plot.midY - CGFloat(db / rangeDB) * plot.height * 0.5
    }

    func gain(atY y: CGFloat) -> Double {
        Double((plot.midY - y) / max(plot.height * 0.5, 1)) * rangeDB
    }

    /// Where band `index`'s node is drawn: at its gain, or on the curve for cuts.
    func nodePoint(_ index: Int) -> CGPoint {
        let band = bands[index]
        let db = band.hasGain ? band.gain : band.response(at: band.frequency, sampleRate: sampleRate)
        return CGPoint(x: x(forFrequency: band.frequency), y: y(forGain: min(max(db, -rangeDB), rangeDB)))
    }

    private func band(near point: CGPoint) -> Int? {
        var best: (Int, CGFloat)?
        for index in bands.indices.prefix(Self.maxBands) {
            let node = nodePoint(index)
            let distance = hypot(node.x - point.x, node.y - point.y)
            if distance < 22, distance < (best?.1 ?? .infinity) { best = (index, distance) }
        }
        return best?.0
    }

    // MARK: Editing

    private func pressBegan(at point: CGPoint, time: CFTimeInterval) {
        guard isEnabled else { return }
        guard let index = band(near: point) else {
            selectedBand = nil
            setNeedsRender()
            return
        }
        if lastTapBand == index && time - lastTapTime < 0.35 {
            if bands[index].hasGain { bands[index].gain = 0 }
            onChange?(bands)
        }
        lastTapBand = index
        lastTapTime = time
        selectedBand = index
        let node = nodePoint(index)
        dragOffset = CGSize(width: node.x - point.x, height: node.y - point.y)
        isTracking = true
        onEditingChanged?(true)
        setNeedsRender()
    }

    private func pressMoved(to point: CGPoint) {
        guard isTracking, let index = selectedBand, bands.indices.contains(index) else { return }
        let target = CGPoint(x: point.x + dragOffset.width, y: point.y + dragOffset.height)
        var band = bands[index]
        band.frequency = (frequency(atX: target.x) * 10).rounded() / 10
        if band.hasGain {
            band.gain = (min(max(gain(atY: target.y), -rangeDB), rangeDB) * 10).rounded() / 10
        }
        if band != bands[index] {
            bands[index] = band
            onChange?(bands)
        }
    }

    private func pressEnded() {
        guard isTracking else { return }
        isTracking = false
        onEditingChanged?(false)
        setNeedsRender()
    }

    /// Q of the selected band (or the one under the pointer) by a factor.
    private func scaleQ(_ factor: Double, at point: CGPoint?) {
        let index = point.flatMap { band(near: $0) } ?? selectedBand
        guard let index, bands.indices.contains(index) else { return }
        selectedBand = index
        bands[index].q = min(max(bands[index].q * factor, 0.1), 18)
        onChange?(bands)
    }

    // MARK: Spectrum

    private func readSpectrum() -> Bool {
        guard let source, let snapshot = source.snapshot(ifNewerThan: lastVersion) else { return false }
        lastVersion = snapshot.version
        var target = [Float](repeating: 0, count: Self.spectrumBins)
        if let levels = snapshot.levels, !levels.isEmpty {
            for i in 0..<Self.spectrumBins {
                target[i] = levels[min(i * levels.count / Self.spectrumBins, levels.count - 1)]
            }
        } else if !snapshot.spectrum.isEmpty {
            let bins = snapshot.spectrum
            let nyquist = snapshot.sampleRate / 2
            let ratio = maxFrequency / minFrequency
            for i in 0..<Self.spectrumBins {
                let f0 = minFrequency * pow(ratio, Double(i) / Double(Self.spectrumBins))
                let f1 = minFrequency * pow(ratio, Double(i + 1) / Double(Self.spectrumBins))
                let b0 = min(Int(f0 / nyquist * Double(bins.count)), bins.count - 1)
                let b1 = min(max(Int(f1 / nyquist * Double(bins.count)), b0 + 1), bins.count)
                var peak: Float = 0
                for b in b0..<b1 { peak = max(peak, bins[b]) }
                let db = 20 * log10(max(peak, 1e-7))
                target[i] = min(max((db + 80) / 80, 0), 1)
            }
        }
        for i in 0..<Self.spectrumBins {
            if remapsSpectrum { spectrum[i] = target[i] }
            else { spectrum[i] += (target[i] - spectrum[i]) * (target[i] > spectrum[i] ? 0.6 : 0.2) }
        }
        remapsSpectrum = false
        return true
    }

    // MARK: Animation and rendering

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        lastTime = time
        let live = source != nil && isLive
        let changed = live && readSpectrum()
        contentUnchanged = live && !base && !changed
        return base || live
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5

        // Axis labels, drawn into one mask covering the view (origin bottom-left, y up).
        var texts: [String] = []
        var centers: [CGPoint] = []
        for (f, label) in [(100.0, "100"), (1000.0, "1k"), (10_000.0, "10k")] {
            texts.append(label)
            centers.append(CGPoint(x: x(forFrequency: f) + 12, y: bounds.height - plot.maxY + 9))
        }
        for db in [12.0, -12.0] where db <= rangeDB {
            texts.append(db > 0 ? "+\(Int(db))" : "\(Int(db))")
            centers.append(CGPoint(x: plot.minX + 16, y: bounds.height - y(forGain: db) + 7))
        }
        labels.update(texts: texts, centers: centers, canvasSize: bounds.size, fontSize: 9.5, scale: scale)

        var info = LUEQInfo()
        let count = min(bands.count, Self.maxBands)
        withUnsafeMutableBytes(of: &info.coeffs) { raw in
            let coeffs = raw.bindMemory(to: SIMD4<Float>.self)
            for i in 0..<count {
                let c = bands[i].coefficients(sampleRate: sampleRate)
                coeffs[i] = SIMD4<Float>(Float(c.b0), Float(c.b1), Float(c.b2), Float(c.a1))
            }
        }
        withUnsafeMutableBytes(of: &info.coeffs2) { raw in
            let coeffs = raw.bindMemory(to: SIMD4<Float>.self)
            for i in 0..<count {
                let c = bands[i].coefficients(sampleRate: sampleRate)
                let node = nodePoint(i)
                coeffs[i] = SIMD4<Float>(Float(c.a2), bands[i].isEnabled ? 1 : 0,
                                         Float(node.x - halfW), Float(halfH - node.y))
            }
        }
        withUnsafeMutableBytes(of: &info.spectrum) { raw in
            let values = raw.bindMemory(to: Float.self)
            for i in 0..<Self.spectrumBins { values[i] = spectrum[i] }
        }
        info.plot = SIMD4<Float>(Float(plot.minX - halfW), Float(halfH - plot.maxY), Float(plot.width), Float(plot.height))
        info.labelRect = labels.centeredRect
        info.bandCount = Int32(count)
        info.selected = Int32(selectedBand ?? -1)
        info.minFreq = Float(minFrequency)
        info.maxFreq = Float(maxFrequency)
        info.rangeDB = Float(rangeDB)
        info.sampleRate = Float(sampleRate)
        info.hasSpectrum = source != nil ? 1 : 0
        info.hasLabels = labels.texture != nil ? 1 : 0
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUEQInfo>.stride, index: 1)
        encoder.setFragmentTexture(labels.texture ?? LumenTextMask.empty, index: 0)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 200) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 200) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    static func describe(_ band: LumenEQBand) -> String {
        let f = band.frequency >= 1000 ? String(format: "%.1f kHz", band.frequency / 1000) : "\(Int(band.frequency)) Hz"
        let kind: String
        switch band.kind {
        case .peak: kind = "Peak"
        case .lowShelf: kind = "Low shelf"
        case .highShelf: kind = "High shelf"
        case .lowCut: kind = "Low cut"
        case .highCut: kind = "High cut"
        }
        let g = band.hasGain ? String(format: ", %+.1f dB", band.gain) : ""
        return "\(kind) \(f)\(g)" + (band.isEnabled ? "" : ", off")
    }

    private func updateAccessibility() {
        let text = bands.prefix(Self.maxBands).map(Self.describe).joined(separator: "; ")
        #if canImport(UIKit)
        accessibilityValue = text
        #else
        setAccessibilityValue(text)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenEQView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityLabel = "Equalizer"
        isMultipleTouchEnabled = true
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:))))
    }

    @objc private func handlePinch(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began:
            if let index = selectedBand ?? band(near: pinch.location(in: self)) {
                selectedBand = index
                pinchStartQ = bands[index].q
            }
        case .changed:
            guard let index = selectedBand, bands.indices.contains(index) else { return }
            // Spreading the fingers widens the band (lower Q).
            bands[index].q = min(max(pinchStartQ / Double(pinch.scale), 0.1), 18)
            onChange?(bands)
        default:
            break
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touches.count == 1, let touch = touches.first, event?.allTouches?.count ?? 1 == 1 else { return }
        pressBegan(at: touch.location(in: self), time: touch.timestamp)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, event?.allTouches?.count ?? 1 == 1 else { return }
        pressMoved(to: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }
}
#else
extension LumenEQView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Equalizer")
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        pressBegan(at: convert(event.locationInWindow, from: nil), time: event.timestamp)
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: convert(event.locationInWindow, from: nil))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded()
    }

    /// Scrolling over a node (or with one selected) changes its Q.
    public override func scrollWheel(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard isEnabled, band(near: point) != nil || selectedBand != nil, event.scrollingDeltaY != 0 else {
            super.scrollWheel(with: event)
            return
        }
        let step = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : event.scrollingDeltaY * 0.1
        scaleQ(exp(Double(step)), at: point)
    }
}
#endif
