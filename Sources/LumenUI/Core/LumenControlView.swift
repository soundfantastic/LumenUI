import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Shared state for interactive controls: style, enabled state and the
/// animated pressed / hover values fed to `LUControlUniforms`.
open class LumenControlView: LumenMetalView {

    /// Colors and shaders. Until you set it, the control follows the light or
    /// dark appearance of its window (see `usesAutomaticStyle`).
    public var style: LumenStyle = .default {
        didSet {
            if !isApplyingAutomaticStyle { usesAutomaticStyle = false }
            if style != oldValue { setNeedsRender() }
        }
    }

    /// Use `LumenStyle.default` in dark mode and `LumenStyle.light` in light
    /// mode. True until `style` is set; set it to true to go back.
    public var usesAutomaticStyle = true {
        didSet { if usesAutomaticStyle != oldValue { refreshAutomaticStyle() } }
    }

    private var isApplyingAutomaticStyle = false
    #if canImport(UIKit)
    private var observesAppearance = false
    #endif

    func applyAutomaticStyle(isDark: Bool) {
        guard usesAutomaticStyle else { return }
        isApplyingAutomaticStyle = true
        style = LumenStyle.preset(isDark: isDark)
        isApplyingAutomaticStyle = false
    }

    private func refreshAutomaticStyle() {
        guard usesAutomaticStyle, window != nil else { return }
        #if canImport(UIKit)
        applyAutomaticStyle(isDark: traitCollection.userInterfaceStyle != .light)
        #else
        applyAutomaticStyle(isDark: effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        #endif
    }

    #if canImport(UIKit)
    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if !observesAppearance {
            observesAppearance = true
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: LumenControlView, _: UITraitCollection) in
                view.refreshAutomaticStyle()
            }
        }
        refreshAutomaticStyle()
    }
    #else
    open override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshAutomaticStyle()
    }

    open override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAutomaticStyle()
    }
    #endif

    // MARK: Dragging inside a scroll view

    /// The drags a control keeps for itself instead of leaving them to a
    /// scroll view around it.
    enum DragHold {
        /// None: the page scrolls.
        case none
        /// Sideways drags; a swipe up or down scrolls the page.
        case horizontal
        /// Drags in every direction.
        case all
    }

    /// The drags to keep when a finger goes down at `start` (top-down view coordinates).
    func dragHold(at start: CGPoint) -> DragHold { .none }

    /// Whether a drag from `start` that has moved by `movement` stays with the control.
    final func keepsDrag(from start: CGPoint, movement: CGPoint) -> Bool {
        guard isEnabled else { return false }
        switch dragHold(at: start) {
        case .none: return false
        // Scroll views hold a touch back while it may be a swipe, so a control
        // that is already pressed has been grabbed on purpose.
        case .horizontal: return pressedTarget > 0 || abs(movement.x) > abs(movement.y)
        case .all: return true
        }
    }

    #if canImport(UIKit)
    /// UIKit also asks the touched view about the recognizers of the views around
    /// it. Refusing their pans keeps a scroll view from taking over a drag.
    open override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if let pan = gestureRecognizer as? UIPanGestureRecognizer, pan.view !== self,
           !(pan is UIScreenEdgePanGestureRecognizer) {
            let moved = pan.translation(in: self)
            let location = pan.location(in: self)
            let start = CGPoint(x: location.x - moved.x, y: location.y - moved.y)
            if keepsDrag(from: start, movement: moved == .zero ? pan.velocity(in: self) : moved) { return false }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
    #endif

    public var isEnabled: Bool = true {
        didSet { if isEnabled != oldValue { setNeedsRender() } }
    }

    /// When true, state changes jump instead of animating.
    public var reduceMotion: Bool = false

    public var pressedTarget: Float = 0 {
        didSet { if pressedTarget != oldValue { setNeedsRender() } }
    }

    public var hoverTarget: Float = 0 {
        didSet { if hoverTarget != oldValue { setNeedsRender() } }
    }

    public private(set) var pressed: Float = 0
    public private(set) var hover: Float = 0
    private var lastTime: CFTimeInterval = 0

    /// Control value mapped to 0...1 for the shader.
    open func normalizedValue() -> Float { 0 }

    /// Radius of the drawn control in points.
    open var controlRadius: CGFloat { min(bounds.width, bounds.height) * 0.5 }

    /// Number of tick marks drawn by the shader (0 = none).
    open var tickCount: Int { 0 }

    open override func advanceAnimations(time: CFTimeInterval) -> Bool {
        if reduceMotion {
            pressed = pressedTarget
            hover = hoverTarget
            lastTime = 0
            return false
        }

        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        let k = Float(1 - exp(-dt * 18))
        pressed += (pressedTarget - pressed) * k
        hover += (hoverTarget - hover) * k

        let settled = abs(pressedTarget - pressed) < 0.002 && abs(hoverTarget - hover) < 0.002
        if settled {
            pressed = pressedTarget
            hover = hoverTarget
            lastTime = 0
        }
        return !settled
    }

    open override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        var uniforms = LUControlUniforms(
            accentColor: style.accent,
            trackColor: style.track,
            bodyColor: style.body,
            labelColor: style.labelColor,
            size: SIMD2<Float>(Float(bounds.width), Float(bounds.height)),
            scale: Float(scale),
            time: Float(time.truncatingRemainder(dividingBy: 3600)),
            value: normalizedValue(),
            pressed: pressed,
            hover: hover,
            enabled: isEnabled ? 1 : 0,
            radius: Float(controlRadius),
            ticks: Float(tickCount)
        )
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<LUControlUniforms>.stride, index: 0)
    }
}
