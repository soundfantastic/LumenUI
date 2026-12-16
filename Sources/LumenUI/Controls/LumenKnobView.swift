import Foundation
import Metal
import CoreText
import CoreGraphics
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Rotary knob rendered by `lumen_knob_fragment`.
/// Vertical drag changes the value, double-tap / double-click resets it.
/// Optional `steps` snap the value to detents; optional `labels` are drawn around it.
/// Labels are rasterized once with Core Text into a mask texture and
/// composited, tinted and glowed by the shader.
/// Usable directly from UIKit / AppKit, or through `LumenKnob` in SwiftUI.
public final class LumenKnobView: LumenControlView {

    public var range: ClosedRange<Double> = 0...1 {
        didSet {
            value = quantize(value)
            if case .values = labels { rebuildLabels() }
            setNeedsRender()
        }
    }

    public var value: Double = 0 {
        didSet {
            value = quantize(value)
            if value != oldValue { setNeedsRender() }
        }
    }

    /// Number of detent positions (2 or more). nil = continuous.
    public var steps: Int? {
        didSet {
            guard steps != oldValue else { return }
            value = quantize(value)
            if case .values = labels { rebuildLabels() }
            setNeedsRender()
        }
    }

    /// Labels drawn around the knob (at most 32).
    public var labels: LumenKnobLabels = .none {
        didSet { if labels != oldValue { rebuildLabels() } }
    }

    public var labelFontSize: CGFloat = 11 {
        didSet { if labelFontSize != oldValue { rebuildLabels() } }
    }

    public var defaultValue: Double?

    /// Points of vertical drag for a full sweep of the range.
    public var sensitivity: Double = 200

    public var label: String = "Knob" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onValueChange: ((Double) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false
    private var dragStartValue: Double = 0
    private var rawValue: Double = 0

    // Label text, measured once per text / font change.
    private static let maxLabels = 32
    private let labelGap: CGFloat = 4
    private var labelTexts: [String] = []
    private var labelLines: [CTLine] = []
    private var labelAscents: [CGFloat] = []
    private var labelSizes: [CGSize] = []
    private var labelVersion = 0

    // Mask texture, rebuilt when size, scale or labels change.
    private struct MaskKey: Equatable {
        let pixelWidth: Int
        let pixelHeight: Int
        let version: Int
    }
    private var maskKey: MaskKey?
    private var labelMask: MTLTexture?
    private var labelRects: [CGRect] = []

    private static let emptyMask: MTLTexture? = {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                  width: 1, height: 1,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor) else {
            return nil
        }
        var zero: UInt8 = 0
        texture.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 1)
        return texture
    }()

    public override var fragmentFunctionName: String { style.knobFragment }

    public override func normalizedValue() -> Float {
        guard span > 0 else { return 0 }
        return Float((value - range.lowerBound) / span)
    }

    public override var tickCount: Int {
        if let stepCount { return stepCount }
        return labelSizes.count >= 2 ? labelSizes.count : 0
    }

    public override var controlRadius: CGFloat {
        let outer = min(bounds.width, bounds.height) * 0.5
        guard !labelSizes.isEmpty else { return outer }
        var extra: CGFloat = 0
        for (index, size) in labelSizes.enumerated() {
            let angle = labelAngle(index, count: labelSizes.count)
            extra = max(extra, labelGap + 2 * support(size, angle))
        }
        return max(outer - extra, outer * 0.35)
    }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Value handling

    private var span: Double { range.upperBound - range.lowerBound }

    private var stepCount: Int? {
        guard let steps, steps >= 2 else { return nil }
        return steps
    }

    private var stepSize: Double {
        if let stepCount { return span / Double(stepCount - 1) }
        return span / 20
    }

    private func clamp(_ v: Double) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }

    private func quantize(_ v: Double) -> Double {
        let clamped = clamp(v)
        guard let stepCount, span > 0 else { return clamped }
        let last = Double(stepCount - 1)
        let t = ((clamped - range.lowerBound) / span * last).rounded() / last
        return range.lowerBound + t * span
    }

    private func setValueFromUser(_ newValue: Double) {
        let old = value
        value = newValue
        if value != old { onValueChange?(value) }
    }

    /// Continuous input accumulates in `rawValue`, the visible value snaps.
    private func moveRaw(by delta: Double) {
        if quantize(rawValue) != value { rawValue = value }
        rawValue = clamp(rawValue + delta)
        setValueFromUser(rawValue)
    }

    private func beginTracking() {
        guard !isTracking else { return }
        isTracking = true
        dragStartValue = value
        rawValue = value
        pressedTarget = 1
        onEditingChanged?(true)
    }

    private func endTracking() {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0
        onEditingChanged?(false)
    }

    private func resetToDefault() {
        guard let defaultValue else { return }
        setValueFromUser(defaultValue)
    }

    private func step(_ direction: Double) {
        setValueFromUser(value + direction * stepSize)
    }

    private func isInsideKnob(_ point: CGPoint) -> Bool {
        let radius = min(bounds.width, bounds.height) * 0.5
        return hypot(point.x - bounds.midX, point.y - bounds.midY) <= radius
    }

    // MARK: Labels

    private func resolvedLabelTexts() -> [String] {
        switch labels {
        case .none:
            return []
        case .custom(let texts):
            return Array(texts.prefix(Self.maxLabels))
        case .values(let count, let format):
            let n = min(max(count ?? stepCount ?? 5, 2), Self.maxLabels)
            return (0..<n).map { index in
                let v = range.lowerBound + span * Double(index) / Double(n - 1)
                return String(format: format, v)
            }
        }
    }

    private static func labelFont(size: CGFloat) -> CTFont {
        #if canImport(UIKit)
        return UIFont.systemFont(ofSize: size, weight: .medium) as CTFont
        #else
        return NSFont.systemFont(ofSize: size, weight: .medium) as CTFont
        #endif
    }

    private func rebuildLabels() {
        labelTexts = resolvedLabelTexts()
        labelLines = []
        labelAscents = []
        labelSizes = []

        let font = Self.labelFont(size: labelFontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]

        for text in labelTexts {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            labelLines.append(line)
            labelAscents.append(ascent)
            labelSizes.append(CGSize(width: ceil(width) + 2, height: ceil(ascent + descent) + 2))
        }

        labelVersion += 1
        setNeedsRender()
    }

    /// Angle of label `index` over the sweep, 0 = up, clockwise.
    private func labelAngle(_ index: Int, count: Int) -> CGFloat {
        let sweep = 0.75 * CGFloat.pi
        guard count > 1 else { return 0 }
        return -sweep + 2 * sweep * CGFloat(index) / CGFloat(count - 1)
    }

    /// Half-extent of a box of `size` in direction `angle`.
    private func support(_ size: CGSize, _ angle: CGFloat) -> CGFloat {
        abs(size.width * 0.5 * sin(angle)) + abs(size.height * 0.5 * cos(angle))
    }

    /// Label rects in points, top-left origin, snapped to pixels.
    private func computeLabelRects(scale: CGFloat) -> [CGRect] {
        let radius = controlRadius
        return labelSizes.enumerated().map { index, size in
            let angle = labelAngle(index, count: labelSizes.count)
            let distance = radius + labelGap + support(size, angle)
            let cx = bounds.width * 0.5 + sin(angle) * distance
            let cy = bounds.height * 0.5 - cos(angle) * distance
            let x = ((cx - size.width * 0.5) * scale).rounded() / scale
            let y = ((cy - size.height * 0.5) * scale).rounded() / scale
            return CGRect(x: x, y: y, width: size.width, height: size.height)
        }
    }

    private func updateLabelMaskIfNeeded() {
        guard !labelLines.isEmpty, bounds.width > 0, bounds.height > 0 else {
            labelMask = nil
            labelRects = []
            maskKey = nil
            return
        }

        let drawableSize = metalLayer.drawableSize
        let pixelWidth = max(Int(drawableSize.width.rounded()), 1)
        let pixelHeight = max(Int(drawableSize.height.rounded()), 1)
        let key = MaskKey(pixelWidth: pixelWidth, pixelHeight: pixelHeight, version: labelVersion)
        if key == maskKey, labelMask != nil { return }
        maskKey = key

        let scaleX = CGFloat(pixelWidth) / bounds.width
        let scaleY = CGFloat(pixelHeight) / bounds.height
        labelRects = computeLabelRects(scale: scaleX)

        var pixels = [UInt8](repeating: 0, count: pixelWidth * pixelHeight)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress,
                                          width: pixelWidth,
                                          height: pixelHeight,
                                          bitsPerComponent: 8,
                                          bytesPerRow: pixelWidth,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
                return false
            }
            context.setAllowsAntialiasing(true)
            context.setShouldAntialias(true)
            context.setAllowsFontSmoothing(false)
            context.setShouldSmoothFonts(false)
            context.scaleBy(x: scaleX, y: scaleY)
            context.textMatrix = .identity

            for (index, line) in labelLines.enumerated() {
                let rect = labelRects[index]
                let baselineY = bounds.height - (rect.minY + 1) - labelAscents[index]
                context.textPosition = CGPoint(x: rect.minX + 1, y: baselineY)
                CTLineDraw(line, context)
            }
            return true
        }
        guard drawn else { return }

        if labelMask == nil || labelMask?.width != pixelWidth || labelMask?.height != pixelHeight {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                      width: pixelWidth,
                                                                      height: pixelHeight,
                                                                      mipmapped: false)
            descriptor.usage = .shaderRead
            labelMask = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        }
        labelMask?.replace(region: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight),
                           mipmapLevel: 0,
                           withBytes: pixels,
                           bytesPerRow: pixelWidth)
    }

    private var activeLabelIndex: Int? {
        guard stepCount != nil, labelTexts.count >= 2, span > 0 else { return nil }
        let t = (value - range.lowerBound) / span
        return Int((t * Double(labelTexts.count - 1)).rounded())
    }

    private var currentLabelText: String? {
        guard let index = activeLabelIndex, labelTexts.indices.contains(index) else { return nil }
        return labelTexts[index]
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        updateLabelMaskIfNeeded()

        var idle = style.labelColor
        idle.w *= 0.6
        var info = LULabelInfo(idleColor: idle,
                               activeColor: style.accent,
                               count: Int32(labelRects.count),
                               active: Int32(activeLabelIndex ?? -1))
        encoder.setFragmentBytes(&info, length: MemoryLayout<LULabelInfo>.stride, index: 1)

        var rects = labelRects.map {
            SIMD4<Float>(Float($0.minX), Float($0.minY), Float($0.width), Float($0.height))
        }
        if rects.isEmpty { rects = [SIMD4<Float>(repeating: 0)] }
        encoder.setFragmentBytes(rects, length: MemoryLayout<SIMD4<Float>>.stride * rects.count, index: 2)

        encoder.setFragmentTexture(labelMask ?? Self.emptyMask, index: 0)
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))

        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = label
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard isEnabled else { return }
        switch gesture.state {
        case .began:
            beginTracking()
        case .changed:
            let dy = -Double(gesture.translation(in: self).y)
            setValueFromUser(dragStartValue + dy / sensitivity * span)
        default:
            endTracking()
        }
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard isEnabled else { return }
        resetToDefault()
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if isEnabled { pressedTarget = 1 }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        if !isTracking { pressedTarget = 0 }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        if !isTracking { pressedTarget = 0 }
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        isInsideKnob(point)
    }

    public override var accessibilityValue: String? {
        get { currentLabelText ?? "\(Int((normalizedValue() * 100).rounded()))%" }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityIncrement() { step(1) }
    public override func accessibilityDecrement() { step(-1) }

    // MARK: - AppKit

    #else
    private var lastDragPoint: CGPoint = .zero
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return isInsideKnob(local) ? self : nil
    }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        lastDragPoint = convert(event.locationInWindow, from: nil)
        beginTracking()
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isTracking else { return }
        let point = convert(event.locationInWindow, from: nil)
        var dy = Double(point.y - lastDragPoint.y)
        if isFlipped { dy = -dy }
        lastDragPoint = point
        let fine = event.modifierFlags.contains(.shift) ? 0.2 : 1.0
        moveRaw(by: dy / sensitivity * span * fine)
    }

    public override func mouseUp(with event: NSEvent) {
        endTracking()
    }

    public override func scrollWheel(with event: NSEvent) {
        guard isEnabled else { return }
        if stepCount != nil && !event.hasPreciseScrollingDeltas {
            if event.scrollingDeltaY != 0 { step(event.scrollingDeltaY > 0 ? 1 : -1) }
            return
        }
        let factor = event.hasPreciseScrollingDeltas ? 0.002 : 0.02
        moveRaw(by: Double(event.scrollingDeltaY) * span * factor)
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }
    public override func mouseExited(with event: NSEvent) { hoverTarget = 0 }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .slider }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValue() -> Any? { NSNumber(value: value) }
    public override func accessibilityValueDescription() -> String? { currentLabelText }
    public override func accessibilityMinValue() -> Any? { NSNumber(value: range.lowerBound) }
    public override func accessibilityMaxValue() -> Any? { NSNumber(value: range.upperBound) }

    public override func accessibilityPerformIncrement() -> Bool {
        step(1)
        return true
    }

    public override func accessibilityPerformDecrement() -> Bool {
        step(-1)
        return true
    }
    #endif
}
