import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Shader-rendered button with eleven variants, each in its own shader file:
///
/// - `.ripple`: ripples from the touch point; `phase` shows loading dots and a done checkmark.
/// - `.aurora`: colored light orbits the border.
/// - `.jelly`: squashes on press and springs back.
/// - `.holdToConfirm`: fills while held, fires `action` when full.
/// - `.burst`: icon toggle (heart or star) that pops and bursts when turned on.
/// - `.keycap`: physical key with travel and a latching LED.
/// - `.magnetic`: leans toward the pointer, with a highlight that follows it.
/// - `.neon`: a glowing glass tube that flickers on and flares when pressed.
/// - `.arcade`: a domed button in a chrome ring that lights up from inside.
/// - `.cooldown`: after a tap, light traces the border until it can be used again.
/// - `.dissolve`: after a tap, the button breaks into particles and drifts away.
///
/// Usable directly from UIKit / AppKit, or through `LumenButton`, `LumenHoldButton`,
/// `LumenIconToggle`, `LumenKeycap`, `LumenCooldownButton` and `LumenDissolveButton` in SwiftUI.
public final class LumenButtonView: LumenControlView {

    public enum Variant: String {
        case ripple
        case aurora
        case jelly
        case holdToConfirm = "hold"
        case burst
        case keycap
        case magnetic
        case neon
        case arcade
        case cooldown
        case dissolve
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
        didSet {
            guard variant != oldValue else { return }
            igniteAge = 0
            setNeedsRender()
        }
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

    /// Cooldown: seconds before the button can be used again.
    public var cooldownDuration: Double = 30

    /// Cooldown: the title while cooling down, from the whole seconds left.
    public var cooldownTitle: (Int) -> String = { "Wait \($0) s" } {
        didSet { setNeedsRender() }
    }

    /// Dissolve: seconds after which the button comes back; nil keeps it gone
    /// until `restore()`.
    public var dissolveRestoresAfter: Double? = 2

    /// Cooldown: true while the button waits.
    public var isCoolingDown: Bool { cooldownRemaining > 0 }

    /// Dissolve: true from the tap until the button is back.
    public var isDissolved: Bool { dissolveAge >= 0 || visibility < 1 || isGone }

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
    // Magnetic
    private var pointer: CGPoint?
    private var lastPointer = CGPoint.zero
    private var presence: Double = 0
    private var magnet = SIMD2<Double>(0, 0)
    private var magnetVelocity = SIMD2<Double>(0, 0)
    // Neon
    private var igniteAge: Double = 0
    // Arcade
    private var travel: Double = 0
    private var travelVelocity: Double = 0
    private var glow: Double = 0
    // Cooldown
    private var cooldownRemaining: Double = 0
    private var cooldownStateTime: Double = 10
    // Dissolve
    private var dissolveAge: Double = -1
    private var visibility: Double = 1
    private var isGone = false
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
        guard isEnabled, !isCoolingDown, !isDissolved else { return }
        pointerMoved(to: point)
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
        case .magnetic, .neon, .arcade:
            action?()
        case .cooldown:
            action?()
            startCooldown()
        case .dissolve:
            action?()
            dissolve()
        }
    }

    // MARK: Cooldown and dissolve

    /// Starts the cooldown without a tap (for example when a code was just sent).
    public func startCooldown() {
        guard cooldownDuration > 0 else { return }
        cooldownRemaining = cooldownDuration
        cooldownStateTime = 0
        setNeedsRender()
    }

    /// Ends the cooldown early.
    public func endCooldown() {
        guard isCoolingDown else { return }
        cooldownRemaining = 0
        cooldownStateTime = 0
        setNeedsRender()
    }

    /// Breaks the button into particles (without calling `action`).
    public func dissolve() {
        guard dissolveAge < 0, !isGone else { return }
        if reduceMotion {
            dissolveAge = -1
            isGone = true
            visibility = 0
            scheduleRestoreIfNeeded()
        } else {
            dissolveAge = 0
        }
        setNeedsRender()
    }

    /// Brings a dissolved button back.
    public func restore() {
        guard isGone || dissolveAge >= 0 else { return }
        dissolveAge = -1
        isGone = false
        visibility = reduceMotion ? 1 : 0
        restoreDeadline = nil
        setNeedsRender()
    }

    private var restoreDeadline: Double?

    private func scheduleRestoreIfNeeded() {
        restoreDeadline = dissolveRestoresAfter.map { clock + $0 }
    }

    // MARK: Pointer

    /// Pointer position for the magnetic variant, centered and y up; nil when it left.
    private func pointerMoved(to point: CGPoint?) {
        pointer = point
        if let point { lastPointer = point }
        if variant == .magnetic { setNeedsRender() }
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
        case .magnetic, .neon, .arcade:
            action?()
        case .cooldown:
            guard !isCoolingDown else { return }
            action?()
            startCooldown()
        case .dissolve:
            guard !isDissolved else { return }
            action?()
            dissolve()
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

        if variant == .magnetic {
            let presenceTarget: Double = pointer != nil && isEnabled ? 1 : 0
            presence += (presenceTarget - presence) * (1 - exp(-dt * 12))
            if abs(presenceTarget - presence) < 0.002 { presence = presenceTarget } else { busy = true }
            var target = SIMD2<Double>(0, 0)
            if let pointer, isEnabled, !reduceMotion {
                let limit = SIMD2<Double>(Double(bounds.width) * 0.5, Double(bounds.height) * 0.5)
                target = SIMD2<Double>(max(-limit.x, min(limit.x, pointer.x)) * 0.06,
                                       max(-limit.y, min(limit.y, pointer.y)) * 0.1)
            }
            let acceleration = (target - magnet) * 260 - magnetVelocity * 22
            magnetVelocity += acceleration * dt
            magnet += magnetVelocity * dt
            let offset = target - magnet
            if abs(offset.x) + abs(offset.y) < 0.01 && abs(magnetVelocity.x) + abs(magnetVelocity.y) < 0.05 {
                magnet = target
                magnetVelocity = .zero
            } else {
                busy = true
            }
        }

        if variant == .neon {
            igniteAge += dt
            busy = !reduceMotion || igniteAge < 1.2 || busy
        }

        if variant == .arcade {
            let target: Double = isTracking && pressInside ? 1 : 0
            if reduceMotion {
                travel = target
                travelVelocity = 0
            } else {
                let acceleration = (target - travel) * 900 - travelVelocity * 26
                travelVelocity += acceleration * dt
                travel += travelVelocity * dt
            }
            if abs(target - travel) < 0.002 && abs(travelVelocity) < 0.01 {
                travel = target
                travelVelocity = 0
            } else {
                busy = true
            }
            let glowTarget = target
            glow += (glowTarget - glow) * (1 - exp(-dt * (glowTarget > glow ? 30 : 5)))
            if abs(glowTarget - glow) < 0.003 { glow = glowTarget } else { busy = true }
        }

        if variant == .cooldown {
            cooldownStateTime += dt
            if cooldownRemaining > 0 {
                cooldownRemaining = max(0, cooldownRemaining - dt)
                if cooldownRemaining == 0 {
                    cooldownStateTime = 0
                }
                busy = true
            } else if cooldownStateTime < 0.8 {
                busy = true
            }
        }

        if variant == .dissolve {
            if dissolveAge >= 0 {
                dissolveAge += dt
                if dissolveAge > 1.8 {
                    dissolveAge = -1
                    isGone = true
                    visibility = 0
                    scheduleRestoreIfNeeded()
                }
                busy = true
            } else if isGone {
                if let deadline = restoreDeadline {
                    if clock >= deadline { restore() }
                    busy = true
                }
            } else if visibility < 1 {
                visibility = min(1, visibility + dt * 3)
                busy = true
            }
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
        case .cooldown: displayTitle = isCoolingDown ? cooldownTitle(Int(cooldownRemaining.rounded(.up))) : title
        default: displayTitle = title
        }
        var fontSize: CGFloat
        switch variant {
        case .keycap: fontSize = min(max(height * 0.2, 9), 15)
        case .arcade: fontSize = min(max(height * 0.16, 9), 16)
        case .neon: fontSize = min(max(height * 0.32, 10), 20)
        default: fontSize = min(max(height * 0.34, 10), 18)
        }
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
        case .magnetic, .cooldown, .dissolve: corner = cornerRadius ?? 14
        case .neon: corner = cornerRadius ?? height * 0.5
        case .burst, .arcade: corner = 0
        }

        let fill = variant == .holdToConfirm || variant == .dissolve ? style.clipColor : style.accent
        var slots = ripples
        while slots.count < 4 { slots.append(SIMD4<Float>(0, 0, -1, 0)) }
        if variant == .magnetic {
            slots[0] = SIMD4<Float>(Float(lastPointer.x), Float(lastPointer.y), Float(presence), 0)
            slots[1] = SIMD4<Float>(Float(magnet.x), Float(magnet.y), 0, 0)
        }

        var phaseValue: Float
        var phaseElapsed: Double
        var progressValue = Float(variant == .holdToConfirm ? holdProgress : pop)
        var burstValue = Float(burstTime)
        var onValue = Float(onAmount)
        switch variant {
        case .neon:
            burstValue = Float(reduceMotion ? 10 : min(igniteAge, 10))
        case .arcade:
            progressValue = Float(travel)
            onValue = Float(glow)
        case .cooldown:
            progressValue = Float(cooldownDuration > 0 ? cooldownRemaining / cooldownDuration : 0)
        case .dissolve:
            burstValue = Float(dissolveAge)
            onValue = Float(isGone ? 0 : visibility)
        default:
            break
        }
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
        if variant == .cooldown {
            phaseValue = isCoolingDown ? 1 : 0
            phaseElapsed = cooldownStateTime
        }

        let hasText = textMask.texture != nil && !displayTitle.isEmpty
        var info = LUButtonInfo(
            textRect: textMask.centeredRect,
            fillColor: fill,
            // The hold button's track is a dark tint of its fill, so its text stays light.
            textColor: variant == .holdToConfirm ? SIMD4<Float>(0.96, 0.96, 0.97, 1) : style.labelColor,
            inkColor: Self.ink(on: fill),
            ripples: (slots[0], slots[1], slots[2], slots[3]),
            progress: progressValue,
            phase: phaseValue,
            phaseTime: Float(phaseElapsed),
            squashX: Float(squash.x),
            squashY: Float(squash.y),
            burstTime: burstValue,
            onAmount: onValue,
            cornerRadius: Float(corner),
            hasText: hasText ? 1 : 0,
            time: Float(variant == .neon && reduceMotion ? 0 : clock.truncatingRemainder(dividingBy: 3600)),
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
        case .began, .changed:
            hoverTarget = 1
            pointerMoved(to: centered(gesture.location(in: self), yDown: true))
        default:
            hoverTarget = 0
            if !isTracking { pointerMoved(to: nil) }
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
        if isTracking { pointerMoved(to: centered(touch.location(in: self), yDown: true)) }
        pressMoved(inside: hitArea.contains(touch.location(in: self)))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        pressEnded(inside: hitArea.contains(touch.location(in: self)))
        pointerMoved(to: nil)
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        pressCancelled()
        pointerMoved(to: nil)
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
            if isCoolingDown { return cooldownTitle(Int(cooldownRemaining.rounded(.up))) }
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
        let point = convert(event.locationInWindow, from: nil)
        if isTracking { pointerMoved(to: centered(point, yDown: isFlipped)) }
        pressMoved(inside: hitArea.contains(point))
    }

    public override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        pressEnded(inside: hitArea.contains(point))
        if !bounds.contains(point) { pointerMoved(to: nil) }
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

    public override func mouseEntered(with event: NSEvent) {
        hoverTarget = 1
        pointerMoved(to: centered(convert(event.locationInWindow, from: nil), yDown: isFlipped))
    }

    public override func mouseMoved(with event: NSEvent) {
        pointerMoved(to: centered(convert(event.locationInWindow, from: nil), yDown: isFlipped))
    }

    public override func mouseExited(with event: NSEvent) {
        hoverTarget = 0
        if !isTracking { pointerMoved(to: nil) }
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { isToggle ? .checkBox : .button }
    public override func accessibilityLabel() -> String? { accessibilityTitle ?? title }
    public override func accessibilityValue() -> Any? {
        if isToggle { return NSNumber(value: isOn ? 1 : 0) }
        if isCoolingDown { return cooldownTitle(Int(cooldownRemaining.rounded(.up))) }
        return nil
    }

    public override func accessibilityPerformPress() -> Bool {
        activate()
        return true
    }
    #endif
}
