import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Segmented control rendered by `lumen_segmented_fragment`.
/// The selection pill's two edges move on separate springs: the leading
/// edge is stiff, the trailing edge soft, so the pill stretches toward the
/// new segment, thins while stretched and wobbles into place.
/// Tap a segment, or slide across them and the pill follows your finger.
/// Usable directly from UIKit / AppKit, or through `LumenSegmentedPicker` in SwiftUI.
public final class LumenSegmentedView: LumenControlView {

    public var titles: [String] = [] {
        didSet {
            guard titles != oldValue else { return }
            selectedIndex = min(max(selectedIndex, 0), max(titles.count - 1, 0))
            snapPill()
            setNeedsRender()
            updateAccessibility()
        }
    }

    public var selectedIndex: Int = 0 {
        didSet {
            selectedIndex = min(max(selectedIndex, 0), max(titles.count - 1, 0))
            guard selectedIndex != oldValue else { return }
            movingRight = selectedIndex > oldValue
            if reduceMotion || window == nil { snapPill() }
            setNeedsRender()
            updateAccessibility()
        }
    }

    public var label: String = "Picker" {
        didSet { updateAccessibility() }
    }

    public var onSelectionChange: ((Int) -> Void)?

    public private(set) var isTracking = false

    // Pill edges in segment units (0...count) and their velocities.
    private var leftEdge: Double = 0
    private var rightEdge: Double = 1
    private var leftVelocity: Double = 0
    private var rightVelocity: Double = 0
    private var movingRight = true
    private var hoverIndex: Int? {
        didSet { if hoverIndex != oldValue { setNeedsRender() } }
    }
    private var lastTime: CFTimeInterval = 0
    private let textMask = LumenTextMask()

    private let inset: CGFloat = 3

    public override var fragmentFunctionName: String { style.segmentedFragment }

    // MARK: Init

    override func dragHold(at start: CGPoint) -> DragHold { .horizontal }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Geometry

    private var count: Int { max(titles.count, 1) }

    private var segmentWidth: CGFloat {
        max(bounds.width - 2 * inset, 1) / CGFloat(count)
    }

    /// Segment index under a point in view coordinates.
    private func index(atX x: CGFloat) -> Int {
        let position = (x - inset) / segmentWidth
        return min(max(Int(floor(position)), 0), count - 1)
    }

    private func snapPill() {
        leftEdge = Double(selectedIndex)
        rightEdge = Double(selectedIndex + 1)
        leftVelocity = 0
        rightVelocity = 0
    }

    private func setSelectionFromUser(_ index: Int) {
        guard index != selectedIndex else { return }
        selectedIndex = index
        onSelectionChange?(selectedIndex)
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.05)
        lastTime = time

        let leftTarget = Double(selectedIndex)
        let rightTarget = Double(selectedIndex + 1)

        if reduceMotion {
            snapPill()
        } else {
            // Leading edge: stiff and slightly bouncy. Trailing edge: softer.
            let lead = (stiffness: 520.0, damping: 25.0)
            let trail = (stiffness: 190.0, damping: 21.0)
            let leftSpring = movingRight ? trail : lead
            let rightSpring = movingRight ? lead : trail

            // Small steps keep the stiff spring stable at low frame rates.
            let steps = 4
            let h = dt / Double(steps)
            for _ in 0..<steps {
                leftVelocity += ((leftTarget - leftEdge) * leftSpring.stiffness - leftVelocity * leftSpring.damping) * h
                rightVelocity += ((rightTarget - rightEdge) * rightSpring.stiffness - rightVelocity * rightSpring.damping) * h
                leftEdge += leftVelocity * h
                rightEdge += rightVelocity * h
            }
        }

        let settled = abs(leftTarget - leftEdge) < 0.0005 && abs(rightTarget - rightEdge) < 0.0005
            && abs(leftVelocity) < 0.002 && abs(rightVelocity) < 0.002
        if settled {
            snapPill()
            lastTime = 0
            return base
        }
        return true
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let width = bounds.width
        let height = bounds.height
        let segment = segmentWidth

        // Titles, centered in their segments (canvas: origin bottom-left, y up)
        let centers = (0..<titles.count).map { CGPoint(x: inset + (CGFloat($0) + 0.5) * segment, y: height * 0.5) }
        let fontSize = min(max(height * 0.34, 10), 15)
        textMask.update(texts: titles, centers: centers, canvasSize: bounds.size, fontSize: fontSize, scale: scale)

        // Pill: thinner while stretched. The springs may overshoot past the
        // ends of the track; the drawn edges stop at the walls (the shader
        // also clips to the track), while the squash still follows the springs.
        let left = -width * 0.5 + inset
        let maxEdge = Double(count)
        let drawnLeft = min(max(leftEdge, 0), maxEdge)
        let drawnRight = min(max(rightEdge, drawnLeft), maxEdge)
        let x0 = left + CGFloat(drawnLeft) * segment
        let x1 = left + CGFloat(drawnRight) * segment
        let stretch = Double(rightEdge - leftEdge) - 1
        let baseHalfHeight = max(height * 0.5 - 1 - inset, 1)
        let squash = min(max(1 - 0.32 * stretch, 0.7), 1)
        let pillHalfHeight = baseHalfHeight * CGFloat(squash)

        let accent = style.accent
        let luminance = 0.2126 * accent.x + 0.7152 * accent.y + 0.0722 * accent.z
        let ink = luminance > 0.55 ? SIMD4<Float>(0.08, 0.07, 0.05, 1) : SIMD4<Float>(1, 1, 1, 1)

        let hasText = textMask.texture != nil
        var info = LUSegmentedInfo(
            textRect: textMask.centeredRect,
            pill: SIMD4<Float>(Float(x0), Float(x1), Float(pillHalfHeight), 0),
            inkColor: ink,
            textColor: style.labelColor,
            segmentCount: Int32(count),
            hoverIndex: Int32(isTracking ? -1 : (hoverIndex ?? -1)),
            segmentWidth: Float(segment),
            inset: Float(inset),
            hasText: hasText ? 1 : 0,
            padding: (0, 0, 0)
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUSegmentedInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasText ? textMask.texture : LumenTextMask.empty, index: 0)
    }

    // MARK: Accessibility

    private func step(_ direction: Int) {
        setSelectionFromUser(min(max(selectedIndex + direction, 0), count - 1))
    }

    private var selectedTitle: String {
        titles.indices.contains(selectedIndex) ? titles[selectedIndex] : ""
    }

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityLabel = label
        #endif
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = label
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            hoverTarget = 1
            hoverIndex = index(atX: gesture.location(in: self).x)
        default:
            hoverTarget = 0
            hoverIndex = nil
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard isEnabled, let touch = touches.first else { return }
        isTracking = true
        pressedTarget = 1
        setSelectionFromUser(index(atX: touch.location(in: self).x))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard isTracking, let touch = touches.first else { return }
        setSelectionFromUser(index(atX: touch.location(in: self).x))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        isTracking = false
        pressedTarget = 0
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        isTracking = false
        pressedTarget = 0
    }

    public override var accessibilityValue: String? {
        get { "\(selectedTitle), \(selectedIndex + 1) of \(titles.count)" }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityIncrement() { step(1) }
    public override func accessibilityDecrement() { step(-1) }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isTracking = true
        pressedTarget = 1
        setSelectionFromUser(index(atX: convert(event.locationInWindow, from: nil).x))
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isTracking else { return }
        setSelectionFromUser(index(atX: convert(event.locationInWindow, from: nil).x))
    }

    public override func mouseUp(with event: NSEvent) {
        isTracking = false
        pressedTarget = 0
    }

    public override func mouseMoved(with event: NSEvent) {
        hoverIndex = index(atX: convert(event.locationInWindow, from: nil).x)
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }

    public override func mouseExited(with event: NSEvent) {
        hoverTarget = 0
        hoverIndex = nil
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .slider }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValue() -> Any? { NSNumber(value: selectedIndex) }
    public override func accessibilityValueDescription() -> String? {
        "\(selectedTitle), \(selectedIndex + 1) of \(titles.count)"
    }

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
