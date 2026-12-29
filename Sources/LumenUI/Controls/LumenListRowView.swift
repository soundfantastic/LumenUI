import Foundation
import Metal
import SwiftUI
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Where a row sits in a grouped section, for its rounded corners and separator.
public enum LumenRowPosition: Sendable {
    /// Full-width row in a plain list: square corners, separator below.
    case plain
    /// The only row of a section.
    case single
    case first
    case middle
    case last

    /// Position of row `index` in a grouped section of `count` rows.
    public static func of(index: Int, count: Int) -> LumenRowPosition {
        if count <= 1 { return .single }
        if index == 0 { return .first }
        if index == count - 1 { return .last }
        return .middle
    }
}

/// Trailing part of a row.
public enum LumenRowAccessory: Equatable, Sendable {
    case none
    case chevron
    case checkmark
    /// Secondary text followed by a chevron, as in Settings.
    case value(String)
    /// A number in an accent capsule.
    case badge(Int)
    /// A small switch; tapping the row flips it.
    case toggle(Bool)
}

/// A swipe action behind a row.
public struct LumenRowAction {
    public var title: String
    public var systemImage: String
    public var isDestructive: Bool
    /// Background; default: `style.clipColor` when destructive, else the accent.
    public var color: SIMD4<Float>?
    public var handler: () -> Void

    public init(_ title: String, systemImage: String, isDestructive: Bool = false,
                color: Color? = nil, handler: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.color = color.map { LumenStyle.rgba($0) }
        self.handler = handler
    }
}

/// A list row drawn by a Metal shader: icon tile, title, subtitle, accessory,
/// a ripple of light from the press point, a selection bar, and swipe
/// actions (swipe left on iOS, two-finger swipe on a Mac trackpad).
///
/// Each row is its own view, so it works inside a SwiftUI `List`,
/// `ScrollView` or `LazyVStack`, or a table view.
public final class LumenListRowView: LumenControlView {

    public var title = "" { didSet { guard title != oldValue else { return }; setNeedsRender(); updateAccessibility() } }
    public var subtitle: String? {
        didSet {
            guard subtitle != oldValue else { return }
            if (oldValue ?? "").isEmpty != (subtitle ?? "").isEmpty {
                invalidateIntrinsicContentSize()
            }
            setNeedsRender()
            updateAccessibility()
        }
    }
    /// SF Symbol drawn white on a colored tile.
    public var systemImage: String? { didSet { guard systemImage != oldValue else { return }; setNeedsRender() } }
    /// Tile color; default: the accent.
    public var iconColor: SIMD4<Float>? { didSet { guard iconColor != oldValue else { return }; setNeedsRender() } }

    public var accessory: LumenRowAccessory = .none {
        didSet {
            guard accessory != oldValue else { return }
            if case .toggle(let on) = accessory, !hasToggleState {
                toggleAmount = on ? 1 : 0
            }
            hasToggleState = { if case .toggle = accessory { return true } else { return false } }()
            setNeedsRender()
            updateAccessibility()
        }
    }

    public var position: LumenRowPosition = .plain { didSet { guard position != oldValue else { return }; setNeedsRender() } }

    public var isSelected = false { didSet { guard isSelected != oldValue else { return }; setNeedsRender(); updateAccessibility() } }

    /// Up to three; the first is outermost and runs on a full swipe.
    public var actions: [LumenRowAction] = [] {
        didSet {
            guard actions.count != oldValue.count
                    || zip(oldValue, actions).contains(where: { old, new in
                        old.title != new.title || old.systemImage != new.systemImage
                            || old.isDestructive != new.isDestructive || old.color != new.color
                    }) else { return }
            if actions.isEmpty { closeSwipe() }
            setNeedsRender()
            updateAccessibility()
        }
    }

    public var onTap: (() -> Void)?
    /// Called with the new state when the row's switch is flipped.
    public var onToggle: ((Bool) -> Void)?

    public var isSwipeOpen: Bool { swipeTarget < -1 }

    public override var isEnabled: Bool {
        didSet { if !isEnabled { closeSwipe() } }
    }

    public override var fragmentFunctionName: String { style.listRowFragment }

    // MARK: Metrics

    static let fontSize: CGFloat = 16
    static let subtitleScale: CGFloat = 0.8
    static let badgeScale: CGFloat = 0.8
    static let leading: CGFloat = 16
    static let tileSize: CGFloat = 30
    static let actionWidth: CGFloat = 74
    static let maxActions = Int(LU_ROW_MAX_ACTIONS)

    private var visibleActions: ArraySlice<LumenRowAction> { actions.prefix(Self.maxActions) }

    /// Metrics are for a 48-point row (60 with a subtitle); everything scales
    /// with the actual height.
    var unit: CGFloat {
        let standard: CGFloat = (subtitle ?? "").isEmpty ? 48 : 60
        return bounds.height > 0 ? max(bounds.height / standard, 0.3) : 1
    }

    private var actionWidth: CGFloat { Self.actionWidth * unit }

    private var textLeft: CGFloat {
        (Self.leading + (systemImage != nil ? Self.tileSize + 12 : 0)) * unit
    }

    // MARK: State

    private var hasToggleState = false
    private var toggleAmount: Float = 0
    private var selectedAmount: Float = 0
    private var swipe: CGFloat = 0
    private var swipeTarget: CGFloat = 0
    private var swipeDragging = false
    private var swipeStart: CGFloat = 0
    private var fullSwipe: CGFloat = 0
    private var fullSwipeTarget: CGFloat = 0
    private var fullSwipeFired = false
    private var fullSwipeFiredAt: CFTimeInterval?
    private var ripplePoint: CGPoint = .zero   // top-down, in the content
    private var ripplePending = false
    private var rippleStart: CFTimeInterval?
    private var rippleAge: Double = -1
    private var pressStart: CGPoint?
    private var lastTime: CFTimeInterval = 0
    private var scrollVelocity: CGFloat = 0
    private var scrollAccumulated: CGFloat = 0

    private let textAtlas = LumenTextAtlas()
    private let iconAtlas = LumenIconAtlas()

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupPlatform()
        updateAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupPlatform()
        updateAccessibility()
    }

    // MARK: Actions

    /// Tests: actions fully revealed, without animation.
    func snapSwipeOpen() {
        swipe = -revealWidth
        swipeTarget = swipe
    }

    public func closeSwipe() {
        swipeTarget = 0
        fullSwipeTarget = 0
        setNeedsRender()
    }

    /// The row's main action: flips the switch, then calls `onTap`.
    public func activate() {
        if case .toggle(let on) = accessory {
            accessory = .toggle(!on)
            onToggle?(!on)
        }
        onTap?()
    }

    private func perform(_ index: Int) {
        guard visibleActions.indices.contains(index) else { return }
        let handler = visibleActions[index].handler
        closeSwipe()
        handler()
    }

    private var revealWidth: CGFloat { actionWidth * CGFloat(visibleActions.count) }

    /// Where a swipe settles when let go.
    func swipeRelease(offset: CGFloat, velocity: CGFloat) -> (target: CGFloat, full: Bool) {
        guard !visibleActions.isEmpty else { return (0, false) }
        if -offset > bounds.width * 0.55 || (velocity < -1400 && -offset > revealWidth) {
            return (-bounds.width, true)
        }
        if -offset > revealWidth * 0.5 || (velocity < -300 && -offset > 12) {
            return (-revealWidth, false)
        }
        return (0, false)
    }

    private func beginSwipe() {
        guard !visibleActions.isEmpty, isEnabled else { return }
        swipeDragging = true
        swipeStart = swipe
        pressedTarget = 0
        rippleStart = nil
        rippleAge = -1
    }

    private func moveSwipe(by translation: CGFloat) {
        guard swipeDragging else { return }
        var offset = swipeStart + translation
        if offset > 0 { offset *= 0.2 }   // resist the wrong way
        swipe = max(offset, -bounds.width)
        swipeTarget = swipe
        fullSwipeTarget = -swipe > bounds.width * 0.55 ? 1 : 0
        setNeedsRender()
    }

    private func endSwipe(velocity: CGFloat) {
        guard swipeDragging else { return }
        swipeDragging = false
        let release = swipeRelease(offset: swipe, velocity: velocity)
        swipeTarget = release.target
        fullSwipeTarget = release.full ? 1 : 0
        fullSwipeFired = !release.full
        setNeedsRender()
    }

    // MARK: Press (top-down view coordinates)

    private func pressBegan(at point: CGPoint) {
        guard isEnabled else { return }
        pressStart = point
        pressedTarget = 1
        ripplePoint = CGPoint(x: point.x - swipe, y: point.y)
        ripplePending = true
        setNeedsRender()
    }

    private func pressMoved(to point: CGPoint) {
        guard let pressStart else { return }
        if hypot(point.x - pressStart.x, point.y - pressStart.y) > 10 {
            pressedTarget = 0
            self.pressStart = nil
        }
    }

    private func pressEnded(at point: CGPoint) {
        pressedTarget = 0
        guard pressStart != nil else { return }
        pressStart = nil
        if isSwipeOpen {
            // A tap on an action runs it; anywhere else closes the actions.
            let fromRight = bounds.width - point.x
            if fromRight < revealWidth {
                perform(Int(fromRight / actionWidth))
            } else {
                closeSwipe()
            }
            return
        }
        activate()
    }

    private func pressCancelled() {
        pressedTarget = 0
        pressStart = nil
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var moving = false

        func approach(_ value: inout Float, _ target: Float, rate: Double) {
            if reduceMotion { value = target; return }
            value += (target - value) * Float(1 - exp(-dt * rate))
            if abs(target - value) < 0.003 { value = target } else { moving = true }
        }
        func approach(_ value: inout CGFloat, _ target: CGFloat, rate: Double) {
            if reduceMotion { value = target; return }
            value += (target - value) * CGFloat(1 - exp(-dt * rate))
            if abs(target - value) < 0.1 { value = target } else { moving = true }
        }

        var toggleTarget: Float = 0
        if case .toggle(let on) = accessory { toggleTarget = on ? 1 : 0 }
        approach(&toggleAmount, toggleTarget, rate: 16)
        approach(&selectedAmount, isSelected ? 1 : 0, rate: 14)

        if !swipeDragging {
            approach(&swipe, swipeTarget, rate: 16)
        }
        approach(&fullSwipe, fullSwipeTarget, rate: 18)

        // Full swipe: once across, run the first action, then come back.
        if fullSwipeTarget == 1 && !swipeDragging && !fullSwipeFired && abs(swipe - swipeTarget) < 2 {
            fullSwipeFired = true
            fullSwipeFiredAt = time
            visibleActions.first?.handler()
        }
        if let firedAt = fullSwipeFiredAt, time - firedAt > 0.25 {
            fullSwipeFiredAt = nil
            closeSwipe()
            moving = true
        }

        if ripplePending {
            ripplePending = false
            rippleStart = reduceMotion ? nil : time
        }
        if let start = rippleStart {
            rippleAge = time - start
            if rippleAge > 1.2 {
                rippleStart = nil
                rippleAge = -1
            } else {
                moving = true
            }
        }

        if !moving { lastTime = 0 }
        return base || moving || swipeDragging
    }

    // MARK: Rendering

    private var valueText: String? {
        if case .value(let text) = accessory { return text }
        return nil
    }

    private var badgeText: String? {
        if case .badge(let count) = accessory { return count > 99 ? "99+" : "\(count)" }
        return nil
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let u = unit
        let texts = [title, subtitle ?? "", valueText ?? "", badgeText ?? ""]
        // Text and icons are rasterized at the scaled size, so they stay sharp.
        textAtlas.update(texts: texts, fontSize: (Self.fontSize * u * 2).rounded() / 2, scale: scale, weight: 0)
        iconAtlas.update(symbols: [systemImage ?? ""] + visibleActions.map(\.systemImage),
                         cellSize: (22 * u).rounded(), scale: scale)

        let halfW = bounds.width * 0.5
        let widths = textAtlas.widths
        func width(_ index: Int) -> CGFloat { index < widths.count ? widths[index] : 0 }
        let pad = textAtlas.padding

        let hasSubtitle = !(subtitle ?? "").isEmpty
        let titleY: CGFloat = hasSubtitle ? 9.5 * u : 0
        let left = textLeft - halfW - pad

        var accessoryX: CGFloat = 0
        var badgeWidth: CGFloat = 0
        var accessoryCode: Float = 0
        switch accessory {
        case .none: accessoryCode = 0
        case .chevron: accessoryCode = 1; accessoryX = halfW - 18 * u
        case .checkmark: accessoryCode = 2; accessoryX = halfW - 22 * u
        case .value: accessoryCode = 3; accessoryX = halfW - 18 * u
        case .badge:
            accessoryCode = 4
            badgeWidth = max(width(3) * Self.badgeScale + 14 * u, 20 * u)
            accessoryX = halfW - 16 * u - badgeWidth * 0.5
        case .toggle: accessoryCode = 5; accessoryX = halfW - 33 * u
        }

        var info = LUListRowInfo()
        let tint = iconColor ?? style.accent
        if systemImage != nil {
            info.iconTile = SIMD4<Float>(Float((Self.leading + Self.tileSize * 0.5) * u - halfW), 0,
                                         Float(Self.tileSize * u), Float(7 * u))
        }
        info.iconColor = tint
        withUnsafeMutableBytes(of: &info.actionColors) { raw in
            let colors = raw.bindMemory(to: SIMD4<Float>.self)
            for (index, action) in visibleActions.enumerated() {
                colors[index] = action.color ?? (action.isDestructive ? style.clipColor : style.accent)
            }
        }
        withUnsafeMutableBytes(of: &info.texts) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            slots[0] = SIMD4<Float>(Float(left), Float(titleY), title.isEmpty ? -1 : 0, 1)
            slots[1] = SIMD4<Float>(Float(left), Float(-10 * u), hasSubtitle ? 1 : -1, 0.6)
            let valueRight = halfW - 30 * u
            slots[2] = SIMD4<Float>(Float(valueRight - width(2) - pad), 0, valueText == nil ? -1 : 2, 0.55)
            slots[3] = SIMD4<Float>(Float(accessoryX - width(3) * Self.badgeScale * 0.5 - pad * Self.badgeScale), 0,
                                    badgeText == nil ? -1 : 3, 1)
        }
        info.textScale = SIMD4<Float>(1, Float(Self.subtitleScale), 1, Float(Self.badgeScale))
        info.ripple = SIMD2<Float>(Float(ripplePoint.x - halfW), Float(bounds.height * 0.5 - ripplePoint.y))
        info.cell = SIMD2<Float>(Float(textAtlas.cellSize.width), Float(textAtlas.cellSize.height))
        info.rippleAge = Float(rippleAge)
        info.swipe = Float(swipe)
        info.actionCount = Float(visibleActions.count)
        info.actionWidth = Float(actionWidth)
        info.unit = Float(u)
        info.fullSwipe = Float(fullSwipe)
        info.accessory = accessoryCode
        info.accessoryX = Float(accessoryX)
        info.toggleOn = toggleAmount
        info.selected = selectedAmount
        switch position {
        case .plain: info.position = 0
        case .single: info.position = 1
        case .first: info.position = 2
        case .middle: info.position = 3
        case .last: info.position = 4
        }
        info.separatorInset = Float(textLeft)
        info.textCells = Float(max(textAtlas.count, 1))
        info.iconCells = Float(max(iconAtlas.cellCount, 1))
        info.badgeWidth = Float(badgeWidth)

        encoder.setFragmentBytes(&info, length: MemoryLayout<LUListRowInfo>.stride, index: 1)
        encoder.setFragmentTexture(textAtlas.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(iconAtlas.texture ?? LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: (subtitle ?? "").isEmpty ? 48 : 60)
    }
    #else
    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: (subtitle ?? "").isEmpty ? 44 : 56)
    }

    /// Top-down, like UIKit, so press points match the drawing.
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    var accessibilityValueText: String? {
        switch accessory {
        case .value(let text): return [subtitle, text].compactMap { $0 }.joined(separator: ", ")
        case .badge(let count): return [subtitle, "\(count)"].compactMap { $0 }.joined(separator: ", ")
        case .toggle(let on): return [subtitle, on ? "On" : "Off"].compactMap { $0 }.joined(separator: ", ")
        default: return subtitle
        }
    }

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityLabel = title
        accessibilityValue = accessibilityValueText
        var traits: UIAccessibilityTraits = .button
        if isSelected || accessory == .checkmark { traits.insert(.selected) }
        accessibilityTraits = traits
        accessibilityCustomActions = visibleActions.enumerated().map { index, action in
            UIAccessibilityCustomAction(name: action.title) { [weak self] _ in
                self?.perform(index)
                return true
            }
        }
        #else
        setAccessibilityLabel(title)
        setAccessibilityValue(accessibilityValueText)
        setAccessibilitySelected(isSelected || accessory == .checkmark)
        setAccessibilityCustomActions(visibleActions.enumerated().map { index, action in
            NSAccessibilityCustomAction(name: action.title) { [weak self] in
                self?.perform(index)
                return true
            }
        })
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenListRowView {

    private func setupPlatform() {
        isAccessibilityElement = true
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:))))
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
    }

    /// Only horizontal drags swipe, so vertical scrolling still works.
    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, pan.view === self else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        guard !actions.isEmpty, isEnabled else { return false }
        let velocity = pan.velocity(in: self)
        return abs(velocity.x) > abs(velocity.y) * 1.2
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began: beginSwipe()
        case .changed: moveSwipe(by: pan.translation(in: self).x)
        case .ended, .cancelled, .failed: endSwipe(velocity: pan.velocity(in: self).x)
        default: break
        }
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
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
        activate()
        return true
    }
}
#else
extension LumenListRowView {

    private func setupPlatform() {}

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }
    public override func mouseExited(with event: NSEvent) { hoverTarget = 0 }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        pressBegan(at: convert(event.locationInWindow, from: nil))
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: convert(event.locationInWindow, from: nil))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded(at: convert(event.locationInWindow, from: nil))
    }

    /// Two-finger horizontal swipes reveal the actions; everything else
    /// scrolls the list as usual.
    public override func scrollWheel(with event: NSEvent) {
        let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        guard !actions.isEmpty, isEnabled, event.hasPreciseScrollingDeltas,
              swipeDragging || (horizontal && event.phase == .began) else {
            if !event.momentumPhase.isEmpty && swipeDragging { return }
            super.scrollWheel(with: event)
            return
        }
        switch event.phase {
        case .began:
            beginSwipe()
            scrollVelocity = 0
            swipeStart = swipe
            moveSwipe(by: 0)
            scrollAccumulated = 0
        case .changed:
            scrollAccumulated += event.scrollingDeltaX
            scrollVelocity = event.scrollingDeltaX * 60
            moveSwipe(by: scrollAccumulated)
        case .ended, .cancelled:
            endSwipe(velocity: scrollVelocity)
        default:
            break
        }
    }

    public override func accessibilityRole() -> NSAccessibility.Role? { .button }
    public override func isAccessibilityElement() -> Bool { true }

    public override func accessibilityPerformPress() -> Bool {
        activate()
        return true
    }
}
#endif
