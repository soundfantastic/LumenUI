import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A guitar (or bass) fretboard drawn by a Metal shader: real fret spacing,
/// inlays, strings that vibrate from the fretted note to the bridge when
/// plucked, and dots for the notes of a scale. Tap a position to pluck it,
/// drag across strings to strum. Show played notes (from pitch detection or
/// MIDI) with `play(note:)` or `pluck(string:fret:)`.
public final class LumenFretboardView: LumenControlView {

    /// MIDI notes of the open strings, lowest first (up to 8). Standard guitar by default.
    public var tuning: [Int] = [40, 45, 50, 55, 59, 64] {
        didSet { resetStrings(); setNeedsRender() }
    }

    /// Frets shown (1...24).
    public var fretCount = 12 {
        didSet { fretCount = min(max(fretCount, 1), 24); setNeedsRender() }
    }

    /// Pitch classes (0 = C … 11 = B) marked on the neck.
    public var scale: Set<Int> = [] {
        didSet { guard scale != oldValue else { return }; setNeedsRender() }
    }
    /// Pitch class drawn as a root.
    public var root: Int? {
        didSet { guard root != oldValue else { return }; setNeedsRender() }
    }

    /// Called when the user plucks a string: string index (0 = lowest), fret, MIDI note.
    public var onPluck: ((_ string: Int, _ fret: Int, _ note: Int) -> Void)?

    public override var fragmentFunctionName: String { style.fretboardFragment }

    static let maxStrings = Int(LU_FRET_MAX_STRINGS)
    static let maxMarks = Int(LU_FRET_MAX_MARKS)

    private struct StringState {
        var amplitude: CGFloat = 0
        var phase: CGFloat = 0
        var fret = 0
    }

    private var strings: [StringState] = []
    private var lastTime: CFTimeInterval = 0
    private var lastStrummed: Int?

    var stringCount: Int { min(tuning.count, Self.maxStrings) }

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        resetStrings()
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        resetStrings()
        setupPlatform()
    }

    private func resetStrings() {
        strings = Array(repeating: StringState(), count: stringCount)
    }

    // MARK: Playing

    /// Makes a string vibrate at a fret (0 = open). Doesn't call `onPluck`.
    public func pluck(string: Int, fret: Int, velocity: CGFloat = 0.9) {
        guard strings.indices.contains(string) else { return }
        strings[string].fret = min(max(fret, 0), fretCount)
        strings[string].amplitude = min(max(velocity, 0.1), 1)
        strings[string].phase = 0
        setNeedsRender()
    }

    /// Shows `note` being played at its lowest-fret position, if it fits.
    public func play(note: Int, velocity: CGFloat = 0.9) {
        guard let position = position(of: note) else { return }
        pluck(string: position.string, fret: position.fret, velocity: velocity)
    }

    /// The lowest-fret position of a note (ties go to the lower string).
    func position(of note: Int) -> (string: Int, fret: Int)? {
        var best: (string: Int, fret: Int)?
        for s in 0..<stringCount {
            let fret = note - tuning[s]
            if fret >= 0 && fret <= fretCount && fret < (best?.fret ?? .max) {
                best = (s, fret)
            }
        }
        return best
    }

    func note(string: Int, fret: Int) -> Int { tuning[string] + fret }

    // MARK: Geometry (top-down view coordinates)

    private var board: CGRect { bounds.insetBy(dx: 3, dy: 3) }
    private var nutWidth: CGFloat { max(board.width * 0.012, 4) }
    private var stringSpacing: CGFloat { board.height / CGFloat(max(stringCount, 1)) }

    private func fretX(_ fret: Int) -> CGFloat {
        let n = Double(max(fretCount, 1))
        let t = (1 - pow(2, -Double(fret) / 12)) / (1 - pow(2, -n / 12))
        return board.minX + nutWidth + CGFloat(t) * (board.width - nutWidth)
    }

    /// String and fret under a point. String 0 (lowest) is at the bottom.
    func position(at point: CGPoint) -> (string: Int, fret: Int)? {
        guard board.insetBy(dx: -4, dy: -4).contains(point), stringCount > 0 else { return nil }
        let fromBottom = Int((board.maxY - point.y) / stringSpacing)
        let string = min(max(fromBottom, 0), stringCount - 1)
        var fret = 0
        if point.x > board.minX + nutWidth {
            fret = fretCount
            for f in 1...fretCount where point.x <= fretX(f) {
                fret = f
                break
            }
        }
        return (string, fret)
    }

    private func userPluck(at point: CGPoint) {
        guard isEnabled, let p = position(at: point) else { return }
        lastStrummed = p.string
        pluck(string: p.string, fret: p.fret)
        onPluck?(p.string, p.fret, note(string: p.string, fret: p.fret))
    }

    private func userDrag(to point: CGPoint) {
        guard isEnabled, let p = position(at: point), p.string != lastStrummed else { return }
        userPluck(at: point)
    }

    // MARK: Animation and rendering

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var moving = false
        for s in strings.indices where strings[s].amplitude > 0 {
            if reduceMotion {
                strings[s].amplitude = 0
                continue
            }
            // Higher and shorter strings ring faster and die sooner (drawn
            // well below their real pitch, which no display could show).
            let shortness = 1 + CGFloat(strings[s].fret) / 24
            let speed = (11 + CGFloat(s) * 1.6) * shortness
            strings[s].phase += CGFloat(dt) * speed * 2 * .pi
            strings[s].amplitude *= CGFloat(exp(-dt * (1.2 + Double(s) * 0.15)))
            if strings[s].amplitude < 0.004 { strings[s].amplitude = 0 } else { moving = true }
        }
        if !moving { lastTime = 0 }
        return base || moving
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        var info = LUFretboardInfo()
        withUnsafeMutableBytes(of: &info.strings) { raw in
            let values = raw.bindMemory(to: SIMD4<Float>.self)
            for (s, state) in strings.enumerated() where s < Self.maxStrings {
                values[s] = SIMD4<Float>(Float(state.amplitude), Float(state.phase), Float(state.fret),
                                         Float(min(state.amplitude * 1.4, 1)))
            }
        }
        var markCount = 0
        withUnsafeMutableBytes(of: &info.marks) { raw in
            let values = raw.bindMemory(to: SIMD4<Float>.self)
            guard !scale.isEmpty else { return }
            for s in 0..<stringCount {
                for f in 0...fretCount where markCount < Self.maxMarks {
                    let pc = note(string: s, fret: f) % 12
                    guard scale.contains(pc) else { continue }
                    values[markCount] = SIMD4<Float>(Float(s), Float(f), pc == root ? 2 : 1, 1)
                    markCount += 1
                }
            }
        }
        info.board = SIMD4<Float>(Float(board.minX - halfW), Float(halfH - board.maxY),
                                  Float(board.width), Float(board.height))
        info.stringCount = Int32(stringCount)
        info.fretCount = Int32(fretCount)
        info.markCount = Int32(markCount)
        info.nutWidth = Float(nutWidth)
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUFretboardInfo>.stride, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 150) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 150) }
    public override var isFlipped: Bool { true }
    #endif
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenFretboardView {
    private func setupPlatform() {
        isAccessibilityElement = true
        accessibilityLabel = "Fretboard"
        accessibilityTraits = .allowsDirectInteraction
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { userPluck(at: touch.location(in: self)) }
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        userDrag(to: touch.location(in: self))
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lastStrummed = nil }
    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lastStrummed = nil }
}
#else
extension LumenFretboardView {
    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Fretboard")
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public override func mouseDown(with event: NSEvent) { userPluck(at: convert(event.locationInWindow, from: nil)) }
    public override func mouseDragged(with event: NSEvent) { userDrag(to: convert(event.locationInWindow, from: nil)) }
    public override func mouseUp(with event: NSEvent) { lastStrummed = nil }
}
#endif
