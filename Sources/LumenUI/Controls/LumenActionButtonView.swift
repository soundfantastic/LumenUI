import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A floating action button drawn by a Metal shader. Tapping it turns its
/// plus into a cross and pops a few action buttons out along an arc, joined
/// to it by a gooey bridge while they leave. On hover (or a long press on
/// touch screens) the closed button stretches into a pill with its label.
///
/// Give the view room for the open arc: the button sits at the bottom
/// (centre, leading or trailing corner) and the actions fan out above it.
public final class LumenActionButtonView: LumenControlView {

    public enum Anchor: Sendable {
        case bottom, bottomLeading, bottomTrailing
    }

    /// Up to six actions.
    public var items: [LumenRadialItem] = [] {
        didSet {
            if items.count > Self.maxItems { items = Array(items.prefix(Self.maxItems)) }
            resetItemState()
            setNeedsRender()
        }
    }

    /// The button's own label, shown in the pill on hover; also its accessibility name.
    public var title: String = "" { didSet { setNeedsRender(); updateAccessibility() } }

    public var anchor: Anchor = .bottom { didSet { setNeedsRender() } }

    /// Called with the chosen action's index; the button closes afterwards.
    public var onSelect: ((Int) -> Void)?
    public var onOpenChange: ((Bool) -> Void)?

    public private(set) var isOpen = false

    public override var fragmentFunctionName: String { style.actionButtonFragment }

    static let maxItems = Int(LU_ACTION_MAX)

    private var itemOpen: [Double] = []
    private var itemVelocity: [Double] = []
    private var itemHighlight: [Double] = []
    private var openAmount: Double = 0
    private var labelAmount: Double = 0
    private var hubPress: Double = 0
    private var hoveringHub = false
    private var hoverIndex = -1
    private var pressedIndex = -1      // -1 none, items, items.count = hub
    private var longPressTimer: Double?
    private var showsLabelFromLongPress = false
    private var clock: Double = 0
    private var lastTime: CFTimeInterval = 0
    private let icons = LumenIconAtlas()
    private let labelMask = LumenTextMask()

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labelMask.weight = 0.3
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labelMask.weight = 0.3
        setupPlatform()
    }

    private func resetItemState() {
        itemOpen = Array(repeating: isOpen ? 1 : 0, count: items.count)
        itemVelocity = Array(repeating: 0, count: items.count)
        itemHighlight = Array(repeating: 0, count: items.count)
    }

    // MARK: Opening

    public func open() {
        guard !isOpen, !items.isEmpty, isEnabled else { return }
        isOpen = true
        showsLabelFromLongPress = false
        onOpenChange?(true)
        updateAccessibility()
        setNeedsRender()
    }

    public func close() {
        guard isOpen else { return }
        isOpen = false
        hoverIndex = -1
        onOpenChange?(false)
        updateAccessibility()
        setNeedsRender()
    }

    public func toggle() { isOpen ? close() : open() }

    // MARK: Geometry (top-down view coordinates)

    var hubRadius: CGFloat { min(max(min(bounds.width, bounds.height) * 0.14, 18), 30) }
    var itemRadius: CGFloat { hubRadius * 0.74 }

    var hubCenter: CGPoint {
        let inset = hubRadius + 6
        switch anchor {
        case .bottom: return CGPoint(x: bounds.midX, y: bounds.maxY - inset)
        case .bottomLeading: return CGPoint(x: bounds.minX + inset, y: bounds.maxY - inset)
        case .bottomTrailing: return CGPoint(x: bounds.maxX - inset, y: bounds.maxY - inset)
        }
    }

    /// Where item `index` sits when fully open (top-down).
    func itemCenter(_ index: Int) -> CGPoint {
        let count = items.count
        let middle: Double
        switch anchor {
        case .bottom: middle = .pi / 2
        case .bottomLeading: middle = .pi / 4
        case .bottomTrailing: middle = .pi * 3 / 4
        }
        let spread = min(Double(count - 1) * 0.62, anchor == .bottom ? 2.4 : 1.45)
        let angle = count > 1 ? middle - spread / 2 + spread * Double(index) / Double(count - 1) : middle
        let distance = Double(hubRadius + itemRadius) + 26
        let hub = hubCenter
        // Angles are measured with y up; the view is top-down.
        return CGPoint(x: hub.x + CGFloat(cos(angle) * distance), y: hub.y - CGFloat(sin(angle) * distance))
    }

    /// What lies under a point: an item index, items.count for the hub, or nil.
    func hitTarget(at point: CGPoint) -> Int? {
        if isOpen {
            for index in items.indices {
                let c = itemCenter(index)
                if hypot(point.x - c.x, point.y - c.y) <= itemRadius + 6 { return index }
            }
        }
        let hub = hubCenter
        return hypot(point.x - hub.x, point.y - hub.y) <= hubRadius + 6 ? items.count : nil
    }

    // MARK: Interaction (top-down)

    private func pressBegan(at point: CGPoint) {
        guard isEnabled else { return }
        guard let target = hitTarget(at: point) else {
            close()
            return
        }
        pressedIndex = target
        if target == items.count { longPressTimer = 0 }
        pressedTarget = 1
        setNeedsRender()
    }

    private func pressMoved(to point: CGPoint) {
        guard pressedIndex >= 0 else { return }
        if isOpen {
            let target = hitTarget(at: point)
            hoverIndex = target.flatMap { $0 < items.count ? $0 : nil } ?? -1
        }
        setNeedsRender()
    }

    private func pressEnded(at point: CGPoint) {
        let pressed = pressedIndex
        pressedIndex = -1
        pressedTarget = 0
        longPressTimer = nil
        defer { setNeedsRender() }
        if showsLabelFromLongPress {
            showsLabelFromLongPress = false
            return
        }
        guard pressed >= 0, isEnabled else { return }
        let released = hitTarget(at: point)
        if pressed == items.count, released == items.count {
            toggle()
        } else if isOpen, let released, released < items.count {
            onSelect?(released)
            close()
        }
    }

    private func pressCancelled() {
        pressedIndex = -1
        pressedTarget = 0
        longPressTimer = nil
        showsLabelFromLongPress = false
        setNeedsRender()
    }

    private func pointerHover(at point: CGPoint?) {
        guard let point else {
            hoveringHub = false
            hoverTarget = 0
            hoverIndex = -1
            setNeedsRender()
            return
        }
        let target = hitTarget(at: point)
        hoveringHub = target == items.count
        hoverTarget = hoveringHub ? 1 : 0
        hoverIndex = isOpen ? (target.flatMap { $0 < items.count ? $0 : nil } ?? -1) : -1
        setNeedsRender()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        clock += dt
        var busy = false

        if let timer = longPressTimer {
            let next = timer + dt
            longPressTimer = next
            if next > 0.45 && !isOpen && !title.isEmpty {
                showsLabelFromLongPress = true
                longPressTimer = nil
            }
            busy = true
        }

        let openTarget: Double = isOpen ? 1 : 0
        openAmount += (openTarget - openAmount) * (1 - exp(-dt * 14))
        if abs(openTarget - openAmount) < 0.002 { openAmount = openTarget } else { busy = true }

        if itemOpen.count != items.count { resetItemState() }
        for index in items.indices {
            // Staggered: each item leaves a little after the one before, and
            // they come back in the opposite order.
            let follow: Double
            if isOpen {
                follow = openAmount > Double(index) * 0.1 ? 1 : 0
            } else {
                follow = openAmount < 1 - Double(items.count - 1 - index) * 0.1 ? 0 : 1
            }
            if reduceMotion {
                itemOpen[index] = openTarget
                itemVelocity[index] = 0
            } else {
                let acceleration = (follow - itemOpen[index]) * 300 - itemVelocity[index] * 17
                itemVelocity[index] += acceleration * dt
                itemOpen[index] = max(0, itemOpen[index] + itemVelocity[index] * dt)
            }
            if abs(follow - itemOpen[index]) < 0.002 && abs(itemVelocity[index]) < 0.01 {
                itemOpen[index] = follow
                itemVelocity[index] = 0
            } else {
                busy = true
            }
            let highlightTarget: Double = (index == hoverIndex || index == pressedIndex) ? 1 : 0
            itemHighlight[index] += (highlightTarget - itemHighlight[index]) * (1 - exp(-dt * 18))
            if abs(highlightTarget - itemHighlight[index]) < 0.003 {
                itemHighlight[index] = highlightTarget
            } else {
                busy = true
            }
        }

        let labelTarget: Double = !isOpen && !title.isEmpty && (hoveringHub || showsLabelFromLongPress) ? 1 : 0
        labelAmount += (labelTarget - labelAmount) * (1 - exp(-dt * (reduceMotion ? 60 : 12)))
        if abs(labelTarget - labelAmount) < 0.002 { labelAmount = labelTarget } else { busy = true }

        let pressTarget: Double = pressedIndex == items.count ? 1 : 0
        hubPress += (pressTarget - hubPress) * (1 - exp(-dt * 24))
        if abs(pressTarget - hubPress) < 0.003 { hubPress = pressTarget } else { busy = true }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let iconSize = itemRadius * 0.95
        icons.update(symbols: items.map(\.systemImage), cellSize: iconSize, scale: scale)
        let fontSize = min(max(hubRadius * 0.55, 11), 16)
        labelMask.update(text: title, fontSize: fontSize, scale: scale)

        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        func centered(_ point: CGPoint) -> SIMD2<Float> {
            SIMD2<Float>(Float(point.x - halfW), Float(halfH - point.y))
        }

        let hub = centered(hubCenter)
        let side: Float = anchor == .bottomTrailing ? -1 : 1
        let labelWidth = Float(labelMask.size.width + 14) * Float(labelAmount)

        var info = LUActionButtonInfo()
        withUnsafeMutableBytes(of: &info.items) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for index in 0..<Self.maxItems {
                guard index < items.count, index < itemOpen.count else {
                    slots[index] = .zero
                    continue
                }
                let open = itemOpen[index]
                let target = centered(itemCenter(index))
                let position = hub + (target - hub) * Float(open)
                slots[index] = SIMD4<Float>(position.x, position.y, Float(min(open, 1.2)), Float(itemHighlight[index]))
            }
        }
        var labelRect = labelMask.centeredRect
        // In the stretched part of the pill, just past the plus.
        let labelCenterX = hub.x + side * (Float(hubRadius) * 0.55 + labelWidth * 0.5 + 2)
        labelRect.x = labelCenterX - labelRect.z * 0.5
        labelRect.y += hub.y
        info.labelRect = labelRect
        info.hub = hub
        info.hubRadius = Float(hubRadius)
        info.itemRadius = Float(itemRadius)
        info.open = Float(openAmount)
        info.labelWidth = labelWidth
        info.labelSide = side
        info.hasLabel = labelMask.texture != nil && !title.isEmpty ? 1 : 0
        info.iconSize = Float(iconSize)
        info.iconCells = Float(max(icons.cellCount, 1))
        info.count = Int32(items.count)
        info.pressedIndex = Int32(pressedIndex)
        info.hubPress = Float(hubPress)
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUActionButtonInfo>.stride, index: 1)
        encoder.setFragmentTexture(icons.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(labelMask.texture ?? LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 240, height: 200) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 240, height: 200) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    private func updateAccessibility() {
        let name = title.isEmpty ? "Actions" : title
        #if canImport(UIKit)
        accessibilityLabel = name
        accessibilityValue = isOpen ? "Open" : nil
        #else
        setAccessibilityLabel(name)
        setAccessibilityValue(isOpen ? "Open" : nil)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenActionButtonView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityTraits = .button
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        updateAccessibility()
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: pointerHover(at: recognizer.location(in: self))
        default: pointerHover(at: nil)
        }
    }

    /// Only the hub and, while open, the actions take touches; the rest of
    /// the view lets them through, unless the menu is open (a tap outside closes it).
    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        isOpen || hitTarget(at: point) != nil
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressMoved(to: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressEnded(at: touch.location(in: self))
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressCancelled()
    }

    public override func accessibilityActivate() -> Bool {
        toggle()
        return true
    }

    public override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            items.enumerated().map { index, item in
                UIAccessibilityCustomAction(name: item.title) { [weak self] _ in
                    self?.onSelect?(index)
                    self?.close()
                    return true
                }
            }
        }
        set {}
    }
}
#else
extension LumenActionButtonView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateAccessibility()
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Clicks only land on the hub and, while open, the actions (or anywhere while open, to close).
    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview else { return nil }
        let local = convert(point, from: superview)
        guard bounds.contains(local), isOpen || hitTarget(at: local) != nil else { return nil }
        return self
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    public override func mouseMoved(with event: NSEvent) {
        pointerHover(at: convert(event.locationInWindow, from: nil))
    }

    public override func mouseExited(with event: NSEvent) {
        pointerHover(at: nil)
    }

    public override func mouseDown(with event: NSEvent) {
        pressBegan(at: convert(event.locationInWindow, from: nil))
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: convert(event.locationInWindow, from: nil))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded(at: convert(event.locationInWindow, from: nil))
    }

    public override func accessibilityPerformPress() -> Bool {
        toggle()
        return true
    }
}
#endif
