import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A short message shown at the top of the window.
public struct LumenToast: Equatable, Identifiable, Sendable {
    public enum Kind: Sendable {
        case info, success, warning, error
    }

    public var id = UUID()
    public var message: String
    public var kind: Kind
    /// SF Symbol; by default one that matches the kind.
    public var systemImage: String?
    /// Seconds before it leaves by itself; 0 keeps it until tapped.
    public var duration: Double

    public init(_ message: String, kind: Kind = .info, systemImage: String? = nil, duration: Double = 3) {
        self.message = message
        self.kind = kind
        self.systemImage = systemImage
        self.duration = duration
    }

    var symbol: String {
        if let systemImage { return systemImage }
        switch kind {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }
}

/// Shows Metal-drawn toasts at the top of a window, one at a time: a new
/// toast replaces the current one. In SwiftUI use `.lumenToast(_:)`.
@MainActor
public enum LumenToastCenter {

    private static var current: (view: LumenToastView, overlay: LumenOverlay)?

    /// Shows `toast` in `view`'s window. `onDismiss` gets the toast's id when
    /// it has left, whether it timed out, was dismissed or was replaced.
    public static func show(_ toast: LumenToast, from view: LumenPlatformView,
                            style: LumenStyle? = nil,
                            onDismiss: ((UUID) -> Void)? = nil) {
        removeCurrent()
        guard let context = LumenOverlay.context(for: view) else {
            onDismiss?(toast.id)
            return
        }
        let placement = LumenToastView.place(toast, hostSize: context.hostSize, safeTop: context.safeTop)
        let toastView = LumenToastView(frame: .zero)
        toastView.style = LumenOverlay.style(style, for: view)
        toastView.reduceMotion = LumenOverlay.prefersReducedMotion
        toastView.toast = toast
        toastView.pill = placement.pill
        let overlay = LumenOverlay(content: toastView)
        overlay.install(frame: placement.frame, over: view, interactive: true)
        toastView.onDismissed = { [weak toastView] in
            if let toastView, let current = LumenToastCenter.current, current.view === toastView {
                current.overlay.remove()
                LumenToastCenter.current = nil
            }
            onDismiss?(toast.id)
        }
        current = (toastView, overlay)
        toastView.present()
    }

    /// Dismisses the toast with `id`, or the current toast when `id` is nil.
    public static func dismiss(id: UUID? = nil) {
        guard let current else { return }
        if let id, current.view.toast.id != id { return }
        current.view.dismiss()
    }

    private static func removeCurrent() {
        guard let current else { return }
        LumenToastCenter.current = nil
        current.overlay.remove()
        current.view.onDismissed?()
    }
}

/// The toast pill (internal; see `LumenToastCenter`).
final class LumenToastView: LumenControlView {

    var toast = LumenToast("") {
        didSet { setNeedsRender() }
    }

    /// The pill at rest, in this view, top-down.
    var pill: CGRect = .zero

    var onDismissed: (() -> Void)?

    override var fragmentFunctionName: String { style.toastFragment }

    static let height: CGFloat = 46
    static let fontSize: CGFloat = 14
    static let iconSize: CGFloat = 20
    static let margin: CGFloat = 24

    struct Placement {
        var frame: CGRect  // in the host, top-down: from the top edge down to below the pill
        var pill: CGRect   // in the toast view
    }

    static func place(_ toast: LumenToast, hostSize: CGSize, safeTop: CGFloat) -> Placement {
        let textWidth = LumenTextAtlas.measure([toast.message], fontSize: fontSize).first ?? 0
        let width = min(max(ceil(textWidth) + iconSize + 16 + 10 + 20, 160), max(hostSize.width - 32, 120))
        let top = safeTop + 12
        let pill = CGRect(x: (hostSize.width - width) * 0.5, y: top, width: width, height: height)
        let frame = CGRect(x: pill.minX - margin, y: 0, width: width + 2 * margin, height: pill.maxY + margin)
            .intersection(CGRect(origin: .zero, size: hostSize)).integral
        return Placement(frame: frame, pill: pill.offsetBy(dx: -frame.minX, dy: -frame.minY))
    }

    // MARK: State

    /// Vertical offset from the rest position (negative is up), and speed.
    private var offset: CGFloat = 0
    private var velocity: CGFloat = 0
    private var opacity: Float = 0
    private var leaving = false
    private var dismissedNotified = false
    private var elapsed: Double = 0
    private var hovering = false
    private var pressAmount: Float = 0
    private var dragging = false
    private var dragStartY: CGFloat = 0
    private var lastTime: CFTimeInterval = 0

    private let textMask = LumenTextMask()
    private let icon = LumenIconAtlas()

    private var offscreenOffset: CGFloat { -(pill.maxY + 12) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        textMask.weight = 0.23
        setupPlatform()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        textMask.weight = 0.23
        setupPlatform()
    }

    func present() {
        leaving = false
        dismissedNotified = false
        elapsed = 0
        if reduceMotion {
            offset = 0
        } else {
            offset = offscreenOffset
            velocity = 0
        }
        setNeedsRender()
        announce()
    }

    func dismiss() {
        guard !leaving else { return }
        leaving = true
        velocity = min(velocity, -200)
        setNeedsRender()
    }

    /// Tests: at rest, fully visible, timer untouched.
    func snapShown() {
        offset = 0
        velocity = 0
        opacity = 1
        leaving = false
    }

    // MARK: Animation

    override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.05)
        lastTime = time

        if !leaving && !hovering && !dragging && toast.duration > 0 {
            elapsed += dt
            if elapsed >= toast.duration { dismiss() }
        }

        if reduceMotion {
            opacity += ((leaving ? 0 : 1) - opacity) * Float(min(dt * 10, 1))
            if leaving && opacity < 0.01 { finish() }
            return base || leaving || opacity < 0.999 || toast.duration > 0
        }

        if !dragging {
            // Underdamped spring: it overshoots and settles with a bounce.
            let target: CGFloat = leaving ? offscreenOffset - 20 : 0
            let stiffness: CGFloat = leaving ? 160 : 260
            let damping: CGFloat = leaving ? 22 : 17
            let steps = 4
            let h = CGFloat(dt) / CGFloat(steps)
            for _ in 0..<steps {
                let force = (target - offset) * stiffness - velocity * damping
                velocity += force * h
                offset += velocity * h
            }
        }
        let alphaTarget: Float = leaving ? 0 : 1
        opacity += (alphaTarget - opacity) * Float(1 - exp(-dt * (leaving ? 8 : 14)))

        pressAmount += ((dragging ? 1 : 0) - pressAmount) * Float(1 - exp(-dt * 20))

        if leaving && (offset < offscreenOffset + 4 || opacity < 0.02) {
            finish()
        }
        // Keep drawing while moving, and every frame for the countdown line.
        let settled = !leaving && !dragging && abs(velocity) < 1 && abs(offset) < 0.2 && opacity > 0.999
        if settled && toast.duration <= 0 {
            offset = 0
            velocity = 0
            lastTime = 0
            return base
        }
        return true
    }

    private func finish() {
        guard !dismissedNotified else { return }
        dismissedNotified = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.onDismissed?() }
        }
    }

    // MARK: Rendering

    private var kindColor: SIMD4<Float> {
        switch toast.kind {
        case .info: return style.accent
        case .success: return style.successColor
        case .warning: return style.warningColor
        case .error: return style.clipColor
        }
    }

    override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        textMask.update(text: toast.message, fontSize: Self.fontSize, scale: scale)
        icon.update(symbols: [toast.symbol], cellSize: Self.iconSize, scale: scale)

        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        let center = CGPoint(x: pill.midX, y: pill.midY + offset)

        // Squash and stretch: stretched while moving fast, squashed when the
        // spring pushes back at the bottom of the bounce.
        var stretch = reduceMotion ? 0 : min(max(abs(velocity) / 2600, 0), 0.22)
        if !reduceMotion && offset > 0 { stretch -= min(offset / 40, 0.14) }
        let squash = SIMD2<Float>(Float(1 - stretch * 0.6), Float(1 + stretch))

        let iconCenter = CGPoint(x: pill.minX + 16 + Self.iconSize * 0.5, y: center.y)
        let textX = iconCenter.x + Self.iconSize * 0.5 + 10
        let maskSize = textMask.size
        var info = LUToastInfo(
            pill: SIMD4<Float>(Float(center.x - halfW), Float(halfH - center.y),
                               Float(pill.width), Float(pill.height)),
            textRect: SIMD4<Float>(Float(textX - 2 - halfW), Float(halfH - center.y - maskSize.height * 0.5),
                                   Float(maskSize.width), Float(maskSize.height)),
            kindColor: kindColor,
            squash: squash,
            iconCenter: SIMD2<Float>(Float(iconCenter.x - halfW), Float(halfH - iconCenter.y)),
            iconSize: Float(Self.iconSize),
            progress: toast.duration > 0 ? Float(max(0, 1 - elapsed / toast.duration)) : -1,
            appear: opacity,
            hasIcon: icon.texture != nil ? 1 : 0,
            hasText: textMask.texture != nil ? 1 : 0,
            cornerRadius: Float(pill.height * 0.5),
            pressed: pressAmount,
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUToastInfo>.stride, index: 1)
        encoder.setFragmentTexture(textMask.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(icon.texture ?? LumenTextMask.empty, index: 1)
    }

    // MARK: Input (top-down)

    private func pressBegan(at point: CGPoint) {
        guard pill.offsetBy(dx: 0, dy: offset).insetBy(dx: -8, dy: -8).contains(point) else { return }
        dragging = true
        dragStartY = point.y - offset
        velocity = 0
        setNeedsRender()
    }

    private func pressMoved(to point: CGPoint, velocityY: CGFloat) {
        guard dragging else { return }
        let raw = point.y - dragStartY
        // Free upward, resisting downward.
        offset = raw < 0 ? raw : raw * 0.25
        velocity = velocityY
        setNeedsRender()
    }

    private func pressEnded() {
        guard dragging else { return }
        dragging = false
        // A tap, a flick up or a drag past 18 points dismisses.
        if abs(offset) < 4 || offset < -18 || velocity < -400 {
            dismiss()
        }
        setNeedsRender()
    }

    private func announce() {
        #if canImport(UIKit)
        UIAccessibility.post(notification: .announcement, argument: toast.message)
        #else
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: toast.message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        #endif
    }

    #if canImport(UIKit)
    private var lastTouchY: CGFloat = 0
    private var lastTouchTime: TimeInterval = 0

    private func setupPlatform() {
        isAccessibilityElement = true
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        let point = recognizer.location(in: self)
        hovering = (recognizer.state == .began || recognizer.state == .changed)
            && pill.offsetBy(dx: 0, dy: offset).contains(point)
    }

    override var accessibilityLabel: String? {
        get { toast.message }
        set { super.accessibilityLabel = newValue }
    }

    override var accessibilityHint: String? {
        get { "Double-tap to dismiss" }
        set { super.accessibilityHint = newValue }
    }

    override func accessibilityActivate() -> Bool {
        dismiss()
        return true
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Only the pill takes touches; the rest of the overlay lets them through.
        pill.offsetBy(dx: 0, dy: offset).insetBy(dx: -8, dy: -8).contains(point)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        lastTouchY = touch.location(in: self).y
        lastTouchTime = touch.timestamp
        pressBegan(at: touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let y = touch.location(in: self).y
        let dt = max(touch.timestamp - lastTouchTime, 1.0 / 240.0)
        let v = (y - lastTouchY) / CGFloat(dt)
        lastTouchY = y
        lastTouchTime = touch.timestamp
        pressMoved(to: touch.location(in: self), velocityY: v)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        dragging = false
    }
    #else
    override var isFlipped: Bool { true }

    private func setupPlatform() {}

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    private func location(_ event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    override func mouseMoved(with event: NSEvent) {
        hovering = pill.offsetBy(dx: 0, dy: offset).contains(location(event))
    }

    override func mouseExited(with event: NSEvent) { hovering = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pressBegan(at: location(event)) }
    override func mouseDragged(with event: NSEvent) { pressMoved(to: location(event), velocityY: 0) }
    override func mouseUp(with event: NSEvent) { pressEnded() }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { toast.message }
    override func accessibilityPerformPress() -> Bool {
        dismiss()
        return true
    }
    #endif
}
