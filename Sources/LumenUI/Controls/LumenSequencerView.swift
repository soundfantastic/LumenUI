import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// One step of a sequencer row.
public struct LumenStep: Equatable, Sendable {
    public var isOn: Bool
    /// 0...1
    public var velocity: Double

    public init(_ isOn: Bool = false, velocity: Double = 0.8) {
        self.isOn = isOn
        self.velocity = velocity
    }
}

/// A step sequencer drawn by a Metal shader. Tap a step to toggle it, drag
/// across steps to paint, drag up or down on a lit step to set its velocity.
/// Set `playhead` from your clock (fractional steps); lit steps flash as it
/// passes.
public final class LumenSequencerView: LumenControlView {

    /// Row names, drawn on the left (up to 8 rows).
    public var rowNames: [String] = ["Kick", "Snare", "Hat", "Perc"] {
        didSet { normalizePattern() }
    }

    /// Steps per row (up to 32, and rows × steps ≤ 256).
    public var stepCount = 16 {
        didSet { normalizePattern() }
    }

    /// rows × steps; rows are padded or trimmed to fit.
    public var pattern: [[LumenStep]] = [] {
        didSet { if !normalizing { normalizePattern() } }
    }

    /// Current position in steps (0 ..< stepCount); nil when stopped.
    public var playhead: Double? {
        didSet { if playhead != oldValue { setNeedsRender() } }
    }

    /// For shading groups of steps.
    public var stepsPerBeat = 4 { didSet { setNeedsRender() } }

    public var onChange: (([[LumenStep]]) -> Void)?

    public override var fragmentFunctionName: String { style.sequencerFragment }

    static let maxRows = 8
    static let maxCells = Int(LU_SEQ_MAX_CELLS)

    var rows: Int { min(max(rowNames.count, 1), Self.maxRows) }
    var steps: Int { min(max(stepCount, 1), 32, Self.maxCells / rows) }

    private var normalizing = false
    private var amounts: [Float] = []
    private var lastTime: CFTimeInterval = 0
    private let labels = LumenTextMask()

    // Editing
    private enum Drag { case none, paint(Bool), velocity(row: Int, step: Int, start: Double, y: CGFloat) }
    private var drag = Drag.none
    private var pressCell: (row: Int, step: Int)?
    private var pressWasOn = false
    private var pressPoint = CGPoint.zero
    private var moved = false

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labels.weight = 0.23
        normalizePattern()
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labels.weight = 0.23
        normalizePattern()
        setupPlatform()
    }

    private func normalizePattern() {
        normalizing = true
        var p = Array(pattern.prefix(rows))
        while p.count < rows { p.append([]) }
        for r in 0..<rows {
            p[r] = Array(p[r].prefix(steps))
            while p[r].count < steps { p[r].append(LumenStep()) }
        }
        if p != pattern { pattern = p }
        normalizing = false
        if amounts.count != rows * steps {
            amounts = p.flatMap { $0.map { $0.isOn ? 1 : 0 } }
        }
        setNeedsRender()
        accessibilityChanged()
    }

    /// Flips one step and calls `onChange`.
    public func toggle(row: Int, step: Int) {
        guard row < rows, step < steps else { return }
        pattern[row][step].isOn.toggle()
        onChange?(pattern)
    }

    // MARK: Geometry (top-down view coordinates)

    private var labelWidth: CGFloat {
        guard !rowNames.isEmpty else { return 0 }
        let widths = LumenTextAtlas.measure(Array(rowNames.prefix(rows)), fontSize: labelFontSize)
        return min((widths.max() ?? 0) + 14, bounds.width * 0.25)
    }

    private var labelFontSize: CGFloat { min(max(bounds.height / CGFloat(rows) * 0.32, 9), 13) }

    private var grid: CGRect {
        CGRect(x: labelWidth + 2, y: 2, width: max(bounds.width - labelWidth - 4, 1), height: max(bounds.height - 4, 1))
    }

    func cell(at point: CGPoint) -> (row: Int, step: Int)? {
        let g = grid
        guard g.contains(point) else { return nil }
        let step = min(Int((point.x - g.minX) / g.width * CGFloat(steps)), steps - 1)
        let row = min(Int((point.y - g.minY) / g.height * CGFloat(rows)), rows - 1)
        return (row, step)
    }

    // MARK: Editing

    private func pressBegan(at point: CGPoint) {
        guard isEnabled, let c = cell(at: point) else { return }
        pressCell = c
        pressPoint = point
        moved = false
        pressWasOn = pattern[c.row][c.step].isOn
        if pressWasOn {
            drag = .none   // decided by the first movement
        } else {
            drag = .paint(true)
            set(c, on: true)
        }
    }

    private func pressMoved(to point: CGPoint) {
        guard let start = pressCell else { return }
        let dx = point.x - pressPoint.x
        let dy = point.y - pressPoint.y
        if !moved && hypot(dx, dy) > 5 {
            moved = true
            if case .none = drag {
                // On a lit step: vertical means velocity, sideways means erase.
                drag = abs(dy) > abs(dx)
                    ? .velocity(row: start.row, step: start.step, start: pattern[start.row][start.step].velocity, y: pressPoint.y)
                    : .paint(false)
                if case .paint = drag { set(start, on: false) }
            }
        }
        switch drag {
        case .paint(let on):
            if let c = cell(at: point) { set(c, on: on) }
        case .velocity(let row, let step, let startVelocity, let y):
            let v = min(max(startVelocity + Double(y - point.y) / 80, 0.05), 1)
            if pattern[row][step].velocity != v {
                pattern[row][step].velocity = v
                onChange?(pattern)
            }
        case .none:
            break
        }
    }

    private func pressEnded() {
        if let c = pressCell, pressWasOn, !moved {
            set(c, on: false)
        }
        pressCell = nil
        drag = .none
    }

    private func set(_ c: (row: Int, step: Int), on: Bool) {
        guard pattern[c.row][c.step].isOn != on else { return }
        pattern[c.row][c.step].isOn = on
        onChange?(pattern)
    }

    // MARK: Animation and rendering

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var moving = false
        for r in 0..<rows {
            for s in 0..<steps {
                let i = r * steps + s
                guard i < amounts.count else { continue }
                let target: Float = pattern[r][s].isOn ? 1 : 0
                if reduceMotion {
                    amounts[i] = target
                    continue
                }
                amounts[i] += (target - amounts[i]) * Float(1 - exp(-dt * 16))
                if abs(target - amounts[i]) < 0.003 { amounts[i] = target } else { moving = true }
            }
        }
        if !moving { lastTime = 0 }
        return base || moving
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        let g = grid
        let rowHeight = g.height / CGFloat(rows)
        let names = Array(rowNames.prefix(rows))
        let widths = LumenTextAtlas.measure(names, fontSize: labelFontSize)
        // Canvas mask: origin bottom-left, y up; names left aligned.
        let centers = names.indices.map { r in
            CGPoint(x: 4 + widths[r] * 0.5, y: bounds.height - (g.minY + (CGFloat(r) + 0.5) * rowHeight))
        }
        labels.update(texts: names, centers: centers, canvasSize: bounds.size, fontSize: labelFontSize, scale: scale)

        var info = LUSequencerInfo()
        let count = min(rows * steps, Self.maxCells)
        withUnsafeMutableBytes(of: &info.cells) { raw in
            let values = raw.bindMemory(to: Float.self)
            for i in 0..<min(count, amounts.count) { values[i] = amounts[i] }
        }
        withUnsafeMutableBytes(of: &info.velocities) { raw in
            let values = raw.bindMemory(to: Float.self)
            for r in 0..<rows {
                for s in 0..<steps where r * steps + s < count {
                    values[r * steps + s] = Float(pattern[r][s].velocity)
                }
            }
        }
        info.grid = SIMD4<Float>(Float(g.minX - halfW), Float(halfH - g.maxY), Float(g.width), Float(g.height))
        info.labelRect = labels.centeredRect
        info.playhead = Float(playhead.map { $0.truncatingRemainder(dividingBy: Double(steps)) } ?? -1)
        info.rows = Int32(rows)
        info.steps = Int32(steps)
        info.stepsPerBeat = Float(max(stepsPerBeat, 1))
        info.hasLabels = labels.texture != nil ? 1 : 0
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUSequencerInfo>.stride, index: 1)
        encoder.setFragmentTexture(labels.texture ?? LumenTextMask.empty, index: 0)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 160) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 160) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility: one element per step

    private func label(row: Int, step: Int) -> String {
        "\(rowNames.indices.contains(row) ? rowNames[row] : "Row \(row + 1)"), step \(step + 1)"
    }

    private func frame(row: Int, step: Int) -> CGRect {
        let g = grid
        let w = g.width / CGFloat(steps)
        let h = g.height / CGFloat(rows)
        return CGRect(x: g.minX + CGFloat(step) * w, y: g.minY + CGFloat(row) * h, width: w, height: h)
    }

    #if canImport(UIKit)
    private final class StepElement: UIAccessibilityElement {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool { activate?(); return true }
    }

    private func setupPlatform() {}
    private func accessibilityChanged() {}

    public override var isAccessibilityElement: Bool {
        get { false }
        set {}
    }

    public override var accessibilityElements: [Any]? {
        get {
            var elements: [Any] = []
            for r in 0..<rows {
                for s in 0..<steps {
                    let element = StepElement(accessibilityContainer: self)
                    element.accessibilityLabel = label(row: r, step: s)
                    element.accessibilityValue = pattern[r][s].isOn ? "On" : "Off"
                    element.accessibilityTraits = pattern[r][s].isOn ? [.button, .selected] : .button
                    element.accessibilityFrameInContainerSpace = frame(row: r, step: s)
                    element.activate = { [weak self] in self?.toggle(row: r, step: s) }
                    elements.append(element)
                }
            }
            return elements
        }
        set {}
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self))
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressMoved(to: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { pressEnded() }
    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { pressEnded() }
    #else
    private final class StepElement: NSAccessibilityElement {
        var press: (() -> Void)?
        override func accessibilityPerformPress() -> Bool { press?(); return true }
    }

    private func setupPlatform() {}
    private func accessibilityChanged() {}

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .group }
    public override func accessibilityLabel() -> String? { "Step sequencer" }

    public override func accessibilityChildren() -> [Any]? {
        var elements: [Any] = []
        for r in 0..<rows {
            for s in 0..<steps {
                let element = StepElement()
                element.setAccessibilityParent(self)
                element.setAccessibilityRole(.checkBox)
                element.setAccessibilityLabel(label(row: r, step: s))
                element.setAccessibilityValue(pattern[r][s].isOn ? 1 : 0)
                element.setAccessibilityFrameInParentSpace(frame(row: r, step: s))
                element.press = { [weak self] in self?.toggle(row: r, step: s) }
                elements.append(element)
            }
        }
        return elements
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public override func mouseDown(with event: NSEvent) { pressBegan(at: convert(event.locationInWindow, from: nil)) }
    public override func mouseDragged(with event: NSEvent) { pressMoved(to: convert(event.locationInWindow, from: nil)) }
    public override func mouseUp(with event: NSEvent) { pressEnded() }
    #endif
}
