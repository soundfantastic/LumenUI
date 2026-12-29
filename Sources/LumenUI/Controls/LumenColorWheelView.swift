import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Color picker rendered by `lumen_color_wheel_fragment`: a hue / saturation
/// disc computed per pixel, a brightness arc around it, and a magnifier above
/// the thumb while dragging on the disc (on by default on touch screens).
/// Usable directly from UIKit / AppKit, or through `LumenColorWheel` in SwiftUI.
public final class LumenColorWheelView: LumenControlView {

    public var selection = LumenHSB(hue: 0.08, saturation: 0.8, brightness: 1) {
        didSet {
            selection.hue = selection.hue - floor(selection.hue)
            selection.saturation = min(max(selection.saturation, 0), 1)
            selection.brightness = min(max(selection.brightness, 0), 1)
            if selection != oldValue { setNeedsRender() }
        }
    }

    public var defaultSelection: LumenHSB?

    #if canImport(UIKit)
    public var showsLoupe = true
    #else
    public var showsLoupe = false
    #endif

    public var label: String = "Color" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    public var onSelectionChange: ((LumenHSB) -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public private(set) var isTracking = false

    private enum Part { case disc, ring }
    private var dragging: Part?
    private var discPressed: Double = 0
    private var ringPressed: Double = 0
    private var loupe: Double = 0
    private var lastTime: CFTimeInterval = 0

    private let sweep = 0.75 * Double.pi

    public override var fragmentFunctionName: String { style.colorWheelFragment }

    // MARK: Init

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Geometry (points, centered, y up)

    private var outerRadius: CGFloat { min(bounds.width, bounds.height) * 0.5 - 2 }
    private var ringWidth: CGFloat { max(outerRadius * 0.1, 6) }
    private var ringOuter: CGFloat { outerRadius - ringWidth * 0.3 }
    private var ringInner: CGFloat { ringOuter - ringWidth }
    private var discRadius: CGFloat { max(ringInner - max(outerRadius * 0.07, 6), 4) }

    private func setSelectionFromUser(_ newValue: LumenHSB) {
        let old = selection
        selection = newValue
        if selection != old { onSelectionChange?(selection) }
    }

    // MARK: Interaction

    private func pressBegan(at p: CGPoint) {
        guard isEnabled else { return }
        let distance = hypot(p.x, p.y)
        let boundary = (discRadius + ringInner) * 0.5
        dragging = distance <= boundary ? .disc : .ring
        isTracking = true
        pressedTarget = 1
        onEditingChanged?(true)
        pressMoved(to: p)
    }

    private func pressMoved(to p: CGPoint) {
        guard let dragging else { return }
        var next = selection
        switch dragging {
        case .disc:
            let angle = atan2(Double(p.y), Double(p.x))
            next.hue = angle / (2 * .pi) - floor(angle / (2 * .pi))
            next.saturation = min(Double(hypot(p.x, p.y) / discRadius), 1)
        case .ring:
            let angle = atan2(Double(p.x), Double(p.y))
            next.brightness = min(max((angle + sweep) / (2 * sweep), 0), 1)
        }
        setSelectionFromUser(next)
        setNeedsRender()
    }

    private func pressEnded() {
        guard isTracking else { return }
        isTracking = false
        dragging = nil
        pressedTarget = 0
        onEditingChanged?(false)
        setNeedsRender()
    }

    private func resetToDefault() {
        guard isEnabled, let defaultSelection else { return }
        setSelectionFromUser(defaultSelection)
    }

    private func adjust(_ keyPath: WritableKeyPath<LumenHSB, Double>, by delta: Double) {
        var next = selection
        if keyPath == \LumenHSB.hue {
            next.hue = (next.hue + delta + 1).truncatingRemainder(dividingBy: 1)
        } else {
            next[keyPath: keyPath] = min(max(next[keyPath: keyPath] + delta, 0), 1)
        }
        setSelectionFromUser(next)
    }

    private var accessibilityDescription: String {
        "Hue \(Int((selection.hue * 360).rounded())) degrees, "
        + "saturation \(Int((selection.saturation * 100).rounded()))%, "
        + "brightness \(Int((selection.brightness * 100).rounded()))%"
    }

    private var adjustments: [(String, WritableKeyPath<LumenHSB, Double>, Double)] {
        [("hue", \.hue, 1.0 / 36), ("saturation", \.saturation, 0.05), ("brightness", \.brightness, 0.05)]
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        let discTarget: Double = dragging == .disc ? 1 : 0
        let ringTarget: Double = dragging == .ring ? 1 : 0
        let loupeTarget: Double = dragging == .disc && showsLoupe ? 1 : 0

        let k = reduceMotion ? 1 : 1 - exp(-dt * 16)
        discPressed += (discTarget - discPressed) * k
        ringPressed += (ringTarget - ringPressed) * k
        loupe += (loupeTarget - loupe) * k

        let moving = abs(discTarget - discPressed) + abs(ringTarget - ringPressed) + abs(loupeTarget - loupe) > 0.003
        if !moving {
            discPressed = discTarget
            ringPressed = ringTarget
            loupe = loupeTarget
            lastTime = 0
        }
        return base || moving
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        var info = LUColorWheelInfo(
            selectedColor: selection.rgba,
            hue: Float(selection.hue),
            saturation: Float(selection.saturation),
            brightness: Float(selection.brightness),
            discRadius: Float(discRadius),
            ringInner: Float(ringInner),
            ringOuter: Float(ringOuter),
            discPressed: Float(discPressed),
            ringPressed: Float(ringPressed),
            loupe: Float(loupe),
            padding: (0, 0, 0)
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUColorWheelInfo>.stride, index: 1)
    }

    private func centered(_ point: CGPoint, yDown: Bool) -> CGPoint {
        let y = yDown ? bounds.height - point.y : point.y
        return CGPoint(x: point.x - bounds.width * 0.5, y: y - bounds.height * 0.5)
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = label
        accessibilityCustomActions = adjustments.flatMap { name, keyPath, step in
            [UIAccessibilityCustomAction(name: "Increase \(name)") { [weak self] _ in
                self?.adjust(keyPath, by: step)
                return true
             },
             UIAccessibilityCustomAction(name: "Decrease \(name)") { [weak self] _ in
                self?.adjust(keyPath, by: -step)
                return true
             }]
        }
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        if touch.tapCount == 2 {
            resetToDefault()
            return
        }
        pressBegan(at: centered(touch.location(in: self), yDown: true))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        pressMoved(to: centered(touch.location(in: self), yDown: true))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        pressEnded()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        pressEnded()
    }

    public override var accessibilityValue: String? {
        get { accessibilityDescription }
        set { super.accessibilityValue = newValue }
    }

    public override func accessibilityIncrement() { adjust(\.hue, by: 1.0 / 36) }
    public override func accessibilityDecrement() { adjust(\.hue, by: -1.0 / 36) }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            resetToDefault()
            return
        }
        pressBegan(at: centered(convert(event.locationInWindow, from: nil), yDown: isFlipped))
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: centered(convert(event.locationInWindow, from: nil), yDown: isFlipped))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded()
    }

    public override func scrollWheel(with event: NSEvent) {
        guard isEnabled else { return }
        let factor = event.hasPreciseScrollingDeltas ? 0.002 : 0.02
        adjust(\.brightness, by: Double(event.scrollingDeltaY) * factor)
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
    public override func accessibilityRole() -> NSAccessibility.Role? { .colorWell }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValueDescription() -> String? { accessibilityDescription }

    public override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        adjustments.flatMap { name, keyPath, step in
            [NSAccessibilityCustomAction(name: "Increase \(name)") { [weak self] in
                self?.adjust(keyPath, by: step)
                return true
             },
             NSAccessibilityCustomAction(name: "Decrease \(name)") { [weak self] in
                self?.adjust(keyPath, by: -step)
                return true
             }]
        }
    }
    #endif
}
