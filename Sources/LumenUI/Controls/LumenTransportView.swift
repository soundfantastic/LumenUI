import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Transport buttons for audio apps, drawn by a Metal shader: play (which
/// morphs into pause), stop, record, rewind and fast forward, as separate
/// round buttons or joined in one pill. Record pulses while armed; play
/// glows while playing.
///
/// Play toggles `isPlaying`, record toggles `isRecording`, stop clears both;
/// every press is also reported through `onPress`.
public final class LumenTransportView: LumenControlView {

    public enum Kind: Int, Sendable, CaseIterable {
        case play, stop, record, rewind, forward
    }

    public var buttons: [Kind] = [.play, .stop, .record] {
        didSet {
            if buttons.count > Self.maxButtons { buttons = Array(buttons.prefix(Self.maxButtons)) }
            resetState()
            setNeedsRender()
            updateAccessibility()
        }
    }

    /// Draws the buttons in one shared pill.
    public var isJoined = true { didSet { setNeedsRender() } }

    public var isPlaying = false {
        didSet { if isPlaying != oldValue { setNeedsRender(); updateAccessibility() } }
    }

    public var isRecording = false {
        didSet { if isRecording != oldValue { setNeedsRender(); updateAccessibility() } }
    }

    public var onPress: ((Kind) -> Void)?
    /// Called when a press changes `isPlaying` or `isRecording`.
    public var onPlayingChange: ((Bool) -> Void)?
    public var onRecordingChange: ((Bool) -> Void)?

    public override var fragmentFunctionName: String { style.transportFragment }

    static let maxButtons = Int(LU_TRANSPORT_MAX)

    private var pressAmounts: [Double] = []
    private var hoverAmounts: [Double] = []
    private var activeAmounts: [Double] = []
    private var morph: Double = 0
    private var pressedIndex = -1
    private var hoverIndex = -1
    private var clock: Double = 0
    private var lastTime: CFTimeInterval = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        resetState()
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        resetState()
        setupPlatform()
    }

    private func resetState() {
        pressAmounts = Array(repeating: 0, count: buttons.count)
        hoverAmounts = Array(repeating: 0, count: buttons.count)
        activeAmounts = Array(repeating: 0, count: buttons.count)
    }

    // MARK: Actions

    /// Performs a button's action as if it was tapped.
    public func perform(_ kind: Kind) {
        guard isEnabled else { return }
        switch kind {
        case .play:
            isPlaying.toggle()
            onPlayingChange?(isPlaying)
        case .stop:
            if isPlaying {
                isPlaying = false
                onPlayingChange?(false)
            }
            if isRecording {
                isRecording = false
                onRecordingChange?(false)
            }
        case .record:
            isRecording.toggle()
            onRecordingChange?(isRecording)
        case .rewind, .forward:
            break
        }
        onPress?(kind)
        setNeedsRender()
    }

    // MARK: Geometry (top-down view coordinates)

    var buttonRadius: CGFloat {
        let count = CGFloat(max(buttons.count, 1))
        let padding: CGFloat = isJoined ? 6 : 2
        let byHeight = bounds.height * 0.5 - padding
        let byWidth = (bounds.width - padding * 2 - 8 * (count - 1)) / count * 0.5
        return max(min(byHeight, byWidth), 6)
    }

    func buttonCenter(_ index: Int) -> CGPoint {
        let count = CGFloat(max(buttons.count, 1))
        let spacing = buttonRadius * 2 + 8
        let first = bounds.midX - spacing * (count - 1) * 0.5
        return CGPoint(x: first + spacing * CGFloat(index), y: bounds.midY)
    }

    func button(at point: CGPoint) -> Int? {
        buttons.indices.first { index in
            let c = buttonCenter(index)
            return hypot(point.x - c.x, point.y - c.y) <= buttonRadius + 4
        }
    }

    // MARK: Interaction (top-down)

    private func pressBegan(at point: CGPoint) {
        guard isEnabled, let index = button(at: point) else { return }
        pressedIndex = index
        pressedTarget = 1
        setNeedsRender()
    }

    private func pressEnded(at point: CGPoint) {
        let index = pressedIndex
        pressedIndex = -1
        pressedTarget = 0
        setNeedsRender()
        guard index >= 0, button(at: point) == index else { return }
        perform(buttons[index])
    }

    private func pressCancelled() {
        pressedIndex = -1
        pressedTarget = 0
        setNeedsRender()
    }

    private func pointerHover(at point: CGPoint?) {
        let index = point.flatMap(button(at:)) ?? -1
        guard index != hoverIndex else { return }
        hoverIndex = index
        setNeedsRender()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        clock += dt
        var busy = false
        if pressAmounts.count != buttons.count { resetState() }

        func ease(_ value: inout Double, to target: Double, rate: Double) {
            if reduceMotion {
                value = target
                return
            }
            value += (target - value) * (1 - exp(-dt * rate))
            if abs(target - value) < 0.003 { value = target } else { busy = true }
        }

        for index in buttons.indices {
            ease(&pressAmounts[index], to: index == pressedIndex ? 1 : 0, rate: 28)
            ease(&hoverAmounts[index], to: index == hoverIndex ? 1 : 0, rate: 16)
            let on: Bool
            switch buttons[index] {
            case .play: on = isPlaying
            case .record: on = isRecording
            default: on = false
            }
            ease(&activeAmounts[index], to: on ? 1 : 0, rate: 12)
        }
        ease(&morph, to: isPlaying ? 1 : 0, rate: 14)

        // The record light pulses while armed
        if isRecording && buttons.contains(.record) && !reduceMotion { busy = true }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        let radius = buttonRadius

        var info = LUTransportInfo()
        withUnsafeMutableBytes(of: &info.buttons) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for index in 0..<Self.maxButtons {
                guard index < buttons.count else {
                    slots[index] = .zero
                    continue
                }
                let c = buttonCenter(index)
                slots[index] = SIMD4<Float>(Float(c.x - halfW), Float(halfH - c.y), Float(radius),
                                            Float(buttons[index].rawValue))
            }
        }
        withUnsafeMutableBytes(of: &info.state) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for index in 0..<Self.maxButtons {
                guard index < buttons.count, index < pressAmounts.count else {
                    slots[index] = .zero
                    continue
                }
                slots[index] = SIMD4<Float>(Float(pressAmounts[index]), Float(hoverAmounts[index]), Float(activeAmounts[index]), Float(morph))
            }
        }
        if isJoined, !buttons.isEmpty {
            let first = buttonCenter(0)
            let last = buttonCenter(buttons.count - 1)
            let pad: CGFloat = 5
            let rect = CGRect(x: first.x - radius - pad, y: first.y - radius - pad,
                              width: last.x - first.x + (radius + pad) * 2, height: (radius + pad) * 2)
            info.group = SIMD4<Float>(Float(rect.minX - halfW), Float(halfH - rect.maxY),
                                      Float(rect.width), Float(rect.height))
        }
        info.time = Float(reduceMotion ? 0 : clock.truncatingRemainder(dividingBy: 3600))
        info.count = Int32(buttons.count)
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUTransportInfo>.stride, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 64 * CGFloat(buttons.count) + 16, height: 64) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 56 * CGFloat(buttons.count) + 16, height: 56) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    static func name(of kind: Kind) -> String {
        switch kind {
        case .play: "Play"
        case .stop: "Stop"
        case .record: "Record"
        case .rewind: "Rewind"
        case .forward: "Fast forward"
        }
    }

    private func updateAccessibility() {
        var states: [String] = []
        if isPlaying { states.append("Playing") }
        if isRecording { states.append("Recording") }
        let value = states.isEmpty ? "Stopped" : states.joined(separator: ", ")
        #if canImport(UIKit)
        accessibilityValue = value
        #else
        setAccessibilityValue(value)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenTransportView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityLabel = "Transport"
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        updateAccessibility()
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: pointerHover(at: recognizer.location(in: self))
        default: pointerHover(at: nil)
        }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressEnded(at: touch.location(in: self))
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressCancelled()
    }

    public override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            buttons.map { kind in
                UIAccessibilityCustomAction(name: Self.name(of: kind)) { [weak self] _ in
                    self?.perform(kind)
                    return true
                }
            }
        }
        set {}
    }
}
#else
extension LumenTransportView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Transport")
        updateAccessibility()
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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

    public override func mouseUp(with event: NSEvent) {
        pressEnded(at: convert(event.locationInWindow, from: nil))
    }
}
#endif
