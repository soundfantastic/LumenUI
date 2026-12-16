import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if os(iOS)
import CoreMotion
#endif

/// Liquid level gauge rendered by `lumen_gauge_fragment`.
/// The level moves on a spring and changes stir up waves that slowly calm
/// down to a gentle idle motion (flat with Reduce Motion). Capsule or
/// circle shape, optional percentage, and on iPhone / iPad the surface can
/// follow the device tilt.
/// Usable directly from UIKit / AppKit, or through `LumenLiquidGauge` in SwiftUI.
public final class LumenGaugeView: LumenControlView {

    public enum Shape {
        case capsule
        case circle
    }

    /// 0...1.
    public var value: Double = 0.5 {
        didSet {
            value = min(max(value, 0), 1)
            let delta = abs(value - oldValue)
            if delta > 0 {
                slosh = min(slosh + delta * 0.6, 0.12)
                setNeedsRender()
            }
        }
    }

    public var shape: Shape = .capsule {
        didSet { if shape != oldValue { setNeedsRender() } }
    }

    public var showsPercentage = true {
        didSet { if showsPercentage != oldValue { setNeedsRender() } }
    }

    /// nil = fully rounded ends for the capsule.
    public var cornerRadius: CGFloat? {
        didSet { if cornerRadius != oldValue { setNeedsRender() } }
    }

    /// iPhone / iPad: tilt the surface with the device (portrait orientation).
    public var respondsToTilt = false {
        didSet { updateMotion() }
    }

    public var label: String = "Level" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    private var displayLevel: Double = 0.5
    private var levelVelocity: Double = 0
    private var slosh: Double = 0.03          // wave height as a fraction of the height
    private var phase: Double = 0
    private var tilt: Double = 0
    private var lastTime: CFTimeInterval = 0
    private var didPlaceLevel = false
    private let textMask = LumenTextMask()

    public override var fragmentFunctionName: String { style.gaugeFragment }

    public override func normalizedValue() -> Float { Float(displayLevel) }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupAccessibility()
    }

    deinit {
        #if os(iOS)
        // deinit is not on the main actor; release the shared motion manager there.
        if usingMotion { Task { @MainActor in Self.releaseMotion() } }
        #endif
    }

    // MARK: Device tilt

    #if os(iOS)
    private static let motion = CMMotionManager()
    private static var motionUsers = 0
    private var usingMotion = false

    private static func acquireMotion() {
        motionUsers += 1
        guard motionUsers == 1, motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates()
    }

    private static func releaseMotion() {
        motionUsers = max(motionUsers - 1, 0)
        if motionUsers == 0 { motion.stopDeviceMotionUpdates() }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        updateMotion()
    }
    #endif

    private func updateMotion() {
        #if os(iOS)
        let wanted = respondsToTilt && window != nil
        if wanted && !usingMotion {
            Self.acquireMotion()
            usingMotion = true
        } else if !wanted && usingMotion {
            Self.releaseMotion()
            usingMotion = false
        }
        setNeedsRender()
        #endif
    }

    private var tiltTarget: Double {
        #if os(iOS)
        guard usingMotion, let gravity = Self.motion.deviceMotion?.gravity else { return 0 }
        return min(max(-gravity.x * 1.1, -0.5), 0.5)
        #else
        return 0
        #endif
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.05)
        lastTime = time

        if !didPlaceLevel {
            displayLevel = value
            didPlaceLevel = true
        }

        if reduceMotion {
            displayLevel = value
            levelVelocity = 0
            slosh = 0
            tilt = 0
            lastTime = 0
            return base
        }

        // Level spring: a little bouncy, like liquid settling
        let steps = 2
        let h = dt / Double(steps)
        for _ in 0..<steps {
            levelVelocity += ((value - displayLevel) * 60 - levelVelocity * 8) * h
            displayLevel += levelVelocity * h
        }

        // Waves: kicked by level motion, calming down to an idle ripple
        slosh = min(slosh + abs(levelVelocity) * dt * 0.25, 0.12)
        let idle = 0.012
        slosh = idle + (slosh - idle) * exp(-dt * 1.1)

        tilt += (tiltTarget - tilt) * (1 - exp(-dt * 6))
        phase += dt * (1 + slosh * 12)
        return true
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let short = min(bounds.width, bounds.height)

        let percent = Int((min(max(displayLevel, 0), 1) * 100).rounded())
        let fontSize = max(short * 0.2, 9)
        if showsPercentage && short > 30 {
            textMask.update(text: "\(percent)%", fontSize: fontSize, scale: scale)
        } else {
            textMask.update(text: "", fontSize: fontSize, scale: scale)
        }

        let accent = style.accent
        let luminance = 0.2126 * accent.x + 0.7152 * accent.y + 0.0722 * accent.z
        let ink = luminance > 0.55 ? SIMD4<Float>(0.08, 0.07, 0.05, 1) : SIMD4<Float>(1, 1, 1, 1)
        let hasText = showsPercentage && textMask.texture != nil

        var info = LUGaugeInfo(
            textRect: textMask.centeredRect,
            inkColor: ink,
            level: Float(displayLevel),
            amplitude: Float(slosh * Double(bounds.height) * 0.5),
            phase: Float(phase.truncatingRemainder(dividingBy: 10_000)),
            tilt: Float(tilt),
            shape: shape == .circle ? 1 : 0,
            hasText: hasText ? 1 : 0,
            cornerRadius: Float(cornerRadius ?? short * 0.5),
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUGaugeInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasText ? textMask.texture : LumenTextMask.empty, index: 0)
    }

    private var accessibilityDescription: String {
        "\(Int((value * 100).rounded()))%"
    }

    // MARK: Accessibility

    #if canImport(UIKit)
    private func setupAccessibility() {
        isAccessibilityElement = true
        accessibilityTraits = [.updatesFrequently]
        accessibilityLabel = label
    }

    public override var accessibilityValue: String? {
        get { accessibilityDescription }
        set { super.accessibilityValue = newValue }
    }
    #else
    private func setupAccessibility() {}

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .levelIndicator }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValue() -> Any? { NSNumber(value: value) }
    public override func accessibilityValueDescription() -> String? { accessibilityDescription }
    #endif
}
