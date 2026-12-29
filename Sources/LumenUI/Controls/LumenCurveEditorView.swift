import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Curve editors drawn by one Metal shader:
///
/// - `.easing`: a cubic-Bézier timing curve with two handles and a ball that runs it.
/// - `.spline`: free points joined by a smooth curve; tap to add, double-tap a point to remove.
/// - `.toneCurve`: photo-style curves for RGB and each channel over a histogram.
/// - `.automation`: breakpoints with bendable segments and a playhead riding the curve.
/// - `.waveshaper`: a transfer curve shaped by drive, with a sine going in and the result coming out.
/// - `.velocity`: a MIDI velocity curve with one bend handle; hits flash on the curve.
/// - `.spring`: drag the response itself to set stiffness and damping; a box bounces with it.
/// - `.pen`: a small pen tool: click to add anchors, drag for curves, click the first anchor to close.
///
/// Every change calls `onChange`; read the model of the current variant from there.
public final class LumenCurveEditorView: LumenControlView {

    public enum Variant: String, CaseIterable, Sendable {
        case easing, spline, toneCurve = "tone", automation, waveshaper, velocity, spring, pen
    }

    public var variant: Variant = .easing {
        didSet {
            guard variant != oldValue else { return }
            selected = -1
            setupAccessibilityText()
            setNeedsRender()
        }
    }

    // Models
    public var easing: LumenEasing = .ease { didSet { setNeedsRender() } }
    /// Spline points, normalized (y up), sorted by x.
    public var splinePoints: [CGPoint] = [CGPoint(x: 0.05, y: 0.3), CGPoint(x: 0.35, y: 0.75),
                                          CGPoint(x: 0.65, y: 0.4), CGPoint(x: 0.95, y: 0.8)] {
        didSet { setNeedsRender() }
    }
    public var toneCurves = LumenToneCurves() { didSet { setNeedsRender() } }
    public var toneChannel: LumenToneCurves.Channel = .rgb { didSet { setNeedsRender() } }
    /// Tone curve: histogram bins (any count, values 0...1) drawn behind the curves.
    public var histogram: [Float] = [] { didSet { setNeedsRender() } }
    public var automation: [LumenAutomationPoint] = [LumenAutomationPoint(time: 0, value: 0.3),
                                                     LumenAutomationPoint(time: 1, value: 0.7)] {
        didSet { setNeedsRender() }
    }
    /// Automation: playhead time 0...1, nil to hide.
    public var playhead: Double? { didSet { if playhead != oldValue { setNeedsRender() } } }
    public var drive: Double = 2.5 { didSet { setNeedsRender() } }
    public var velocityBend: Double = 0 { didSet { setNeedsRender() } }
    public var stiffness: Double = 180 { didSet { setNeedsRender() } }
    /// Damping ratio: below 1 bounces, 1 and above settles without overshoot.
    public var damping: Double = 0.4 { didSet { setNeedsRender() } }
    public var penAnchors: [LumenPenAnchor] = [] { didSet { setNeedsRender() } }
    public var isPathClosed = false { didSet { setNeedsRender() } }

    /// Easing and spring: animate the preview (ball, bouncing box). Waveshaper: the signal.
    public var showsPreview = true { didSet { setNeedsRender() } }

    public var onChange: (() -> Void)?
    public var onEditingChanged: ((Bool) -> Void)?

    public override var fragmentFunctionName: String { style.curveEditorFragment }

    nonisolated static let maxCurves = Int(LU_CURVE_MAX)
    nonisolated static let maxPoints = Int(LU_CURVE_POINTS)
    nonisolated static let maxMarks = Int(LU_CURVE_MARKS)
    nonisolated static let maxStems = Int(LU_CURVE_STEMS)
    static let maxEditablePoints = 16
    static let maxPenAnchors = 12

    // Interaction
    private enum Drag {
        case none
        case point(Int)
        case easingHandle(Int)
        case segment(Int, startY: CGFloat, startBend: Double)
        case drive(startY: CGFloat, start: Double)
        case velocity
        case spring(start: CGPoint, stiffness: Double, damping: Double)
        case penHandle(Int)
    }
    private var drag = Drag.none
    private var selected = -1
    private var hits: [(input: Double, age: Double)] = []

    private var clock: Double = 0
    private var lastTime: CFTimeInterval = 0
    private let labels = LumenTextMask()

    /// Only a drag that changes the curve; elsewhere the page scrolls.
    override func dragHold(at start: CGPoint) -> DragHold {
        if case .none = drag {} else { return .all }
        let handles: [CGPoint]
        switch variant {
        case .waveshaper, .velocity, .spring:
            return .all
        case .easing:
            handles = [CGPoint(x: easing.x1, y: easing.y1), CGPoint(x: easing.x2, y: easing.y2)]
        case .spline:
            handles = splinePoints
        case .toneCurve:
            handles = toneCurves[toneChannel]
        case .automation:
            handles = automation.map { CGPoint(x: $0.time, y: $0.value) }
        case .pen:
            return .none
        }
        return nearest(handles.map(viewPoint), to: start, within: 18) != nil ? .all : .none
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labels.weight = 0.23
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labels.weight = 0.23
        setupPlatform()
    }

    // MARK: Actions

    /// Velocity: shows an incoming note velocity (0...127) on the curve.
    public func showHit(velocity: Int) {
        hits.append((Double(min(max(velocity, 0), 127)) / 127, 0))
        if hits.count > 6 { hits.removeFirst(hits.count - 6) }
        setNeedsRender()
    }

    /// Pen: removes the path.
    public func clearPath() {
        penAnchors = []
        isPathClosed = false
        selected = -1
        onChange?()
    }

    // MARK: Geometry (top-down view coordinates)

    /// The plot area, top-down.
    var plotRect: CGRect {
        let b = bounds
        switch variant {
        case .easing:
            let side = max(min(b.height - 24, b.width * 0.62), 10)
            return CGRect(x: 16, y: (b.height - side) / 2 + side * 0.15, width: side, height: side * 0.7)
        case .waveshaper, .velocity:
            let side = max(min(b.height - 34, b.width - 120), 10)
            return CGRect(x: (b.width - side) / 2, y: 12, width: side, height: side)
        case .spring:
            return CGRect(x: 12, y: 14, width: max(b.width * 0.66 - 12, 10), height: max(b.height - 34, 10))
        case .toneCurve:
            return CGRect(x: 14, y: 26, width: max(b.width - 28, 10), height: max(b.height - 38, 10))
        default:
            return b.insetBy(dx: 12, dy: 12)
        }
    }

    /// Normalized (y up) to view (top-down).
    func viewPoint(_ n: CGPoint) -> CGPoint {
        let r = plotRect
        return CGPoint(x: r.minX + n.x * r.width, y: r.maxY - n.y * r.height)
    }

    /// View (top-down) to normalized (y up).
    func normalizedPoint(_ v: CGPoint) -> CGPoint {
        let r = plotRect
        return CGPoint(x: (v.x - r.minX) / max(r.width, 1), y: (r.maxY - v.y) / max(r.height, 1))
    }

    private func nearest(_ points: [CGPoint], to point: CGPoint, within radius: CGFloat = 14) -> Int? {
        var best: Int?
        var bestDistance = radius
        for (index, p) in points.enumerated() {
            let d = hypot(p.x - point.x, p.y - point.y)
            if d <= bestDistance {
                bestDistance = d
                best = index
            }
        }
        return best
    }

    private static func clamp01(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }

    // MARK: Interaction (top-down)

    private func pressBegan(at point: CGPoint) {
        guard isEnabled else { return }
        pressedTarget = 1
        let n = normalizedPoint(point)
        switch variant {
        case .easing:
            let handles = [viewPoint(CGPoint(x: easing.x1, y: easing.y1)), viewPoint(CGPoint(x: easing.x2, y: easing.y2))]
            if let index = nearest(handles, to: point, within: 18) { drag = .easingHandle(index) }
        case .spline:
            if let index = nearest(splinePoints.map(viewPoint), to: point) {
                drag = .point(index)
            } else if splinePoints.count < Self.maxEditablePoints {
                let p = CGPoint(x: Self.clamp01(n.x), y: Self.clamp01(n.y))
                splinePoints.append(p)
                splinePoints.sort { $0.x < $1.x }
                drag = .point(splinePoints.firstIndex(of: p) ?? 0)
                onChange?()
            }
        case .toneCurve:
            if point.y < plotRect.minY - 4 {
                let tab = Int((point.x - plotRect.minX) / 34)
                if let channel = LumenToneCurves.Channel(rawValue: tab), channel != toneChannel {
                    toneChannel = channel
                    selected = -1
                    onChange?()
                }
            }
            var points = toneCurves[toneChannel]
            if let index = nearest(points.map(viewPoint), to: point) {
                drag = .point(index)
            } else if points.count < Self.maxEditablePoints, n.x > 0.01, n.x < 0.99 {
                let p = CGPoint(x: n.x, y: Self.clamp01(n.y))
                points.append(p)
                points.sort { $0.x < $1.x }
                toneCurves[toneChannel] = points
                drag = .point(points.firstIndex(of: p) ?? 0)
                onChange?()
            }
        case .automation:
            let points = automation.map { viewPoint(CGPoint(x: $0.time, y: $0.value)) }
            if let index = nearest(points, to: point) {
                drag = .point(index)
            } else if let segment = automation.indices.dropLast().first(where: {
                Double(n.x) > automation[$0].time && Double(n.x) < automation[$0 + 1].time
            }) {
                drag = .segment(segment, startY: point.y, startBend: automation[segment].bend)
            }
        case .waveshaper:
            drag = .drive(startY: point.y, start: drive)
        case .velocity:
            drag = .velocity
            pressMoved(to: point)
        case .spring:
            drag = .spring(start: point, stiffness: stiffness, damping: damping)
        case .pen:
            if isPathClosed {
                penAnchors = []
                isPathClosed = false
            }
            let first = penAnchors.first.map { viewPoint($0.point) }
            if penAnchors.count > 2, let first, hypot(first.x - point.x, first.y - point.y) < 12 {
                isPathClosed = true
                selected = -1
                onChange?()
            } else if penAnchors.count < Self.maxPenAnchors {
                penAnchors.append(LumenPenAnchor(CGPoint(x: Self.clamp01(n.x), y: Self.clamp01(n.y))))
                selected = penAnchors.count - 1
                drag = .penHandle(selected)
                onChange?()
            }
        }
        if case .none = drag {} else { onEditingChanged?(true) }
        setNeedsRender()
    }

    private func pressMoved(to point: CGPoint) {
        let n = normalizedPoint(point)
        switch drag {
        case .none:
            return
        case .easingHandle(let index):
            let x = Double(Self.clamp01(n.x))
            let y = min(max(Double(n.y), -0.5), 1.5)
            if index == 0 { easing = LumenEasing(x, y, easing.x2, easing.y2) }
            else { easing = LumenEasing(easing.x1, easing.y1, x, y) }
        case .point(let index):
            selected = index
            switch variant {
            case .spline:
                var p = CGPoint(x: Self.clamp01(n.x), y: Self.clamp01(n.y))
                if index > 0 { p.x = max(p.x, splinePoints[index - 1].x + 0.01) }
                if index < splinePoints.count - 1 { p.x = min(p.x, splinePoints[index + 1].x - 0.01) }
                splinePoints[index] = p
            case .toneCurve:
                var points = toneCurves[toneChannel]
                var x = Self.clamp01(n.x)
                var y = Self.clamp01(n.y)
                if index == 0 { x = 0 } else if index == points.count - 1 { x = 1 }
                else { x = min(max(x, points[index - 1].x + 0.02), points[index + 1].x - 0.02) }
                if abs(y - x) < 0.025 { y = x }      // snaps to the diagonal
                points[index] = CGPoint(x: x, y: y)
                toneCurves[toneChannel] = points
            case .automation:
                var p = automation[index]
                var t = Double(Self.clamp01(n.x))
                if index == 0 { t = 0 } else if index == automation.count - 1 { t = 1 }
                else { t = min(max(t, automation[index - 1].time + 0.02), automation[index + 1].time - 0.02) }
                p.time = t
                p.value = Double(Self.clamp01(n.y))
                automation[index] = p
            default:
                break
            }
        case .segment(let index, let startY, let startBend):
            let rising = automation[index + 1].value > automation[index].value
            let delta = Double(point.y - startY) / 60 * (rising ? 1 : -1)
            automation[index].bend = min(max(startBend + delta, -0.95), 0.95)
        case .drive(let startY, let start):
            drive = min(max(start + Double(startY - point.y) / 20, 0.2), 10)
        case .velocity:
            // The handle sits at input 0.5; its height sets the bend.
            let v = min(max(Double(n.y), 0.03), 0.97)
            let k = log(v) / log(0.5)
            velocityBend = min(max(k <= 1 ? (1 / k - 1) / 2.5 : -(k - 1) / 2.5, -1), 1)
        case .spring(let start, let startStiffness, let startDamping):
            damping = min(max(startDamping + Double(point.x - start.x) / 200, 0.05), 1.2)
            stiffness = min(max(startStiffness + Double(start.y - point.y) * 3, 20), 900)
        case .penHandle(let index):
            guard penAnchors.indices.contains(index) else { return }
            let anchor = penAnchors[index].point
            penAnchors[index].handle = CGVector(dx: n.x - anchor.x, dy: n.y - anchor.y)
        }
        onChange?()
        setNeedsRender()
    }

    private func pressEnded() {
        pressedTarget = 0
        if case .none = drag { return }
        drag = .none
        onEditingChanged?(false)
        setNeedsRender()
    }

    private func doubleTap(at point: CGPoint) {
        guard isEnabled else { return }
        switch variant {
        case .spline:
            if let index = nearest(splinePoints.map(viewPoint), to: point), splinePoints.count > 2 {
                splinePoints.remove(at: index)
                onChange?()
            }
        case .toneCurve:
            var points = toneCurves[toneChannel]
            if let index = nearest(points.map(viewPoint), to: point), index > 0, index < points.count - 1 {
                points.remove(at: index)
                toneCurves[toneChannel] = points
                onChange?()
            }
        case .automation:
            let points = automation.map { viewPoint(CGPoint(x: $0.time, y: $0.value)) }
            if let index = nearest(points, to: point) {
                if index > 0 && index < automation.count - 1 {
                    automation.remove(at: index)
                    onChange?()
                }
            } else if automation.count < Self.maxEditablePoints {
                let n = normalizedPoint(point)
                let t = Double(Self.clamp01(n.x))
                if let insertAt = automation.firstIndex(where: { $0.time > t }), insertAt > 0 {
                    automation.insert(LumenAutomationPoint(time: t, value: Double(Self.clamp01(n.y))), at: insertAt)
                    onChange?()
                }
            }
        case .easing:
            easing = .ease
            onChange?()
        case .waveshaper:
            drive = 2.5
            onChange?()
        case .velocity:
            velocityBend = 0
            onChange?()
        case .spring:
            stiffness = 180
            damping = 0.4
            onChange?()
        case .pen:
            clearPath()
        }
    }

    // MARK: Animation

    private var animatesContinuously: Bool {
        guard !reduceMotion, showsPreview else { return false }
        switch variant {
        case .easing, .waveshaper, .spring: return true
        case .pen: return !isPathClosed && penAnchors.count > 1
        default: return false
        }
    }

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        clock += dt
        var busy = animatesContinuously
        if !hits.isEmpty {
            for index in hits.indices { hits[index].age += dt }
            hits.removeAll { $0.age > 1.2 }
            busy = true
        }
        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Rendering

    private struct Primitives {
        var points: [SIMD2<Float>] = []
        var curves: [(first: Int, count: Int, style: Int32, width: Float, color: SIMD4<Float>)] = []
        var marks: [(SIMD4<Float>, SIMD4<Float>)] = []
        var stems: [SIMD4<Float>] = []

        mutating func curve(_ pts: [SIMD2<Float>], style: Int32, width: Float = 2, color: SIMD4<Float>) {
            let room = LumenCurveEditorView.maxPoints - points.count
            guard curves.count < LumenCurveEditorView.maxCurves, room >= 2, pts.count >= 2 else { return }
            let used = Array(pts.prefix(room))
            curves.append((points.count, used.count, style, width, color))
            points += used
        }

        mutating func mark(_ p: SIMD2<Float>, kind: Int32, size: Float, color: SIMD4<Float>) {
            guard marks.count < LumenCurveEditorView.maxMarks else { return }
            marks.append((SIMD4<Float>(p.x, p.y, Float(kind), size), color))
        }

        mutating func stem(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {
            guard stems.count < LumenCurveEditorView.maxStems else { return }
            stems.append(SIMD4<Float>(a.x, a.y, b.x, b.y))
        }
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        func c(_ v: CGPoint) -> SIMD2<Float> { SIMD2<Float>(Float(v.x - halfW), Float(halfH - v.y)) }
        func n(_ p: CGPoint) -> SIMD2<Float> { c(viewPoint(p)) }

        let accent = style.accent
        let white = SIMD4<Float>(0.93, 0.95, 0.98, 1)
        let label = style.labelColor
        func with(_ color: SIMD4<Float>, highlight: Float) -> SIMD4<Float> {
            SIMD4<Float>(color.x, color.y, color.z, highlight)
        }

        var prim = Primitives()
        var texts: [String] = []
        var centers: [CGPoint] = []       // y up from the bottom
        var gridX: Float = 4, gridY: Float = 4, diagonal: Float = 0
        let plot = plotRect
        func labelAt(_ text: String, x: CGFloat, yDown: CGFloat) {
            texts.append(text)
            centers.append(CGPoint(x: x, y: bounds.height - yDown))
        }

        switch variant {
        case .easing:
            let p0 = n(CGPoint(x: 0, y: 0)), p3 = n(CGPoint(x: 1, y: 1))
            let p1 = n(CGPoint(x: easing.x1, y: easing.y1)), p2 = n(CGPoint(x: easing.x2, y: easing.y2))
            prim.curve((0...64).map { n(easing.point(at: Double($0) / 64)) }, style: LU_CURVE_LINE, width: 2.4, color: accent)
            prim.stem(p0, p1)
            prim.stem(p3, p2)
            prim.mark(p0, kind: LU_MARK_HANDLE, size: 3, color: with(label, highlight: 0))
            prim.mark(p3, kind: LU_MARK_HANDLE, size: 3, color: with(label, highlight: 0))
            let active: Int? = { if case .easingHandle(let i) = drag { return i }; return nil }()
            prim.mark(p1, kind: LU_MARK_DOT, size: 7, color: with(accent, highlight: active == 0 ? 1 : 0))
            prim.mark(p2, kind: LU_MARK_DOT, size: 7, color: with(accent, highlight: active == 1 ? 1 : 0))
            // Preview: a ball running the curve on a track beside the plot
            let trackX = plot.maxX + (bounds.width - plot.maxX) * 0.5
            let top = viewPoint(CGPoint(x: 0, y: 1)).y, bottom = viewPoint(CGPoint(x: 0, y: 0)).y
            prim.curve([c(CGPoint(x: trackX, y: top)), c(CGPoint(x: trackX, y: bottom))], style: LU_CURVE_THIN,
                       width: 1, color: SIMD4<Float>(label.x, label.y, label.z, 0.25))
            let loop = clock.truncatingRemainder(dividingBy: 1.6)
            let progress = showsPreview && !reduceMotion ? easing.value(at: min(loop / 1.2, 1)) : 1
            prim.mark(c(CGPoint(x: trackX, y: bottom + (top - bottom) * CGFloat(progress))), kind: LU_MARK_GLOW,
                      size: 7, color: with(accent, highlight: 0))
            labelAt(String(format: "%.2f, %.2f, %.2f, %.2f", easing.x1, easing.y1, easing.x2, easing.y2),
                    x: bounds.midX, yDown: bounds.height - 8)

        case .spline:
            gridX = 6; gridY = 4
            let samples = LumenCurveMath.catmullRom(splinePoints, perSegment: 16)
            prim.curve(samples.map(n), style: LU_CURVE_LINE, width: 2.4, color: accent)
            for (index, p) in splinePoints.enumerated() {
                prim.mark(n(p), kind: LU_MARK_DOT, size: 5.5, color: with(accent, highlight: index == selected ? 1 : 0))
            }

        case .toneCurve:
            diagonal = 1
            let colors: [SIMD4<Float>] = [white, SIMD4<Float>(1, 0.42, 0.42, 1),
                                          SIMD4<Float>(0.37, 0.86, 0.54, 1), SIMD4<Float>(0.35, 0.65, 1, 1)]
            if !histogram.isEmpty {
                var hist: [SIMD2<Float>] = []
                let bins = histogram.count
                for (index, level) in histogram.enumerated() {
                    let y = CGFloat(min(max(level, 0), 1))
                    hist.append(n(CGPoint(x: CGFloat(index) / CGFloat(bins), y: y)))
                    hist.append(n(CGPoint(x: CGFloat(index + 1) / CGFloat(bins) - 0.0001, y: y)))
                }
                prim.curve(hist, style: LU_CURVE_HISTOGRAM, color: SIMD4<Float>(label.x, label.y, label.z, 1))
            }
            for channel in LumenToneCurves.Channel.allCases where channel != toneChannel {
                let pts = toneCurves[channel]
                guard pts != LumenToneCurves.identity else { continue }
                let samples = LumenCurveMath.catmullRom(pts, perSegment: max(80 / max(pts.count - 1, 1), 2))
                    .map { CGPoint(x: $0.x, y: Self.clamp01($0.y)) }
                var color = colors[channel.rawValue]
                color.w = 0.4
                prim.curve(samples.map(n), style: LU_CURVE_THIN, width: 1.4, color: color)
            }
            let pts = toneCurves[toneChannel]
            let samples = LumenCurveMath.catmullRom(pts, perSegment: max(90 / max(pts.count - 1, 1), 2))
                .map { CGPoint(x: $0.x, y: Self.clamp01($0.y)) }
            let color = colors[toneChannel.rawValue]
            prim.curve(samples.map(n), style: LU_CURVE_LINE, width: 2.2, color: color)
            for (index, p) in pts.enumerated() {
                prim.mark(n(p), kind: LU_MARK_DOT, size: 5, color: with(color, highlight: index == selected ? 1 : 0))
            }
            for (index, title) in ["RGB", "R", "G", "B"].enumerated() {
                let x = plot.minX + 17 + CGFloat(index) * 34
                labelAt(title, x: x, yDown: 12)
                if index == toneChannel.rawValue {
                    prim.mark(c(CGPoint(x: x, y: 21)), kind: LU_MARK_TAB, size: 22, color: with(colors[index], highlight: 1))
                }
            }

        case .automation:
            gridX = 8; gridY = 4
            var samples: [CGPoint] = []
            for (a, b) in zip(automation, automation.dropFirst()) {
                for k in 0..<22 {
                    let f = Double(k) / 22
                    let t = a.time + (b.time - a.time) * f
                    samples.append(CGPoint(x: t, y: a.value + (b.value - a.value) * LumenCurveMath.bent(f, bend: a.bend)))
                }
            }
            if let last = automation.last { samples.append(CGPoint(x: last.time, y: last.value)) }
            prim.curve(samples.map(n), style: LU_CURVE_FILLED, width: 2.2, color: accent)
            for (index, p) in automation.enumerated() {
                prim.mark(n(CGPoint(x: p.time, y: p.value)), kind: LU_MARK_DOT, size: 5,
                          color: with(accent, highlight: index == selected ? 1 : 0))
            }
            if let playhead {
                let t = min(max(playhead, 0), 1)
                prim.curve([n(CGPoint(x: t, y: 0)), n(CGPoint(x: t, y: 1))], style: LU_CURVE_THIN, width: 1,
                           color: SIMD4<Float>(1, 1, 1, 0.55))
                prim.mark(n(CGPoint(x: t, y: LumenCurveMath.automationValue(automation, at: t))), kind: LU_MARK_GLOW,
                          size: 4.5, color: with(white, highlight: 0))
            }

        case .waveshaper:
            diagonal = 1
            let shape = { (x: Double) in LumenCurveMath.waveshape(x, drive: self.drive) }
            prim.curve((0...96).map { k -> SIMD2<Float> in
                let x = Double(k) / 48 - 1
                return n(CGPoint(x: (x + 1) / 2, y: (shape(x) + 1) / 2))
            }, style: LU_CURVE_LINE, width: 2.4, color: accent)
            let phase = showsPreview && !reduceMotion ? clock * 4 : 0.6
            let side = (bounds.width - plot.width) / 2 - 16
            let midY = plot.midY
            let amp = plot.height * 0.32
            if side > 12 {
                prim.curve((0...40).map { k -> SIMD2<Float> in
                    let u = Double(k) / 40
                    return c(CGPoint(x: 6 + CGFloat(u) * side, y: midY - CGFloat(sin(u * .pi * 4 + phase)) * amp))
                }, style: LU_CURVE_THIN, width: 1.4, color: SIMD4<Float>(label.x, label.y, label.z, 0.6))
                prim.curve((0...40).map { k -> SIMD2<Float> in
                    let u = Double(k) / 40
                    let y = shape(sin(u * .pi * 4 + phase))
                    return c(CGPoint(x: plot.maxX + 10 + CGFloat(u) * side, y: midY - CGFloat(y) * amp))
                }, style: LU_CURVE_THIN, width: 1.6, color: accent)
                labelAt("in", x: 16, yDown: bounds.height - 8)
                labelAt("out", x: bounds.width - 18, yDown: bounds.height - 8)
            }
            let input = sin(phase)
            prim.mark(n(CGPoint(x: (input + 1) / 2, y: (shape(input) + 1) / 2)), kind: LU_MARK_GLOW, size: 4,
                      color: with(white, highlight: 0))
            labelAt(String(format: "drive %.1f", drive), x: bounds.midX, yDown: bounds.height - 8)

        case .velocity:
            let curve = { (x: Double) in LumenCurveMath.velocity(x, bend: self.velocityBend) }
            prim.curve((0...64).map { k -> SIMD2<Float> in
                let x = Double(k) / 64
                return n(CGPoint(x: x, y: curve(x)))
            }, style: LU_CURVE_LINE, width: 2.4, color: accent)
            let dragging: Bool = { if case .velocity = drag { return true }; return false }()
            prim.mark(n(CGPoint(x: 0.5, y: curve(0.5))), kind: LU_MARK_DOT, size: 6.5,
                      color: with(accent, highlight: dragging ? 1 : 0))
            for hit in hits {
                let fade = Float(max(0, 1 - hit.age / 1.2))
                let out = curve(hit.input)
                let at = n(CGPoint(x: hit.input, y: out))
                prim.mark(at, kind: LU_MARK_GLOW, size: 3.5 + 2 * fade, color: with(white * fade, highlight: 0))
                prim.stem(n(CGPoint(x: hit.input, y: 0)), at)
                prim.stem(at, n(CGPoint(x: 0, y: out)))
            }
            let word = velocityBend > 0.08 ? "Soft" : (velocityBend < -0.08 ? "Hard" : "Linear")
            labelAt(word, x: bounds.midX, yDown: bounds.height - 9)

        case .spring:
            let duration = 2.0
            let response = { (t: Double) in
                LumenCurveMath.springResponse(t, stiffness: self.stiffness, damping: self.damping)
            }
            // y 0...1 maps to the lower 80 % and an overshoot room above
            let base = 0.12, top = 0.72
            prim.curve([n(CGPoint(x: 0, y: top)), n(CGPoint(x: 1, y: top))], style: LU_CURVE_THIN, width: 1,
                       color: SIMD4<Float>(label.x, label.y, label.z, 0.3))
            prim.curve((0...96).map { k -> SIMD2<Float> in
                let t = Double(k) / 96 * duration
                return n(CGPoint(x: Double(k) / 96, y: base + (top - base) * response(t)))
            }, style: LU_CURVE_LINE, width: 2.4, color: accent)
            let loop = clock.truncatingRemainder(dividingBy: 2.6)
            let v = showsPreview && !reduceMotion ? (loop < 2.2 ? response(loop) : 1) : 1
            let boxX = plot.maxX + (bounds.width - plot.maxX) * 0.5
            let y = plot.maxY - (base + (top - base) * v) * plot.height
            prim.mark(c(CGPoint(x: boxX, y: y)), kind: LU_MARK_BOX, size: 11, color: with(accent, highlight: 0))
            labelAt(String(format: "stiffness %.0f   damping %.2f", stiffness, damping), x: bounds.midX,
                    yDown: bounds.height - 8)

        case .pen:
            gridX = 8; gridY = 6
            var samples: [CGPoint] = []
            let anchors = penAnchors
            let spans = isPathClosed ? anchors.count : anchors.count - 1
            if anchors.count > 1 {
                for i in 0..<spans {
                    let a = anchors[i], b = anchors[(i + 1) % anchors.count]
                    let p0 = a.point
                    let p1 = CGPoint(x: a.point.x + a.handle.dx, y: a.point.y + a.handle.dy)
                    let p2 = CGPoint(x: b.point.x - b.handle.dx, y: b.point.y - b.handle.dy)
                    let p3 = b.point
                    for k in 0..<20 {
                        let t = CGFloat(k) / 20, u = 1 - t
                        samples.append(CGPoint(x: u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x,
                                               y: u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y))
                    }
                }
                if !isPathClosed, let last = anchors.last { samples.append(last.point) }
            }
            if samples.count > 1 {
                prim.curve(samples.map(n), style: isPathClosed ? LU_CURVE_CLOSED : LU_CURVE_DASHED, width: 2, color: accent)
            }
            for (index, anchor) in anchors.enumerated() {
                let open = index == 0 && !isPathClosed
                prim.mark(n(anchor.point), kind: LU_MARK_SQUARE, size: 4, color: with(accent, highlight: open ? 1 : 0))
            }
            if anchors.indices.contains(selected), !isPathClosed {
                let a = anchors[selected]
                if a.handle.dx != 0 || a.handle.dy != 0 {
                    let out = n(CGPoint(x: a.point.x + a.handle.dx, y: a.point.y + a.handle.dy))
                    let inP = n(CGPoint(x: a.point.x - a.handle.dx, y: a.point.y - a.handle.dy))
                    prim.stem(inP, out)
                    prim.mark(out, kind: LU_MARK_HANDLE, size: 3, color: with(label, highlight: 1))
                    prim.mark(inP, kind: LU_MARK_HANDLE, size: 3, color: with(label, highlight: 1))
                }
            }
            if anchors.isEmpty { labelAt("Click to start a path", x: bounds.midX, yDown: bounds.midY) }
        }

        labels.update(texts: texts, centers: centers, canvasSize: bounds.size, fontSize: 10, scale: scale)

        var info = LUCurveEditorInfo()
        info.frame = SIMD4<Float>(Float(plot.minX - halfW), Float(halfH - plot.maxY), Float(plot.width), Float(plot.height))
        info.labelRect = labels.centeredRect
        withUnsafeMutableBytes(of: &info.curves) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for (index, curve) in prim.curves.enumerated() {
                slots[index] = SIMD4<Float>(Float(curve.first), Float(curve.count), Float(curve.style), curve.width)
            }
        }
        withUnsafeMutableBytes(of: &info.curveColors) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for (index, curve) in prim.curves.enumerated() { slots[index] = curve.color }
        }
        withUnsafeMutableBytes(of: &info.marks) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for (index, mark) in prim.marks.enumerated() { slots[index] = mark.0 }
        }
        withUnsafeMutableBytes(of: &info.markColors) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for (index, mark) in prim.marks.enumerated() { slots[index] = mark.1 }
        }
        withUnsafeMutableBytes(of: &info.stems) { raw in
            let slots = raw.bindMemory(to: SIMD4<Float>.self)
            for (index, stem) in prim.stems.enumerated() { slots[index] = stem }
        }
        info.gridX = gridX
        info.gridY = gridY
        info.diagonal = diagonal
        info.dashPhase = Float(reduceMotion ? 0 : (clock * 22).truncatingRemainder(dividingBy: 1100))
        info.curveCount = Int32(prim.curves.count)
        info.markCount = Int32(prim.marks.count)
        info.stemCount = Int32(prim.stems.count)
        info.hasLabels = labels.texture != nil && !texts.isEmpty ? 1 : 0
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUCurveEditorInfo>.stride, index: 1)

        var points = prim.points
        if points.isEmpty { points = [.zero] }
        points.withUnsafeBytes { raw in
            encoder.setFragmentBytes(raw.baseAddress!, length: min(raw.count, Self.maxPoints * MemoryLayout<SIMD2<Float>>.stride),
                                     index: 2)
        }
        encoder.setFragmentTexture(labels.texture ?? LumenTextMask.empty, index: 0)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 300, height: 200) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 300, height: 200) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    private func setupAccessibilityText() {
        let name: String
        switch variant {
        case .easing: name = "Easing curve"
        case .spline: name = "Curve"
        case .toneCurve: name = "Tone curve"
        case .automation: name = "Automation"
        case .waveshaper: name = "Waveshaper"
        case .velocity: name = "Velocity curve"
        case .spring: name = "Spring"
        case .pen: name = "Path"
        }
        #if canImport(UIKit)
        accessibilityLabel = name
        #else
        setAccessibilityLabel(name)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenCurveEditorView {
    private func setupPlatform() {
        isAccessibilityElement = true
        setupAccessibilityText()
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        addGestureRecognizer(doubleTap)
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        doubleTap(at: recognizer.location(in: self))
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
        pressEnded()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressEnded()
    }
}
#else
extension LumenCurveEditorView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setupAccessibilityText()
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2 {
            doubleTap(at: point)
            return
        }
        pressBegan(at: point)
    }

    public override func mouseDragged(with event: NSEvent) {
        pressMoved(to: convert(event.locationInWindow, from: nil))
    }

    public override func mouseUp(with event: NSEvent) {
        pressEnded()
    }
}
#endif
