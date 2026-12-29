import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// One option of a radial menu.
public struct LumenRadialItem: Equatable, Sendable {
    public var title: String
    /// SF Symbol name.
    public var systemImage: String

    public init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }
}

/// Radial menu rendered by `lumen_radial_menu_fragment`.
///
/// Press and hold the center button: up to 8 petals bloom around it,
/// joined by liquid stems. Slide toward a petal and release to pick it.
/// A quick tap opens the menu instead; then tap a petal, or anywhere
/// else to close. Petals fill a full circle by default, or an arc
/// (`startAngle`, `sweep`). While closed, only the center button takes
/// touches, so the rest of the view never blocks the UI underneath.
/// Usable directly from UIKit / AppKit, or through `LumenRadialMenu` in SwiftUI.
public final class LumenRadialMenuView: LumenControlView {

    public var items: [LumenRadialItem] = [] {
        didSet {
            if items.count > 8 { items = Array(items.prefix(8)) }
            highlights = [Double](repeating: 0, count: items.count)
            setNeedsRender()
        }
    }

    /// Direction of the first petal, radians (0 = right, pi/2 = up).
    public var startAngle: Double = .pi / 2 {
        didSet { setNeedsRender() }
    }

    /// Angle covered by the petals, radians. Full circle by default
    /// (clockwise); for an arc, petals sit at both ends. Negative = clockwise.
    public var sweep: Double = -2 * .pi {
        didSet { setNeedsRender() }
    }

    /// Distance from the center to the petals. nil = as far as the view allows.
    public var radius: CGFloat? {
        didSet { setNeedsRender() }
    }

    public var label: String = "Menu"

    public var onSelect: ((Int) -> Void)?
    public var onOpenChange: ((Bool) -> Void)?

    public private(set) var isOpen = false

    private enum Mode { case holding, tapped }

    private var mode: Mode = .holding
    private var openAmount: Double = 0
    private var highlights: [Double] = []
    private var highlighted: Int? {
        didSet { if highlighted != oldValue { setNeedsRender() } }
    }
    private var selected: Int?
    private var flash: Double = 0
    private var touchStart: CGPoint = .zero
    private var movedFar = false
    private var trackingTouch = false
    private var lastTime: CFTimeInterval = 0
    private let atlas = LumenIconAtlas()

    public override var fragmentFunctionName: String { style.radialMenuFragment }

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

    private var centerRadius: CGFloat {
        min(max(min(bounds.width, bounds.height) * 0.11, 16), 30)
    }

    private var petalRadius: CGFloat { centerRadius * 0.82 }

    private var petalDistance: CGFloat {
        let available = min(bounds.width, bounds.height) * 0.5 - petalRadius * 1.15 - 8
        return max(radius ?? available, centerRadius + petalRadius)
    }

    private func angle(of index: Int) -> Double {
        let n = max(items.count, 1)
        if abs(sweep) >= 2 * .pi - 0.001 {
            return startAngle + sweep * Double(index) / Double(n)
        }
        return n == 1 ? startAngle : startAngle + sweep * Double(index) / Double(n - 1)
    }

    /// Petal under a point (by direction), or nil near the center.
    private func petal(at p: CGPoint) -> Int? {
        guard !items.isEmpty, hypot(p.x, p.y) > centerRadius * 1.1 else { return nil }
        let a = atan2(Double(p.y), Double(p.x))
        var best: Int?
        var bestDiff = Double.pi
        for index in items.indices {
            var diff = abs(a - angle(of: index)).truncatingRemainder(dividingBy: 2 * .pi)
            if diff > .pi { diff = 2 * .pi - diff }
            if diff < bestDiff {
                bestDiff = diff
                best = index
            }
        }
        // For arcs, ignore directions well outside the fan.
        let spacing = abs(sweep) / Double(max(items.count - (abs(sweep) >= 2 * .pi - 0.001 ? 0 : 1), 1))
        return bestDiff <= max(spacing * 0.75, 0.35) ? best : nil
    }

    // MARK: State

    private func setOpen(_ open: Bool) {
        guard open != isOpen else { return }
        isOpen = open
        if !open { highlighted = nil }
        onOpenChange?(open)
        setNeedsRender()
        updateAccessibility()
    }

    private func select(_ index: Int) {
        selected = index
        flash = 1
        onSelect?(index)
        setNeedsRender()
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.14)) { [weak self] in
            self?.setOpen(false)
        }
    }

    // MARK: Interaction

    private func pressBegan(at p: CGPoint) {
        guard isEnabled else { return }
        trackingTouch = true
        touchStart = p
        movedFar = false
        let onCenter = hypot(p.x, p.y) <= centerRadius * 1.3

        if !isOpen {
            guard onCenter else { trackingTouch = false; return }
            mode = .holding
            pressedTarget = 1
            setOpen(true)
        } else {
            mode = .tapped
            pressedTarget = onCenter ? 1 : 0
            highlighted = petal(at: p)
        }
    }

    private func pressMoved(to p: CGPoint) {
        guard trackingTouch, isOpen else { return }
        if hypot(p.x - touchStart.x, p.y - touchStart.y) > 10 { movedFar = true }
        highlighted = petal(at: p)
    }

    private func pressEnded(at p: CGPoint) {
        guard trackingTouch else { return }
        trackingTouch = false
        pressedTarget = 0
        let target = petal(at: p)

        switch mode {
        case .holding:
            if let target, movedFar {
                select(target)
            } else if movedFar {
                setOpen(false)
            } else {
                mode = .tapped        // quick tap: stay open, tap a petal next
            }
        case .tapped:
            if let target { select(target) } else { setOpen(false) }
        }
    }

    private func pressCancelled() {
        trackingTouch = false
        pressedTarget = 0
        setOpen(false)
    }

    // MARK: Animation

    private static func easeOutBack(_ x: Double) -> Double {
        let c1 = 1.70158
        let c3 = c1 + 1
        let t = x - 1
        return 1 + c3 * t * t * t + c1 * t * t
    }

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        let k = reduceMotion ? 1 : 1 - exp(-dt * 11)
        let target: Double = isOpen ? 1 : 0
        openAmount += (target - openAmount) * k

        var busy = abs(target - openAmount) > 0.002
        if !busy { openAmount = target }

        for index in highlights.indices {
            let goal: Double = index == highlighted ? 1 : 0
            highlights[index] += (goal - highlights[index]) * (reduceMotion ? 1 : 1 - exp(-dt * 18))
            if abs(goal - highlights[index]) > 0.002 { busy = true } else { highlights[index] = goal }
        }

        if flash > 0 {
            flash = max(0, flash - dt * 3)
            busy = true
        }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let rc = centerRadius
        let pr = petalRadius
        let distance = petalDistance
        let n = items.count

        atlas.update(symbols: items.map(\.systemImage), cellSize: pr * 1.16, scale: scale)

        var petals = [SIMD4<Float>](repeating: SIMD4<Float>(0, 0, 0, 0), count: 8)
        for index in 0..<n {
            // Staggered bloom with a little overshoot
            let stagger = 0.35 / Double(max(n, 1))
            let local = min(max((openAmount - Double(index) * stagger) / (1 - stagger * Double(max(n - 1, 0))), 0), 1)
            let progress = reduceMotion ? local : Self.easeOutBack(local)
            let a = angle(of: index)
            let d = Double(distance) * progress
            let highlight = index < highlights.count ? highlights[index] : 0
            let r = Double(pr) * min(local * 1.4, 1) * (1 + 0.14 * highlight)
            petals[index] = SIMD4<Float>(Float(cos(a) * d), Float(sin(a) * d), Float(r), Float(highlight))
        }

        var info = LURadialMenuInfo(
            petals: (petals[0], petals[1], petals[2], petals[3], petals[4], petals[5], petals[6], petals[7]),
            count: Int32(n),
            open: Float(openAmount),
            centerRadius: Float(rc),
            centerPressed: Float(pressed),
            goo: Float(rc * 0.7),
            atlasCells: Float(max(atlas.cellCount, 1)),
            flash: Float(flash),
            hasIcons: atlas.texture != nil ? 1 : 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LURadialMenuInfo>.stride, index: 1)
        encoder.setFragmentTexture(atlas.texture ?? LumenTextMask.empty, index: 0)
    }

    private func centered(_ point: CGPoint, yDown: Bool) -> CGPoint {
        let y = yDown ? bounds.height - point.y : point.y
        return CGPoint(x: point.x - bounds.width * 0.5, y: y - bounds.height * 0.5)
    }

    /// Petal frame in view coordinates, for accessibility.
    private func petalRect(_ index: Int, yDown: Bool) -> CGRect {
        let a = angle(of: index)
        let d = Double(petalDistance)
        let x = bounds.midX + CGFloat(cos(a) * d)
        let yUp = bounds.height * 0.5 + CGFloat(sin(a) * d)
        let y = yDown ? bounds.height - yUp : yUp
        let r = max(petalRadius, 22)
        return CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
    }

    private func centerRect(yDown: Bool) -> CGRect {
        let r = max(centerRadius, 22)
        return CGRect(x: bounds.midX - r, y: bounds.midY - r, width: 2 * r, height: 2 * r)
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private final class ActionElement: UIAccessibilityElement {
        var onActivate: () -> Void = {}
        override func accessibilityActivate() -> Bool {
            onActivate()
            return true
        }
    }

    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = false
    }

    private func updateAccessibility() {
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    public override var accessibilityElements: [Any]? {
        get {
            let center = ActionElement(accessibilityContainer: self)
            center.accessibilityLabel = isOpen ? "Close \(label)" : label
            center.accessibilityTraits = .button
            center.accessibilityFrameInContainerSpace = centerRect(yDown: true)
            center.onActivate = { [weak self] in
                guard let self else { return }
                self.mode = .tapped
                self.setOpen(!self.isOpen)
            }
            guard isOpen else { return [center] }

            let petals: [ActionElement] = items.indices.map { index in
                let element = ActionElement(accessibilityContainer: self)
                element.accessibilityLabel = items[index].title
                element.accessibilityTraits = .button
                element.accessibilityFrameInContainerSpace = petalRect(index, yDown: true)
                element.onActivate = { [weak self] in self?.select(index) }
                return element
            }
            return petals + [center]
        }
        set { super.accessibilityElements = newValue }
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        let p = centered(gesture.location(in: self), yDown: true)
        switch gesture.state {
        case .began, .changed:
            hoverTarget = hypot(p.x, p.y) <= centerRadius * 1.3 ? 1 : 0
            if isOpen && !trackingTouch { highlighted = petal(at: p) }
        default:
            hoverTarget = 0
        }
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if isOpen { return bounds.contains(point) }
        let p = centered(point, yDown: true)
        return hypot(p.x, p.y) <= centerRadius * 1.3
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        pressBegan(at: centered(touch.location(in: self), yDown: true))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        pressMoved(to: centered(touch.location(in: self), yDown: true))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        pressEnded(at: centered(touch.location(in: self), yDown: true))
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        pressCancelled()
    }

    // MARK: - AppKit

    #else
    private final class ActionElement: NSAccessibilityElement {
        var onActivate: () -> Void = {}
        override func accessibilityPerformPress() -> Bool {
            onActivate()
            return true
        }
    }

    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    private func updateAccessibility() {
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }

    private func point(_ event: NSEvent) -> CGPoint {
        centered(convert(event.locationInWindow, from: nil), yDown: isFlipped)
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        if isOpen { return self }
        let p = centered(local, yDown: isFlipped)
        return hypot(p.x, p.y) <= centerRadius * 1.3 ? self : nil
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        pressBegan(at: point(event))
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: point(event))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded(at: point(event))
    }

    public override func mouseMoved(with event: NSEvent) {
        let p = point(event)
        hoverTarget = hypot(p.x, p.y) <= centerRadius * 1.3 ? 1 : 0
        if isOpen && !trackingTouch { highlighted = petal(at: p) }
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

    public override func mouseExited(with event: NSEvent) {
        hoverTarget = 0
        if !trackingTouch { highlighted = nil }
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { isOpen ? .group : .menuButton }
    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityPerformPress() -> Bool {
        mode = .tapped
        setOpen(!isOpen)
        return true
    }

    public override func accessibilityChildren() -> [Any]? {
        guard isOpen else { return nil }
        return items.indices.map { index -> ActionElement in
            let element = ActionElement()
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(items[index].title)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(petalRect(index, yDown: isFlipped))
            element.onActivate = { [weak self] in self?.select(index) }
            return element
        }
    }
    #endif
}
