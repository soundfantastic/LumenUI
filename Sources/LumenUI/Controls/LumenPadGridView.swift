import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A grid of drum or clip pads drawn by a Metal shader. A hit lights the
/// pad by velocity, throws a halo and sends a ripple of light through its
/// neighbors; holding shows pressure (3D Touch / Force Touch where
/// available). Multi-touch on iOS. Show hits from a sequencer or MIDI with
/// `trigger(_:velocity:)`.
public final class LumenPadGridView: LumenControlView {

    public enum PadState: Sendable {
        case empty, loaded, playing
    }

    public var columns = 4 { didSet { normalize() } }
    public var rows = 4 { didSet { normalize() } }

    /// Small titles in the corner of each pad, row by row from the top.
    public var titles: [String] = [] { didSet { setNeedsRender(); updateAccessibility() } }

    /// Per pad; missing entries count as loaded.
    public var states: [PadState] = [] { didSet { setNeedsRender() } }

    public var onPadDown: ((_ pad: Int, _ velocity: Float) -> Void)?
    public var onPadUp: ((_ pad: Int) -> Void)?
    /// Pressure while held, 0...1 (devices with pressure sensing).
    public var onPressure: ((_ pad: Int, _ pressure: Float) -> Void)?

    public override var fragmentFunctionName: String { style.padGridFragment }

    static let maxPads = Int(LU_PAD_MAX)
    static let maxRipples = Int(LU_PAD_RIPPLES)

    var padCount: Int { columns * rows }

    private var glow: [Float] = []
    private var pressure: [Float] = []
    private var down: [Float] = []
    private var held: [ObjectIdentifier: Int] = [:]
    private var ripples: [(column: Float, row: Float, start: CFTimeInterval?, strength: Float)] = []
    private var pendingRipples: [(column: Float, row: Float, strength: Float)] = []
    private var currentTime: CFTimeInterval = 0
    private var lastTime: CFTimeInterval = 0
    private let atlas = LumenTextAtlas()

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        normalize()
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        normalize()
        setupPlatform()
    }

    private var normalizing = false

    private func normalize() {
        guard !normalizing else { return }
        normalizing = true
        defer { normalizing = false }
        columns = min(max(columns, 1), 8)
        rows = min(max(rows, 1), Self.maxPads / columns)
        glow = Array(repeating: 0, count: padCount)
        pressure = Array(repeating: 0, count: padCount)
        down = Array(repeating: 0, count: padCount)
        setNeedsRender()
        updateAccessibility()
    }

    // MARK: Hits

    /// Lights a pad as if hit (for sequencer or MIDI display); no callbacks.
    public func trigger(_ pad: Int, velocity: Float = 0.9) {
        guard pad >= 0 && pad < padCount else { return }
        glow[pad] = min(max(velocity, 0.1), 1)
        pendingRipples.append((Float(pad % columns), Float(pad / columns), glow[pad]))
        setNeedsRender()
    }

    private func hit(_ pad: Int, velocity: Float) {
        trigger(pad, velocity: velocity)
        onPadDown?(pad, velocity)
    }

    private func release(_ pad: Int) {
        pressure[pad] = 0
        onPadUp?(pad)
        setNeedsRender()
    }

    // MARK: Geometry (top-down view coordinates)

    private var gap: CGFloat { max(min(bounds.width, bounds.height) * 0.03, 4) }
    private var grid: CGRect { bounds.insetBy(dx: gap * 0.5 + 2, dy: gap * 0.5 + 2) }

    /// Pad under a point, and a velocity: hits near the center are louder.
    func pad(at point: CGPoint) -> (pad: Int, velocity: Float)? {
        let g = grid
        guard g.contains(point) else { return nil }
        let padW = (g.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let padH = (g.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
        let column = min(Int((point.x - g.minX) / (padW + gap)), columns - 1)
        let row = min(Int((point.y - g.minY) / (padH + gap)), rows - 1)
        let cx = g.minX + CGFloat(column) * (padW + gap) + padW * 0.5
        let cy = g.minY + CGFloat(row) * (padH + gap) + padH * 0.5
        guard abs(point.x - cx) <= padW * 0.5 + 1, abs(point.y - cy) <= padH * 0.5 + 1 else { return nil }
        let distance = hypot((point.x - cx) / (padW * 0.5), (point.y - cy) / (padH * 0.5))
        let velocity = Float(1 - min(distance, 1) * 0.5)
        return (row * columns + column, velocity)
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        currentTime = time
        var moving = false

        for ripple in pendingRipples where !reduceMotion {
            ripples.append((ripple.column, ripple.row, time, ripple.strength))
        }
        pendingRipples.removeAll()
        ripples.removeAll { $0.start.map { time - $0 > 1.6 } ?? true }
        if ripples.count > Self.maxRipples { ripples.removeFirst(ripples.count - Self.maxRipples) }
        if !ripples.isEmpty { moving = true }

        let isHeld = Set(held.values)
        for i in 0..<padCount {
            let target: Float = isHeld.contains(i) ? 1 : 0
            down[i] += (target - down[i]) * Float(1 - exp(-dt * 30))
            if abs(target - down[i]) < 0.003 { down[i] = target } else { moving = true }
            if !isHeld.contains(i) && glow[i] > 0 {
                glow[i] = reduceMotion ? 0 : max(glow[i] - Float(dt) * 2.2 * max(glow[i], 0.35), 0)
                if glow[i] < 0.003 { glow[i] = 0 } else { moving = true }
            }
        }
        let playing = states.contains(.playing)
        if !moving && !playing { lastTime = 0 }
        return base || moving || playing
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let g = grid
        let padH = (g.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
        let titleSize = min(max(padH * 0.16, 9), 13)
        let hasTitles = !titles.isEmpty
        if hasTitles {
            let padded = (0..<padCount).map { $0 < titles.count ? titles[$0] : "" }
            atlas.update(texts: padded, fontSize: titleSize, scale: scale)
        }

        var info = LUPadGridInfo()
        withUnsafeMutableBytes(of: &info.pads) { raw in
            let pads = raw.bindMemory(to: SIMD4<Float>.self)
            for i in 0..<min(padCount, Self.maxPads) {
                let state: Float
                switch i < states.count ? states[i] : .loaded {
                case .empty: state = 0
                case .loaded: state = 1
                case .playing: state = 2
                }
                pads[i] = SIMD4<Float>(glow[i], pressure[i], state, down[i])
            }
        }
        withUnsafeMutableBytes(of: &info.ripples) { raw in
            let values = raw.bindMemory(to: SIMD4<Float>.self)
            for i in 0..<Self.maxRipples {
                if i < ripples.count, let start = ripples[i].start {
                    let r = ripples[i]
                    values[i] = SIMD4<Float>(r.column, r.row, Float(currentTime - start), r.strength)
                } else {
                    values[i] = SIMD4<Float>(0, 0, -1, 0)
                }
            }
        }
        info.grid = SIMD4<Float>(Float(g.minX - bounds.width * 0.5), Float(bounds.height * 0.5 - g.maxY),
                                 Float(g.width), Float(g.height))
        info.cell = SIMD2<Float>(Float(atlas.cellSize.width), Float(atlas.cellSize.height))
        info.columns = Int32(columns)
        info.rows = Int32(rows)
        info.gap = Float(gap)
        info.textCells = Float(max(atlas.count, 1))
        info.hasTitles = hasTitles && atlas.texture != nil ? 1 : 0
        info.titleScale = 1
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUPadGridInfo>.stride, index: 1)
        encoder.setFragmentTexture(atlas.texture ?? LumenTextMask.empty, index: 0)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 240, height: 240) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 240, height: 240) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityValue = "\(columns) by \(rows) pads"
        #else
        setAccessibilityValue("\(columns) by \(rows) pads")
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenPadGridView {
    private func setupPlatform() {
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityLabel = "Pads"
        accessibilityTraits = .allowsDirectInteraction
    }

    private func touchPressure(_ touch: UITouch) -> Float {
        touch.maximumPossibleForce > 0 ? Float(touch.force / touch.maximumPossibleForce) : 0
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEnabled else { return }
        for touch in touches {
            guard let p = pad(at: touch.location(in: self)) else { continue }
            held[ObjectIdentifier(touch)] = p.pad
            pressure[p.pad] = touchPressure(touch)
            hit(p.pad, velocity: p.velocity)
        }
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let pad = held[ObjectIdentifier(touch)] else { continue }
            let value = touchPressure(touch)
            if value > 0 {
                pressure[pad] = value
                glow[pad] = max(glow[pad], value)
                onPressure?(pad, value)
                setNeedsRender()
            }
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let pad = held.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            if !held.values.contains(pad) { release(pad) }
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
#else
extension LumenPadGridView {
    private static let mouseID = ObjectIdentifier(NSEvent.self)

    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Pads")
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled, let p = pad(at: convert(event.locationInWindow, from: nil)) else { return }
        held[Self.mouseID] = p.pad
        hit(p.pad, velocity: p.velocity)
    }

    /// Force Touch trackpads report pressure.
    public override func pressureChange(with event: NSEvent) {
        guard let pad = held[Self.mouseID], event.stage >= 1 else { return }
        let value = min(max(event.pressure, 0), 1)
        pressure[pad] = value
        glow[pad] = max(glow[pad], value)
        onPressure?(pad, value)
        setNeedsRender()
    }

    public override func mouseUp(with event: NSEvent) {
        guard let pad = held.removeValue(forKey: Self.mouseID) else { return }
        release(pad)
    }
}
#endif
