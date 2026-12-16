import Foundation
import CoreGraphics

// Value types edited by `LumenCurveEditorView`, with the maths behind each
// curve so apps can use the result directly.

/// A cubic-Bézier timing curve from (0, 0) to (1, 1), like CSS `cubic-bezier`.
public struct LumenEasing: Equatable, Sendable {
    public var x1: Double
    public var y1: Double
    public var x2: Double
    public var y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = min(max(x1, 0), 1)
        self.y1 = y1
        self.x2 = min(max(x2, 0), 1)
        self.y2 = y2
    }

    public static let linear = LumenEasing(0, 0, 1, 1)
    public static let ease = LumenEasing(0.25, 0.1, 0.25, 1)
    public static let easeIn = LumenEasing(0.42, 0, 1, 1)
    public static let easeOut = LumenEasing(0, 0, 0.58, 1)
    public static let easeInOut = LumenEasing(0.42, 0, 0.58, 1)
    public static let overshoot = LumenEasing(0.34, 1.56, 0.64, 1)

    static func bezier(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
    }

    /// Point on the curve at parameter t.
    public func point(at t: Double) -> CGPoint {
        CGPoint(x: Self.bezier(x1, x2, t), y: Self.bezier(y1, y2, t))
    }

    /// Eased progress for time x in 0...1.
    public func value(at x: Double) -> Double {
        let x = min(max(x, 0), 1)
        var lo = 0.0, hi = 1.0
        for _ in 0..<32 {
            let mid = (lo + hi) / 2
            if Self.bezier(x1, x2, mid) < x { lo = mid } else { hi = mid }
        }
        return Self.bezier(y1, y2, (lo + hi) / 2)
    }
}

/// Tone curves: one master curve and one per color channel. Points are
/// normalized (0...1, y up), sorted by x, first at x = 0 and last at x = 1.
public struct LumenToneCurves: Equatable, Sendable {
    public enum Channel: Int, CaseIterable, Sendable {
        case rgb, red, green, blue
    }

    public static let identity = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)]

    public var rgb: [CGPoint] = identity
    public var red: [CGPoint] = identity
    public var green: [CGPoint] = identity
    public var blue: [CGPoint] = identity

    public init(rgb: [CGPoint] = identity, red: [CGPoint] = identity,
                green: [CGPoint] = identity, blue: [CGPoint] = identity) {
        self.rgb = rgb
        self.red = red
        self.green = green
        self.blue = blue
    }

    public subscript(channel: Channel) -> [CGPoint] {
        get {
            switch channel {
            case .rgb: rgb
            case .red: red
            case .green: green
            case .blue: blue
            }
        }
        set {
            switch channel {
            case .rgb: rgb = newValue
            case .red: red = newValue
            case .green: green = newValue
            case .blue: blue = newValue
            }
        }
    }

    /// Output for an input in 0...1 on one channel (smooth through the points).
    public func value(_ x: Double, channel: Channel) -> Double {
        LumenCurveMath.smoothValue(self[channel], at: x)
    }
}

/// A breakpoint in an automation lane. `bend` curves the segment that
/// starts here: 0 is straight, positive eases in, negative eases out.
public struct LumenAutomationPoint: Equatable, Sendable {
    public var time: Double
    public var value: Double
    public var bend: Double

    public init(time: Double, value: Double, bend: Double = 0) {
        self.time = min(max(time, 0), 1)
        self.value = min(max(value, 0), 1)
        self.bend = min(max(bend, -0.95), 0.95)
    }
}

/// An anchor of a pen path: a point and its symmetric curve handle, normalized (y up).
public struct LumenPenAnchor: Equatable, Sendable {
    public var point: CGPoint
    public var handle: CGVector

    public init(_ point: CGPoint, handle: CGVector = .zero) {
        self.point = point
        self.handle = handle
    }
}

/// The curves' formulas.
public enum LumenCurveMath {

    /// Waveshaper transfer: soft clipping that hardens with `drive`.
    public static func waveshape(_ x: Double, drive: Double) -> Double {
        let d = max(drive, 0.05)
        return tanh(x * d) / tanh(d)
    }

    /// Velocity response for input 0...1: bend > 0 is softer (louder for light
    /// touches), bend < 0 harder.
    public static func velocity(_ x: Double, bend: Double) -> Double {
        let x = min(max(x, 0), 1)
        let b = min(max(bend, -1), 1)
        return b >= 0 ? pow(x, 1 / (1 + b * 2.5)) : pow(x, 1 - b * 2.5)
    }

    /// Step response of a spring from 0 to 1 after `time` seconds.
    /// `damping` is the damping ratio (below 1 overshoots).
    public static func springResponse(_ time: Double, stiffness: Double, damping: Double) -> Double {
        let omega = sqrt(max(stiffness, 1))
        let zeta = max(damping, 0.01)
        let t = max(time, 0)
        if zeta < 1 {
            let wd = omega * sqrt(1 - zeta * zeta)
            return 1 - exp(-zeta * omega * t) * (cos(wd * t) + zeta * omega / wd * sin(wd * t))
        }
        return 1 - exp(-omega * t) * (1 + omega * t)
    }

    /// Value of one automation segment at fraction f (0...1).
    static func bent(_ f: Double, bend: Double) -> Double {
        let f = min(max(f, 0), 1)
        return bend >= 0 ? pow(f, 1 + bend * 3) : 1 - pow(1 - f, 1 - bend * 3)
    }

    /// Value of an automation lane at time 0...1.
    public static func automationValue(_ points: [LumenAutomationPoint], at time: Double) -> Double {
        guard let first = points.first else { return 0 }
        if time <= first.time { return first.value }
        for (a, b) in zip(points, points.dropFirst()) where time <= b.time {
            let f = (time - a.time) / max(b.time - a.time, 1e-9)
            return a.value + (b.value - a.value) * bent(f, bend: a.bend)
        }
        return points.last?.value ?? 0
    }

    /// Catmull-Rom samples through the points (sorted by x), `perSegment` per span.
    static func catmullRom(_ points: [CGPoint], perSegment: Int) -> [CGPoint] {
        guard points.count > 1 else { return points }
        var result: [CGPoint] = []
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            for k in 0..<perSegment {
                let t = CGFloat(k) / CGFloat(perSegment)
                let t2 = t * t, t3 = t2 * t
                func spline(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
                    0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
                }
                result.append(CGPoint(x: spline(p0.x, p1.x, p2.x, p3.x), y: spline(p0.y, p1.y, p2.y, p3.y)))
            }
        }
        result.append(points[points.count - 1])
        return result
    }

    /// y at x on the smooth curve through points sorted by x, clamped to 0...1.
    static func smoothValue(_ points: [CGPoint], at x: Double) -> Double {
        guard points.count > 1 else { return points.first.map { Double($0.y) } ?? x }
        let samples = catmullRom(points, perSegment: 16)
        if x <= Double(samples[0].x) { return Double(samples[0].y) }
        for (a, b) in zip(samples, samples.dropFirst()) where x <= Double(b.x) {
            let f = (x - Double(a.x)) / max(Double(b.x - a.x), 1e-9)
            return min(max(Double(a.y) + Double(b.y - a.y) * f, 0), 1)
        }
        return Double(samples.last!.y)
    }
}
