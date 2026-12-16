import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Shader-rendered button with six variants, each in its own shader file:
///
/// - `.ripple`: ripples from the touch point; `phase` shows loading dots and a done checkmark.
/// - `.aurora`: colored light orbits the border.
/// - `.jelly`: squashes on press and springs back.
/// - `.holdToConfirm`: fills while held, fires `action` when full.
/// - `.burst`: icon toggle (heart or star) that pops and bursts when turned on.
/// - `.keycap`: physical key with travel and a latching LED.
///
/// Usable directly from UIKit / AppKit, or through `LumenButton`, `LumenHoldButton`,
/// `LumenIconToggle` and `LumenKeycap` in SwiftUI.
public final class LumenButtonView: LumenControlView {

    public enum Variant: String {
        case ripple
        case aurora
        case jelly
        case holdToConfirm = "hold"
        case burst
        case keycap
    }

    public enum Icon {
        case heart
        case star
    }

    /// Ripple button states.
    public enum Phase {
        case idle
        case loading
        case done
    }

    public var variant: Variant = .ripple {
        didSet { if variant != oldValue { setNeedsRender() } }
    }

    public var title: String = "" {
        didSet {
            if title != oldValue { setNeedsRender() }
            #if canImport(UIKit)
            accessibilityLabel = accessibilityTitle ?? title
            #endif
        }
    }

    /// Shown briefly after a hold-to-confirm completes.
    public var confirmedTitle = "Done"

    public var icon: Icon = .heart {
        didSet { if icon != oldValue { setNeedsRender() } }
    }

    /// Ripple variant: set `.loading` while work runs, then `.done`.
    public var phase: Phase = .idle {
        didSet {
            guard phase != oldValue else { return }
            phaseTime = 0
            setNeedsRender()
        }
    }

    /// `.done` returns to `.idle` after `doneDuration` seconds.
    public var autoResetDone = true
    public var doneDuration: Double = 1.5

    /// Burst and keycap state.
    public var isOn = false {
        didSet { if isOn != oldValue { setNeedsRender() } }
    }

    /// Keycap: latch on / off (true) or act as a momentary button (false).
    public var isLatching = true

    public var holdDuration: Double = 1.2

    /// nil = variant default (pill for ripple and jelly).
    public var cornerRadius: CGFloat? {
        didSet { if cornerRadius != oldValue { setNeedsRender() } }
    }

    /// Accessibility name, needed for icon buttons.
    public var accessibilityTitle: String? {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = accessibilityTitle ?? title
            #endif
        }
    }

    /// Tap (ripple, aurora, jelly, momentary keycap) or confirmation (hold).
    public var action: (() -> Void)?
    /// Burst and latching keycap.
    public var onToggle: ((Bool) -> Void)?
    /// Called when the button changes `phase` itself (done -> idle).
    public var onPhaseChange: ((Phase) -> Void)?

    public private(set) var isTracking = false

    private var pressInside = false
    private var ripples: [SIMD4<Float>] = []
    private var phaseTime: Double = 0
    private var squash = SIMD2<Double>(1, 1)
    private var squashVelocity = SIMD2<Double>(0, 0)
    private var holdProgress: Double = 0
    private var holding = false
    private var confirmedTime: Double?
    private var burstTime: Double = -1
    private var pop: Double = 0
    private var onAmount: Double = 0
    private var clock: Double = 0
    private var lastTime: CFTimeInterval = 0
    private let textMask = LumenTextMask()

    public override var fragmentFunctionName: String {
        "\(style.buttonFragmentPrefix)_\(variant.rawValue)_fragment"
    }

    private var isToggle: Bool {
        variant == .burst || (variant == .keycap && isLatching)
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

    // MARK: Interaction

    /// `point` in points, centered, y up.
    private func pressBegan(at point: CGPoint) {
        guard isEnabled else { return }
        isTracking = true
        pressInside = true
        pressedTarget = 1

        switch variant {
        case .ripple:
            if phase == .idle { addRipple(at: point) }
        case .holdToConfirm:
            if confirmedTime == nil { holding = true }
        default:
            break
        }
        setNeedsRender()
    }

    private func pressMoved(inside: Bool) {
        guard isTracking else { return }
        pressInside = inside
        pressedTarget = inside ? 1 : 0
        if variant == .holdToConfirm { holding = inside && confirmedTime == nil }
        setNeedsRender()
    }

    private func pressEnded(inside: Bool) {
        guard isTracking else { return }
        isTracking = false
        pressedTarget = 0
        holding = false
        setNeedsRender()
        guard inside, isEnabled else { return }

        switch variant {
        case .ripple:
            if phase == .idle { action?() }
        case .aurora, .jelly:
            action?()
        case .holdToConfirm:
            break
        case .burst:
            toggle()
        case .keycap:
            if isLatching { toggle() } else { action?() }
        }
    }

    private func pressCancelled() {
        isTracking = false
        pressedTarget = 0
        holding = false
        setNeedsRender()
    }

    private func toggle() {
        isOn.toggle()
        if variant == .burst {
            pop = 1
            burstTime = isOn && !reduceMotion ? 0 : -1
        }
        onToggle?(isOn)
        setNeedsRender()
    }

    private func addRipple(at point: CGPoint) {
        guard !reduceMotion else { return }
        ripples.append(SIMD4<Float>(Float(point.x), Float(point.y), 0, 0))
        if ripples.count > 4 { ripples.removeFirst(ripples.count - 4) }
    }

    private func confirm() {
        confirmedTime = 0
        holding = false
        holdProgress = 1
        action?()
        setNeedsRender()
    }

    /// Accessibility / keyboard activation.
    private func activate() {
        guard isEnabled else { return }
        switch variant {
        case .ripple:
            if phase == .idle { action?() }
        case .aurora, .jelly:
            action?()
        case .holdToConfirm:
            if confirmedTime == nil { confirm() }
        case .burst:
            toggle()
        case .keycap:
            if isLatching { toggle() } else { action?() }
        }
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        clock += dt
        var busy = false

        if !ripples.isEmpty {
            for index in ripples.indices { ripples[index].z += Float(dt) }
            ripples.removeAll { $0.z > 0.7 }
            busy = busy || !ripples.isEmpty
        }

        phaseTime += dt
        if variant == .ripple {
            if phase == .loading || phaseTime < 0.6 { busy = true }
            if phase == .done && autoResetDone {
                if phaseTime >= doneDuration {
                    phase = .idle
                    onPhaseChange?(.idle)
                } else {
                    busy = true
                }
            }
        }

        if variant == .jelly {
            let target = isTracking && pressInside ? SIMD2<Double>(1.1, 0.84) : SIMD2<Double>(1, 1)
            if reduceMotion {
                squash = target
                squashVelocity = .zero
            } else {
                let acceleration = (target - squash) * 320 - squashVelocity * 14
                squashVelocity += acceleration * dt
                squash += squashVelocity * dt
            }
            let offset = target - squash
            let settled = abs(offset.x) + abs(offset.y) < 0.001
                && abs(squashVelocity.x) + abs(squashVelocity.y) < 0.01
            if settled {
                squash = target
                squashVelocity = .zero
            } else {
                busy = true
            }
        }

        if variant == .holdToConfirm {
            if let elapsed = confirmedTime {
                confirmedTime = elapsed + dt
                if elapsed + dt > 1.2 {
                    confirmedTime = nil
                    holdProgress = 0
                }
                busy = true
            } else if holding {
                holdProgress = min(1, holdProgress + dt / max(holdDuration, 0.1))
                busy = true
                if holdProgress >= 1 { confirm() }
            } else if holdProgress > 0 {
                holdProgress = max(0, holdProgress - dt * 2)
                busy = true
            }
        }

        if burstTime >= 0 {
            burstTime += dt
            if burstTime > 0.6 { burstTime = -1 } else { busy = true }
        }
        if pop > 0 {
            pop = max(0, pop - dt * 3)
            busy = true
        }

        let onTarget: Double = isOn ? 1 : 0
        onAmount = reduceMotion ? onTarget : onAmount + (onTarget - onAmount) * (1 - exp(-dt * 14))
        if abs(onTarget - onAmount) > 0.002 { busy = true } else { onAmount = onTarget }

        if variant == .aurora { busy = true }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    private static func ink(on color: SIMD4<Float>) -> SIMD4<Float> {
        let luminance = 0.2126 * color.x + 0.7152 * color.y + 0.0722 * color.z
        return luminance > 0.55 ? SIMD4<Float>(0.08, 0.07, 0.05, 1) : SIMD4<Float>(1, 1, 1, 1)
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let height = bounds.height

        let displayTitle: String
        switch variant {
        case .burst: displayTitle = ""
        case .holdToConfirm: displayTitle = confirmedTime != nil ? confirmedTitle : title
        default: displayTitle = title
        }
        var fontSize = variant == .keycap ? min(max(height * 0.2, 9), 15) : min(max(height * 0.34, 10), 18)
        if variant == .keycap, !displayTitle.isEmpty {
            // Shrink the legend to fit the key face (its width minus the walls and a margin).
            let available = max(bounds.width - 20, 1)
            let width = LumenTextAtlas.measure([displayTitle], fontSize: fontSize, weight: textMask.weight).first ?? 0
            if width > available { fontSize = max(fontSize * available / width, 7) }
        }
        textMask.update(text: displayTitle, fontSize: fontSize, scale: scale)

        let corner: CGFloat
        switch variant {
        case .ripple, .jelly: corner = cornerRadius ?? height * 0.5
        case .aurora, .holdToConfirm: corner = cornerRadius ?? 12
        case .keycap: corner = cornerRadius ?? 10
        case .burst: corner = 0
        }

        let fill = variant == .holdToConfirm ? style.clipColor : style.accent
        var slots = ripples
        while slots.count < 4 { slots.append(SIMD4<Float>(0, 0, -1, 0)) }

        let phaseValue: Float
        let phaseElapsed: Double
        if variant == .holdToConfirm {
            phaseValue = confirmedTime != nil ? 2 : 0
            phaseElapsed = confirmedTime ?? 0
        } else {
            switch phase {
            case .idle: phaseValue = 0
            case .loading: phaseValue = 1
            case .done: phaseValue = 2
            }
            phaseElapsed = phaseTime
        }

        let hasText = textMask.texture != nil && !displayTitle.isEmpty
        var info = LUButtonInfo(
            textRect: textMask.centeredRect,
            fillColor: fill,
            // The hold button's track is a dark tint of its fill, so its text stays light.
            textColor: variant == .holdToConfirm ? SIMD4<Float>(0.96, 0.96, 0.97, 1) : style.labelColor,
            inkColor: Self.ink(on: fill),
            ripples: (slots[0], slots[1], slots[2], slots[3]),
            progress: Float(variant == .holdToConfirm ? holdProgress : pop),
            phase: phaseValue,
            phaseTime: Float(phaseElapsed),
            squashX: Float(squash.x),
            squashY: Float(squash.y),
            burstTime: Float(burstTime),
            onAmount: Float(onAmount),
            cornerRadius: Float(corner),
            hasText: hasText ? 1 : 0,
            time: Float(clock.truncatingRemainder(dividingBy: 3600)),
            icon: icon == .heart ? 0 : 1,
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUButtonInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasText ? textMask.texture : LumenTextMask.empty, index: 0)
    }

    private func centered(_ point: CGPoint, yDown: Bool) -> CGPoint {
        let y = yDown ? bounds.height - point.y : point.y
        return CGPoint(x: point.x - bounds.width * 0.5, y: y - bounds.height * 0.5)
    }

    private var hitArea: CGRect { bounds.insetBy(dx: -24, dy: -24) }

    // MARK: - UIKit

    #if canImport(UIKit)
    private func setupInteraction() {
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = accessibilityTitle ?? title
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
        pressBegan(at: centered(touch.location(in: self), yDown: true))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        pressMoved(inside: hitArea.contains(touch.location(in: self)))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        pressEnded(inside: hitArea.contains(touch.location(in: self)))
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        pressCancelled()
    }

    public override var accessibilityTraits: UIAccessibilityTraits {
        get {
            var traits: UIAccessibilityTraits = .button
            if isToggle { traits.insert(.toggleButton) }
            if !isEnabled { traits.insert(.notEnabled) }
            return traits
        }
        set { super.accessibilityTraits = newValue }
    }

    public override var accessibilityValue: String? {
        get {
            if isToggle { return isOn ? "On" : "Off" }
            if variant == .ripple && phase == .loading { return "Loading" }
            return nil
        }
        set { super.accessibilityValue = newValue }
    }

    public override var accessibilityHint: String? {
        get { variant == .holdToConfirm ? "Double-tap to confirm." : nil }
        set { super.accessibilityHint = newValue }
    }

    public override func accessibilityActivate() -> Bool {
        activate()
        return true
    }

    // MARK: - AppKit

    #else
    private var hoverArea: NSTrackingArea?

    private func setupInteraction() {}

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        pressBegan(at: centered(point, yDown: isFlipped))
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(inside: hitArea.contains(convert(event.locationInWindow, from: nil)))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded(inside: hitArea.contains(convert(event.locationInWindow, from: nil)))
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
    public override func accessibilityRole() -> NSAccessibility.Role? { isToggle ? .checkBox : .button }
    public override func accessibilityLabel() -> String? { accessibilityTitle ?? title }
    public override func accessibilityValue() -> Any? { isToggle ? NSNumber(value: isOn ? 1 : 0) : nil }

    public override func accessibilityPerformPress() -> Bool {
        activate()
        return true
    }
    #endif
}
