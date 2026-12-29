import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Shader-rendered sliders in nine shapes, each in its own shader file:
///
/// - `.liquid`: a bubble pushing through a tube of liquid that sloshes when let go.
/// - `.string`: a taut string that bends toward the finger and vibrates on release.
/// - `.ruler`: tick marks slide under a fixed centre line; flick it and it coasts, then snaps to a step.
/// - `.stepped`: discrete stops with labels; the thumb snaps between them with a bump.
/// - `.scrubber`: a seek bar drawn as a waveform, with a magnifying lens while dragging.
/// - `.gradient`: the track shows a gradient; the thumb shows the exact color, with a loupe while dragging.
/// - `.arc`: a glowing arc with a large value in the middle.
/// - `.bipolar`: lights from the centre outward (pan, trim); it catches at zero.
/// - `.bars`: a row of rising bars that light one by one.
///
/// Double-tap / double-click resets to `defaultValue`. Use the SwiftUI types
/// (`LumenLiquidSlider`, `LumenStringSlider`, `LumenRulerSlider`, …) or this view directly.
public final class LumenVariantSliderView: LumenControlView {

    public enum Variant: String, CaseIterable, Sendable {
        case liquid, string, ruler, stepped, scrubber, gradient, arc, bipolar, bars
    }

    public var variant: Variant = .liquid { didSet { if variant != oldValue { setNeedsRender() } } }

    public var range: ClosedRange<Double> = 0...1 { didSet { setValue(value, notify: false) } }

    public var value: Double = 0.5 {
        didSet { if value != oldValue { setNeedsRender(); updateAccessibility() } }
    }

    /// Double-tap / double-click resets to this.
    public var defaultValue: Double = 0.5

    /// Ruler: value of one tick (also what it snaps to). Other variants: optional snapping.
    public var step: Double?

    /// Stepped: the stops' labels; the value is the stop index (range 0...count-1).
    public var stops: [String] = [] {
        didSet {
            if !stops.isEmpty { range = 0...Double(stops.count - 1) }
            setNeedsRender()
        }
    }

    /// Scrubber: waveform levels 0...1 (resampled to 128 columns).
    public var waveform: [Float] = [] { didSet { setNeedsRender() } }

    /// Gradient: track colors, evenly spread (up to eight). Default: the hue circle.
    public var gradient: [SIMD4<Float>] = LumenVariantSliderView.hueStops { didSet { setNeedsRender() } }

    /// Bars: how many bars.
    public var barCount = 14 {
        didSet {
            barCount = min(max(barCount, 2), Self.maxSamples)
            setNeedsRender()
        }
    }

    /// Text of the value (ruler, arc, bipolar, scrubber time).
    public var format: (Double) -> String = { String(format: "%.0f", $0) } { didSet { setNeedsRender() } }

    /// Arc: a small unit under the value.
    public var unit: String = "" { didSet { setNeedsRender() } }

    public var onValueChange: ((Double) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isDragging = false

    public override var fragmentFunctionName: String {
        "\(style.variantSliderFragmentPrefix)_\(variant.rawValue)_fragment"
    }

    static let maxSamples = Int(LU_VSLIDER_SAMPLES)
    static let maxColors = Int(LU_VSLIDER_COLORS)

    public static let hueStops: [SIMD4<Float>] = (0..<7).map { index in
        let hue = Double(index) / 6
        let r = abs(hue * 6 - 3) - 1, g = 2 - abs(hue * 6 - 2), b = 2 - abs(hue * 6 - 4)
        return SIMD4<Float>(Float(min(max(r, 0), 1)), Float(min(max(g, 0), 1)), Float(min(max(b, 0), 1)), 1)
    }

    // Animation state
    private var thumb: Double = 0.5          // normalized, springs for stepped
    private var thumbVelocity: Double = 0
    private var pull: Double = 0             // string
    private var pullVelocity: Double = 0
    private var wobble: Double = 0           // liquid
    private var wobbleVelocity: Double = 0
    private var dragAmount: Double = 0
    private var bump: Double = 0
    private var rulerVelocity: Double = 0    // ticks per second while coasting
    private var pops: [Double] = Array(repeating: 0, count: Int(LU_VSLIDER_SAMPLES))
    private var litBars = -1
    private var clock: Double = 0
    private var lastTime: CFTimeInterval = 0
    private var lastDragX: CGFloat = 0
    private var lastDragTime: CFTimeInterval = 0
    private let labels = LumenTextMask()
    private let valueText = LumenTextMask()

    override func dragHold(at start: CGPoint) -> DragHold { variant == .arc ? .all : .horizontal }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labels.weight = 0.23
        valueText.weight = 0.3
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labels.weight = 0.23
        valueText.weight = 0.3
        setupPlatform()
    }

    // MARK: Value

    var normalized: Double {
        let span = range.upperBound - range.lowerBound
        return span > 0 ? (value - range.lowerBound) / span : 0
    }

    func valueAt(normalized n: Double) -> Double {
        range.lowerBound + min(max(n, 0), 1) * (range.upperBound - range.lowerBound)
    }

    /// Clamps, snaps and stores a value; returns true when it changed.
    @discardableResult
    func setValue(_ newValue: Double, notify: Bool = true) -> Bool {
        var v = min(max(newValue, range.lowerBound), range.upperBound)
        if variant == .stepped {
            v = v.rounded()
        } else if let step, step > 0, variant != .ruler || !isDragging {
            v = (v / step).rounded() * step
            v = min(max(v, range.lowerBound), range.upperBound)
        }
        guard v != value else { return false }
        value = v
        if notify { onValueChange?(v) }
        return true
    }

    /// Ruler: ticks per point of drag.
    private var rulerStep: Double { step ?? (range.upperBound - range.lowerBound) / 100 }
    private var tickSpacing: CGFloat { 9 }

    // MARK: Geometry (top-down view coordinates)

    /// The track of the linear variants.
    var trackRect: CGRect {
        let inset: CGFloat
        switch variant {
        case .liquid, .gradient, .bipolar, .bars: inset = 20
        case .string, .stepped: inset = 22
        default: inset = 14
        }
        return bounds.insetBy(dx: inset, dy: 0)
    }

    var arcCenter: CGPoint { CGPoint(x: bounds.midX, y: bounds.height * 0.62) }
    var arcRadius: CGFloat { max(min(bounds.width * 0.4, bounds.height * 0.5), 10) }
    static let arcStart = Double.pi * 0.85     // radians, y down, clockwise
    static let arcSweep = Double.pi * 1.3

    private func fraction(atX x: CGFloat) -> Double {
        let track = trackRect
        return Double((x - track.minX) / max(track.width, 1))
    }

    private func normalizedOnArc(_ point: CGPoint) -> Double {
        var angle = Double(atan2(point.y - arcCenter.y, point.x - arcCenter.x))
        if angle < Self.arcStart - (2 * .pi - Self.arcSweep) / 2 { angle += 2 * .pi }
        return (angle - Self.arcStart) / Self.arcSweep
    }

    // MARK: Interaction (top-down)

    private func pressBegan(at point: CGPoint, time: CFTimeInterval) {
        guard isEnabled else { return }
        isDragging = true
        pressedTarget = 1
        lastDragX = point.x
        lastDragTime = time
        rulerVelocity = 0
        onEditingChanged?(true)
        if variant != .ruler { pressMoved(to: point, time: time) }
        setNeedsRender()
    }

    private func pressMoved(to point: CGPoint, time: CFTimeInterval) {
        guard isDragging else { return }
        switch variant {
        case .ruler:
            let ticks = Double(lastDragX - point.x) / Double(tickSpacing)
            let dt = max(time - lastDragTime, 1.0 / 240)
            rulerVelocity = ticks / dt
            lastDragX = point.x
            lastDragTime = time
            setValue(value + ticks * rulerStep)
        case .arc:
            setValue(valueAt(normalized: normalizedOnArc(point)))
        case .string:
            setValue(valueAt(normalized: fraction(atX: point.x)))
            pull = Double(max(min(bounds.midY - point.y, bounds.height * 0.42), -bounds.height * 0.42))
            pullVelocity = 0
        case .bipolar:
            var n = fraction(atX: point.x)
            // Catches at the centre
            if abs(n - 0.5) < 0.03 {
                if abs(normalized - 0.5) > 1e-9 { bump = 1 }
                n = 0.5
            }
            setValue(valueAt(normalized: n))
        case .stepped:
            let before = value
            setValue(valueAt(normalized: fraction(atX: point.x)))
            if value != before { bump = 1 }
        case .liquid:
            let before = normalized
            setValue(valueAt(normalized: fraction(atX: point.x)))
            wobbleVelocity += (normalized - before) * 60
        default:
            setValue(valueAt(normalized: fraction(atX: point.x)))
        }
        setNeedsRender()
    }

    private func pressEnded() {
        guard isDragging else { return }
        isDragging = false
        pressedTarget = 0
        if variant == .liquid && !reduceMotion { wobbleVelocity += 6 }
        if variant != .ruler || abs(rulerVelocity) < 2 {
            rulerVelocity = 0
            onEditingChanged?(false)
            if variant == .ruler { setValue(value) }
        }
        setNeedsRender()
    }

    private func resetToDefault() {
        guard isEnabled else { return }
        setValue(defaultValue)
        if variant == .bipolar { bump = 1 }
        setNeedsRender()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        clock += dt
        var busy = false

        func settle(_ x: inout Double, _ v: inout Double, to target: Double, stiffness: Double, damping: Double,
                    threshold: Double = 0.0005) {
            if reduceMotion {
                x = target
                v = 0
                return
            }
            v += ((target - x) * stiffness - v * damping) * dt
            x += v * dt
            if abs(target - x) < threshold && abs(v) < threshold * 10 {
                x = target
                v = 0
            } else {
                busy = true
            }
        }

        // Thumb: springs to stops for stepped, follows directly otherwise
        if variant == .stepped {
            settle(&thumb, &thumbVelocity, to: normalized, stiffness: 500, damping: 26)
        } else {
            thumb = normalized
            thumbVelocity = 0
        }

        if variant == .string && !isDragging {
            settle(&pull, &pullVelocity, to: 0, stiffness: 1400, damping: 7, threshold: 0.05)
        }

        if variant == .liquid {
            settle(&wobble, &wobbleVelocity, to: 0, stiffness: 120, damping: 5, threshold: 0.001)
        }

        if variant == .ruler && !isDragging && rulerVelocity != 0 {
            setValue(value + rulerVelocity * rulerStep * dt)
            rulerVelocity *= exp(-dt * 3.5)
            let atEnd = value <= range.lowerBound || value >= range.upperBound
            if abs(rulerVelocity) < 2 || atEnd {
                rulerVelocity = 0
                setValue(value)
                onEditingChanged?(false)
            }
            busy = true
        }

        let dragTarget: Double = isDragging ? 1 : 0
        dragAmount += (dragTarget - dragAmount) * (1 - exp(-dt * (reduceMotion ? 60 : 14)))
        if abs(dragTarget - dragAmount) < 0.003 { dragAmount = dragTarget } else { busy = true }

        if bump > 0 {
            bump = reduceMotion ? 0 : max(0, bump - dt * 4)
            busy = true
        }

        if variant == .bars {
            let lit = Int((normalized * Double(barCount)).rounded())
            if litBars >= 0 && lit != litBars && !reduceMotion {
                for index in min(lit, litBars)..<max(lit, litBars) where index < pops.count { pops[index] = 1 }
            }
            litBars = lit
            for index in 0..<min(barCount, pops.count) where pops[index] > 0 {
                pops[index] = max(0, pops[index] - dt * 5)
                busy = true
            }
        }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        let track = trackRect
        let size = bounds.size

        var info = LUVariantSliderInfo()
        // Linear variants: a horizontal track centered vertically, height by variant.
        let trackHeight: CGFloat
        switch variant {
        case .liquid: trackHeight = min(max(bounds.height * 0.3, 14), 26)
        case .gradient: trackHeight = min(max(bounds.height * 0.18, 10), 16)
        case .scrubber: trackHeight = bounds.height * 0.5
        case .bars: trackHeight = bounds.height * 0.6
        default: trackHeight = 6
        }
        var trackY = bounds.midY
        if variant == .stepped { trackY = bounds.height * 0.38 }
        if variant == .gradient { trackY = bounds.height * 0.7 }
        info.track = SIMD4<Float>(Float(track.minX - halfW), Float(halfH - trackY - trackHeight * 0.5),
                                  Float(track.width), Float(trackHeight))
        if variant == .arc {
            info.track = SIMD4<Float>(Float(arcCenter.x - halfW), Float(halfH - arcCenter.y), Float(arcRadius),
                                      Float(min(max(arcRadius * 0.12, 5), 10)))
        }

        // Text
        var labelTexts: [String] = []
        var labelCenters: [CGPoint] = []      // y up from the bottom
        var labelSize: CGFloat = 11
        var bigText: String?
        var bigCenter = CGPoint.zero
        var bigSize: CGFloat = 14
        switch variant {
        case .stepped:
            labelSize = min(max(bounds.height * 0.16, 10), 13)
            for (index, title) in stops.enumerated() {
                let x = track.minX + track.width * CGFloat(index) / CGFloat(max(stops.count - 1, 1))
                labelTexts.append(title)
                labelCenters.append(CGPoint(x: x, y: size.height - trackY - 22))
            }
        case .ruler:
            bigText = format(value)
            bigSize = min(max(bounds.height * 0.18, 11), 16)
            bigCenter = CGPoint(x: bounds.midX, y: size.height - bigSize)
        case .arc:
            bigText = format(value)
            bigSize = min(max(arcRadius * 0.36, 14), 36)
            bigCenter = CGPoint(x: arcCenter.x, y: size.height - arcCenter.y + bigSize * 0.25)
            if !unit.isEmpty {
                labelTexts = [unit]
                labelCenters = [CGPoint(x: arcCenter.x, y: size.height - arcCenter.y - bigSize * 0.55)]
            }
        case .bipolar:
            bigText = format(value)
            bigSize = 12
            bigCenter = CGPoint(x: bounds.midX, y: size.height - trackY - 22)
            labelTexts = ["L", "R"]
            labelCenters = [CGPoint(x: track.minX, y: size.height - trackY + 18),
                            CGPoint(x: track.maxX, y: size.height - trackY + 18)]
        case .scrubber:
            labelTexts = [format(value)]
            labelSize = 10
            labelCenters = [CGPoint(x: track.maxX - 16, y: 8)]
        default:
            break
        }
        labels.update(texts: labelTexts, centers: labelCenters, canvasSize: size, fontSize: labelSize, scale: scale)
        valueText.update(texts: bigText.map { [$0] } ?? [], centers: [bigCenter], canvasSize: size,
                         fontSize: bigSize, scale: scale)
        info.labelRect = labels.centeredRect
        info.valueRect = valueText.centeredRect
        info.hasLabels = labels.texture != nil && !labelTexts.isEmpty ? 1 : 0
        info.hasValue = valueText.texture != nil && bigText != nil ? 1 : 0

        // Colors
        let colors = gradient.isEmpty ? Self.hueStops : Array(gradient.prefix(Self.maxColors))
        withUnsafeMutableBytes(of: &info.colors) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for index in 0..<Self.maxColors {
                let c = colors[min(index, colors.count - 1)]
                let position = colors.count > 1 ? Float(index) / Float(colors.count - 1) : 0
                slots[index] = SIMD4<Float>(c.x, c.y, c.z, index < colors.count ? position : 2)
            }
        }

        // Samples: waveform levels, or bar pops
        withUnsafeMutableBytes(of: &info.samples) { raw in
            let slots = raw.bindMemory(to: Float.self)
            if variant == .scrubber {
                let source = waveform
                for index in 0..<Self.maxSamples {
                    guard !source.isEmpty else { slots[index] = 0; continue }
                    let a = index * source.count / Self.maxSamples
                    let b = max((index + 1) * source.count / Self.maxSamples, a + 1)
                    var peak: Float = 0
                    for i in a..<min(b, source.count) { peak = max(peak, abs(source[i])) }
                    slots[index] = min(peak, 1)
                }
            } else {
                for index in 0..<Self.maxSamples { slots[index] = index < pops.count ? Float(pops[index]) : 0 }
            }
        }

        info.value = Float(normalized)
        info.thumb = Float(thumb)
        info.pull = Float(pull)
        info.wobble = Float(wobble)
        info.drag = Float(dragAmount)
        info.bump = Float(bump)
        let span = range.upperBound - range.lowerBound
        info.offset = Float(rulerStep > 0 ? (value - range.lowerBound) / rulerStep : 0)
        info.tickSpacing = Float(tickSpacing)
        info.majorEvery = 10
        info.time = Float(reduceMotion ? 0 : clock.truncatingRemainder(dividingBy: 3600))
        switch variant {
        case .stepped: info.count = Int32(max(stops.count, 2))
        case .scrubber: info.count = Int32(Self.maxSamples)
        case .gradient: info.count = Int32(colors.count)
        case .bars: info.count = Int32(barCount)
        case .ruler: info.count = Int32(span > 0 && rulerStep > 0 ? Int(span / rulerStep) : 100)
        default: info.count = 0
        }
        info.selected = Int32(value.rounded())

        encoder.setFragmentBytes(&info, length: MemoryLayout<LUVariantSliderInfo>.stride, index: 1)
        encoder.setFragmentTexture(labels.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(valueText.texture ?? LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: variant == .arc ? 160 : 64)
    }
    #else
    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: variant == .arc ? 160 : 60)
    }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    private var accessibilityText: String {
        if variant == .stepped, stops.indices.contains(Int(value.rounded())) { return stops[Int(value.rounded())] }
        return format(value)
    }

    private func accessibilityStep(_ direction: Double) {
        let amount: Double
        switch variant {
        case .stepped: amount = 1
        default: amount = step ?? (range.upperBound - range.lowerBound) / 20
        }
        setValue(value + amount * direction)
    }

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityValue = accessibilityText
        #else
        setAccessibilityValue(accessibilityText)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenVariantSliderView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        resetToDefault()
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self), time: touch.timestamp)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressMoved(to: touch.location(in: self), time: touch.timestamp)
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }

    public override func accessibilityIncrement() { accessibilityStep(1) }
    public override func accessibilityDecrement() { accessibilityStep(-1) }
}
#else
extension LumenVariantSliderView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        pressBegan(at: convert(event.locationInWindow, from: nil), time: event.timestamp)
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: convert(event.locationInWindow, from: nil), time: event.timestamp)
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded()
    }

    public override func accessibilityPerformIncrement() -> Bool {
        accessibilityStep(1)
        return true
    }

    public override func accessibilityPerformDecrement() -> Bool {
        accessibilityStep(-1)
        return true
    }
}
#endif
