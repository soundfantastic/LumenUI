import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// One tab: a title and an SF Symbol.
public typealias LumenTabItem = LumenRadialItem

/// Gooey tab bar rendered by `lumen_tab_bar_fragment`.
///
/// The bar and the selection bubble are one liquid shape. The bubble's
/// head and tail follow the selection on separate springs (stiff head,
/// soft tail), so switching tabs stretches the bubble, lifts it and lets
/// it drip across before it lands with a small wobble. The selected icon
/// rides inside the bubble. Up to 8 tabs; titles optional.
///
/// The view needs some height above the bar for the bubble (about 40% of
/// the bar's height); the bar sits at the bottom.
/// Usable directly from UIKit / AppKit, or through `LumenTabBar` in SwiftUI.
public final class LumenTabBarView: LumenControlView {

    public var items: [LumenTabItem] = [] {
        didSet {
            if items.count > 8 { items = Array(items.prefix(8)) }
            selectedIndex = min(max(selectedIndex, 0), max(items.count - 1, 0))
            snapBubble()
            setNeedsRender()
        }
    }

    public var selectedIndex: Int = 0 {
        didSet {
            selectedIndex = min(max(selectedIndex, 0), max(items.count - 1, 0))
            guard selectedIndex != oldValue else { return }
            headIcon = 0
            if reduceMotion || window == nil { snapBubble() }
            setNeedsRender()
        }
    }

    public var showsTitles = true {
        didSet { if showsTitles != oldValue { setNeedsRender() } }
    }

    public var label: String = "Tabs"

    public var onSelectionChange: ((Int) -> Void)?

    private var headX: Double = 0.5        // tab units: index + 0.5
    private var tailX: Double = 0.5
    private var headVelocity: Double = 0
    private var tailVelocity: Double = 0
    private var headIcon: Double = 1
    private var hoverIndex: Int? {
        didSet { if hoverIndex != oldValue { setNeedsRender() } }
    }
    private var touchIndex: Int?
    private var lastTime: CFTimeInterval = 0
    private let atlas = LumenIconAtlas()
    private let titleMask = LumenTextMask()

    public override var fragmentFunctionName: String { style.tabBarFragment }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupInteraction()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupInteraction()
    }

    // MARK: Geometry (points, centered, y up)

    private var count: Int { max(items.count, 1) }
    private let margin: CGFloat = 6

    private var barHeight: CGFloat {
        min(max(bounds.height * 0.6, 36), 70)
    }

    private var barCenterY: CGFloat { -bounds.height * 0.5 + margin + barHeight * 0.5 }
    private var barHalfWidth: CGFloat { max(bounds.width * 0.5 - margin, 1) }
    private var tabWidth: CGFloat { barHalfWidth * 2 / CGFloat(count) }
    private var bubbleRadius: CGFloat { min(barHeight * 0.42, tabWidth * 0.42) }
    private var bubbleRestY: CGFloat { barCenterY + barHeight * 0.5 + bubbleRadius * 0.12 }

    private func tabIndex(atX x: CGFloat) -> Int {
        let position = (x - (bounds.width * 0.5 - barHalfWidth)) / tabWidth
        return min(max(Int(floor(position)), 0), count - 1)
    }

    private func snapBubble() {
        headX = Double(selectedIndex) + 0.5
        tailX = headX
        headVelocity = 0
        tailVelocity = 0
        headIcon = 1
    }

    private func setSelectionFromUser(_ index: Int) {
        guard index != selectedIndex else { return }
        selectedIndex = index
        onSelectionChange?(index)
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.05)
        lastTime = time
        let target = Double(selectedIndex) + 0.5

        if reduceMotion {
            snapBubble()
        } else {
            let steps = 4
            let h = dt / Double(steps)
            for _ in 0..<steps {
                headVelocity += ((target - headX) * 230 - headVelocity * 19) * h
                tailVelocity += ((target - tailX) * 95 - tailVelocity * 17) * h
                headX += headVelocity * h
                tailX += tailVelocity * h
            }
            headIcon += (1 - headIcon) * (1 - exp(-dt * 9))
        }

        let settled = abs(target - headX) < 0.0005 && abs(target - tailX) < 0.0005
            && abs(headVelocity) < 0.002 && abs(tailVelocity) < 0.002 && headIcon > 0.998
        if settled {
            snapBubble()
            lastTime = 0
            return base
        }
        return true
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let barH = barHeight
        let barY = barCenterY
        let left = -barHalfWidth
        let tab = tabWidth
        let rb = bubbleRadius
        let restY = bubbleRestY

        // Separation of head and tail drives the lift and the drip
        let separation = min(abs(headX - tailX), 1.5)
        let lift = min(separation * 1.1, 1)
        let headPoint = CGPoint(x: left + CGFloat(headX) * tab, y: restY + CGFloat(lift) * rb * 0.9)
        let tailPoint = CGPoint(x: left + CGFloat(tailX) * tab, y: restY)
        let tailRadius = rb * CGFloat(1 - 0.55 * min(separation, 1))

        let titlesOn = showsTitles && barH >= 44
        let iconSize = min(barH * (titlesOn ? 0.4 : 0.48), tab * 0.6)
        let iconY = barY + (titlesOn ? barH * 0.12 : 0)

        atlas.update(symbols: items.map(\.systemImage), cellSize: iconSize * 1.05, scale: scale)

        if titlesOn {
            let fontSize = min(max(barH * 0.17, 9), 12)
            let titleY = bounds.height * 0.5 + barY - barH * 0.27
            let centers = (0..<items.count).map {
                CGPoint(x: bounds.width * 0.5 + left + (CGFloat($0) + 0.5) * tab, y: titleY)
            }
            titleMask.update(texts: items.map(\.title), centers: centers, canvasSize: bounds.size,
                             fontSize: fontSize, scale: scale)
        }

        let hasIcons = atlas.texture != nil
        let hasText = titlesOn && titleMask.texture != nil
        var info = LUTabBarInfo(
            bar: SIMD4<Float>(0, Float(barY), Float(barHalfWidth), Float(barH * 0.5)),
            head: SIMD4<Float>(Float(headPoint.x), Float(headPoint.y), Float(rb), 0),
            tail: SIMD4<Float>(Float(tailPoint.x), Float(tailPoint.y), Float(tailRadius), 0),
            textRect: titleMask.centeredRect,
            count: Int32(items.count),
            selected: Int32(selectedIndex),
            tabWidth: Float(tab),
            goo: Float(rb * 0.75),
            atlasCells: Float(max(atlas.cellCount, 1)),
            hasIcons: hasIcons ? 1 : 0,
            hasText: hasText ? 1 : 0,
            iconSize: Float(iconSize),
            iconY: Float(iconY),
            headIcon: Float(headIcon),
            hoverIndex: Float(hoverIndex ?? -1),
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUTabBarInfo>.stride, index: 1)
        encoder.setFragmentTexture(atlas.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(hasText ? titleMask.texture : LumenTextMask.empty, index: 1)
    }

    /// Touchable area: the bar and the bubble above it.
    private func isInsideBar(yUp: CGFloat) -> Bool {
        let top = bounds.height * 0.5 + bubbleRestY + bubbleRadius
        return yUp <= top
    }

    private func tabRect(_ index: Int, yDown: Bool) -> CGRect {
        let x = bounds.width * 0.5 - barHalfWidth + CGFloat(index) * tabWidth
        let bottomUp = margin
        let rect = CGRect(x: x, y: bottomUp, width: tabWidth, height: barHeight)
        return yDown ? CGRect(x: x, y: bounds.height - bottomUp - barHeight, width: tabWidth, height: barHeight) : rect
    }

    // MARK: - UIKit

    #if canImport(UIKit)
    private final class TabElement: UIAccessibilityElement {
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
        accessibilityTraits = .tabBar
    }

    public override var accessibilityElements: [Any]? {
        get {
            items.indices.map { index in
                let element = TabElement(accessibilityContainer: self)
                element.accessibilityLabel = items[index].title
                element.accessibilityTraits = index == selectedIndex ? [.button, .selected] : .button
                element.accessibilityValue = "Tab \(index + 1) of \(items.count)"
                element.accessibilityFrameInContainerSpace = tabRect(index, yDown: true)
                element.onActivate = { [weak self] in self?.setSelectionFromUser(index) }
                return element
            }
        }
        set { super.accessibilityElements = newValue }
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            hoverTarget = 1
            hoverIndex = tabIndex(atX: gesture.location(in: self).x)
        default:
            hoverTarget = 0
            hoverIndex = nil
        }
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) && isInsideBar(yUp: bounds.height - point.y)
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard isEnabled, let touch = touches.first else { return }
        touchIndex = tabIndex(atX: touch.location(in: self).x)
        pressedTarget = 1
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        pressedTarget = 0
        guard let touch = touches.first, let start = touchIndex else { return }
        touchIndex = nil
        let point = touch.location(in: self)
        if bounds.insetBy(dx: -20, dy: -20).contains(point) && tabIndex(atX: point.x) == start {
            setSelectionFromUser(start)
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        touchIndex = nil
        pressedTarget = 0
    }

    // MARK: - AppKit

    #else
    private final class TabElement: NSAccessibilityElement {
        var onActivate: () -> Void = {}
        override func accessibilityPerformPress() -> Bool {
            onActivate()
            return true
        }
    }

    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    private func yUp(_ point: CGPoint) -> CGFloat {
        isFlipped ? bounds.height - point.y : point.y
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local), isInsideBar(yUp: yUp(local)) else { return nil }
        return self
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        touchIndex = tabIndex(atX: convert(event.locationInWindow, from: nil).x)
        pressedTarget = 1
    }

    public override func mouseUp(with event: NSEvent) {
        pressedTarget = 0
        guard let start = touchIndex else { return }
        touchIndex = nil
        let point = convert(event.locationInWindow, from: nil)
        if tabIndex(atX: point.x) == start { setSelectionFromUser(start) }
    }

    public override func mouseMoved(with event: NSEvent) {
        hoverIndex = tabIndex(atX: convert(event.locationInWindow, from: nil).x)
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
    public override func accessibilityRole() -> NSAccessibility.Role? { .tabGroup }
    public override func accessibilityLabel() -> String? { label }

    public override func accessibilityChildren() -> [Any]? {
        items.indices.map { index -> TabElement in
            let element = TabElement()
            element.setAccessibilityRole(.radioButton)
            element.setAccessibilityLabel(items[index].title)
            element.setAccessibilityValue(NSNumber(value: index == selectedIndex ? 1 : 0))
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(tabRect(index, yDown: isFlipped))
            element.onActivate = { [weak self] in self?.setSelectionFromUser(index) }
            return element
        }
    }
    #endif
}
