import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Slide to confirm, drawn by a Metal shader: drag the thumb to the end of
/// the track to confirm ("Slide to delete", "Slide to send"). The thumb
/// stretches like liquid as it moves, the title fades under it, and if it is
/// let go early it springs back with a wobble. A physical alternative to
/// hold-to-confirm for important actions.
public final class LumenSlideButtonView: LumenControlView {

    public var title: String = "" { didSet { setNeedsRender(); updateAccessibility() } }

    /// Shown once confirmed.
    public var confirmedTitle: String = "Done" { didSet { setNeedsRender() } }

    /// Seconds after confirming before the slider resets; nil keeps it confirmed until `reset()`.
    public var resetsAfter: Double? = 1.5

    /// Called once when the thumb reaches the end.
    public var onConfirm: (() -> Void)?

    public private(set) var isConfirmed = false

    public override var isEnabled: Bool {
        didSet { if !isEnabled { pressCancelled() } }
    }

    public override var fragmentFunctionName: String { style.slideButtonFragment }

    /// Fraction of the travel that counts as reaching the end.
    static let confirmThreshold = 0.92

    private var position: Double = 0        // thumb travel, points
    private var velocity: Double = 0
    private var dragging = false
    private var grabOffset: Double = 0
    private var lastDragTime: CFTimeInterval = 0
    private var lastDragPosition: Double = 0
    private var dragSpeed: Double = 0
    private var stretch: Double = 0
    private var done: Double = 0
    private var confirmedAt: Double?
    private var clock: Double = 0
    private var lastTime: CFTimeInterval = 0
    private let titleMask = LumenTextMask()
    private let doneMask = LumenTextMask()

    override func dragHold(at start: CGPoint) -> DragHold { .horizontal }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        titleMask.weight = 0.23
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        titleMask.weight = 0.23
        setupPlatform()
    }

    // MARK: Geometry (top-down view coordinates)

    var track: CGRect { bounds.insetBy(dx: 2, dy: 2) }
    var thumbSize: CGFloat { max(track.height - 6, 4) }
    var travel: Double { max(Double(track.width - thumbSize - 6), 1) }
    var progress: Double { min(max(position / travel, 0), 1) }

    private func thumbRect(at position: Double) -> CGRect {
        CGRect(x: track.minX + 3 + position, y: track.minY + 3, width: thumbSize, height: thumbSize)
    }

    // MARK: Confirming

    /// Confirms without a drag (accessibility, keyboard).
    public func confirm() {
        guard !isConfirmed, isEnabled else { return }
        isConfirmed = true
        dragging = false
        position = travel
        velocity = 0
        confirmedAt = clock
        if reduceMotion { done = 1 }
        onConfirm?()
        updateAccessibility()
        setNeedsRender()
    }

    /// Back to the start.
    public func reset() {
        isConfirmed = false
        confirmedAt = nil
        if reduceMotion {
            done = 0
            position = 0
        }
        updateAccessibility()
        setNeedsRender()
    }

    // MARK: Dragging (top-down x)

    private func pressBegan(at point: CGPoint, time: CFTimeInterval) {
        guard isEnabled, !isConfirmed, track.contains(point) else { return }
        let thumb = thumbRect(at: position)
        // Grabbing the thumb keeps the offset; grabbing the track moves the thumb under the finger.
        grabOffset = thumb.insetBy(dx: -8, dy: -8).contains(point)
            ? Double(point.x - thumb.minX)
            : Double(thumbSize) * 0.5
        dragging = true
        velocity = 0
        lastDragTime = time
        lastDragPosition = position
        pressedTarget = 1
        pressMoved(to: point, time: time)
    }

    private func pressMoved(to point: CGPoint, time: CFTimeInterval) {
        guard dragging else { return }
        let target = Double(point.x - track.minX - 3) - grabOffset
        position = min(max(target, 0), travel)
        let dt = max(time - lastDragTime, 1.0 / 240)
        dragSpeed = (position - lastDragPosition) / dt
        lastDragTime = time
        lastDragPosition = position
        setNeedsRender()
    }

    private func pressEnded() {
        guard dragging else { return }
        dragging = false
        pressedTarget = 0
        if progress >= Self.confirmThreshold {
            confirm()
        } else {
            velocity = dragSpeed
        }
        setNeedsRender()
    }

    /// The drag was interrupted: go back without confirming.
    private func pressCancelled() {
        guard dragging else { return }
        dragging = false
        dragSpeed = 0
        velocity = 0
        pressedTarget = 0
        setNeedsRender()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        clock += dt
        var busy = dragging

        if !dragging {
            let target = isConfirmed ? travel : 0
            if reduceMotion {
                position = target
                velocity = 0
            } else {
                let acceleration = (target - position) * 170 - velocity * 13
                velocity += acceleration * dt
                position += velocity * dt
                if isConfirmed { position = min(position, travel) }
            }
            if abs(target - position) < 0.05 && abs(velocity) < 1 {
                position = target
                velocity = 0
            } else {
                busy = true
            }
        }

        // The thumb stretches with its speed and relaxes when it slows down
        let speed = dragging ? dragSpeed : velocity
        let stretchTarget = reduceMotion ? 0 : min(abs(speed) * 0.02, Double(thumbSize) * 0.5)
        stretch += (stretchTarget - stretch) * (1 - exp(-dt * 18))
        if dragging { dragSpeed *= exp(-dt * 10) }
        if stretch > 0.05 { busy = true } else { stretch = 0 }
        lastSpeedSign = speed >= 0 ? 1 : -1

        let doneTarget: Double = isConfirmed ? 1 : 0
        done += (doneTarget - done) * (1 - exp(-dt * 9))
        if abs(doneTarget - done) < 0.003 { done = doneTarget } else { busy = true }

        if let confirmedAt, let resetsAfter {
            if clock - confirmedAt >= resetsAfter { reset() }
            busy = true
        }

        if !busy { lastTime = 0 }
        return base || busy
    }

    private var lastSpeedSign: Double = 1

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let fontSize = min(max(track.height * 0.32, 10), 17)
        titleMask.update(text: title, fontSize: fontSize, scale: scale)
        doneMask.update(text: confirmedTitle, fontSize: fontSize, scale: scale)

        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        var textRect = titleMask.centeredRect
        // Centered in the part of the track right of the resting thumb
        textRect.x += Float(thumbSize * 0.5 + 3)

        var info = LUSlideInfo()
        info.textRect = textRect
        info.doneRect = doneMask.centeredRect
        info.track = SIMD4<Float>(Float(track.minX - halfW), Float(halfH - track.maxY),
                                  Float(track.width), Float(track.height))
        info.doneColor = style.successColor
        info.thumbX = Float(track.minX + 3 + position - halfW)
        info.stretch = Float(stretch)
        info.stretchSide = Float(lastSpeedSign)
        info.done = Float(done)
        info.progress = Float(progress)
        info.hasText = titleMask.texture != nil && !title.isEmpty ? 1 : 0
        info.hasDone = doneMask.texture != nil && !confirmedTitle.isEmpty ? 1 : 0
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUSlideInfo>.stride, index: 1)
        encoder.setFragmentTexture(titleMask.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(doneMask.texture ?? LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 280, height: 52) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 280, height: 48) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityLabel = title
        accessibilityValue = isConfirmed ? confirmedTitle : nil
        #else
        setAccessibilityLabel(title)
        setAccessibilityValue(isConfirmed ? confirmedTitle : nil)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenSlideButtonView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = "Double-tap to confirm."
        updateAccessibility()
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self), time: touch.timestamp)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressMoved(to: touch.location(in: self), time: touch.timestamp)
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressCancelled()
    }

    public override func accessibilityActivate() -> Bool {
        confirm()
        return true
    }
}
#else
extension LumenSlideButtonView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateAccessibility()
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        pressBegan(at: convert(event.locationInWindow, from: nil), time: event.timestamp)
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: convert(event.locationInWindow, from: nil), time: event.timestamp)
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded()
    }

    public override func accessibilityPerformPress() -> Bool {
        confirm()
        return true
    }
}
#endif
