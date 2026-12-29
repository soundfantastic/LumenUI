import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A Metal-drawn piano keyboard. Pressed keys dip and glow by velocity, and
/// a soft light above the key fades out after release. Multi-touch on iOS:
/// every finger plays, sliding glides across keys. The further down the key
/// you press, the louder (velocity). Notes from elsewhere (MIDI input) can be
/// shown with `noteOn(_:velocity:)` / `noteOff(_:)`.
public final class LumenPianoView: LumenControlView {

    /// MIDI note of the leftmost key; moved down to a white key if needed.
    public var lowestNote = 48 {
        didSet { normalizeRange() }
    }

    /// Number of keys (up to 88); extended so the range ends on a white key.
    public var keyCount = 25 {
        didSet { normalizeRange() }
    }

    /// Pitch classes (0 = C … 11 = B) marked with a dot, e.g. a scale.
    public var scale: Set<Int> = [] {
        didSet { guard scale != oldValue else { return }; setNeedsRender() }
    }
    /// Pitch class marked with a brighter dot.
    public var root: Int? {
        didSet { guard root != oldValue else { return }; setNeedsRender() }
    }

    public var onNoteOn: ((_ note: Int, _ velocity: Float) -> Void)?
    public var onNoteOff: ((_ note: Int) -> Void)?

    /// Notes held by touch, mouse or `noteOn`.
    public var activeNotes: Set<Int> { Set(touchNotes.values).union(externalNotes.keys) }

    public override var fragmentFunctionName: String { style.pianoFragment }

    // MARK: Keys

    static let whitePosition = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
    static let whiteSemitone = [0, 2, 4, 5, 7, 9, 11]
    static let maxKeys = Int(LU_PIANO_MAX_KEYS)
    static let blackHeight: CGFloat = 0.62

    static func isBlack(_ note: Int) -> Bool {
        [1, 3, 6, 8, 10].contains(((note % 12) + 12) % 12)
    }

    static func whiteIndex(_ note: Int) -> Int { (note / 12) * 7 + whitePosition[note % 12] }
    static func whiteNote(_ white: Int) -> Int { (white / 7) * 12 + whiteSemitone[white % 7] }
    static func hasBlackAfter(_ white: Int) -> Bool { [0, 1, 3, 4, 5].contains(white % 7) }

    private var highestNote: Int { lowestNote + keyCount - 1 }
    private var whiteCount: Int { (lowestNote...highestNote).filter { !Self.isBlack($0) }.count }

    private var normalizing = false

    private func normalizeRange() {
        guard !normalizing else { return }
        normalizing = true
        lowestNote = min(max(lowestNote, 0), 127)
        if Self.isBlack(lowestNote) { lowestNote -= 1 }
        keyCount = min(max(keyCount, 1), Self.maxKeys)
        while Self.isBlack(lowestNote + keyCount - 1) && keyCount < Self.maxKeys { keyCount += 1 }
        keyCount = min(keyCount, 128 - lowestNote)
        normalizing = false
        resetKeyState()
        setNeedsRender()
    }

    // MARK: State

    private var glow: [Float] = []
    private var velocity: [Float] = []
    private var down: [Float] = []
    private var touchNotes: [ObjectIdentifier: Int] = [:]
    private var externalNotes: [Int: Float] = [:]
    private var lastTime: CFTimeInterval = 0

    private func resetKeyState() {
        glow = Array(repeating: 0, count: keyCount)
        velocity = Array(repeating: 0, count: keyCount)
        down = Array(repeating: 0, count: keyCount)
    }

    private func slot(_ note: Int) -> Int? {
        let s = note - lowestNote
        return s >= 0 && s < keyCount && s < glow.count ? s : nil
    }

    override func dragHold(at start: CGPoint) -> DragHold { .all }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        resetKeyState()
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        resetKeyState()
        setupPlatform()
    }

    // MARK: Notes

    /// Shows a note as held (for MIDI input); doesn't call `onNoteOn`.
    public func noteOn(_ note: Int, velocity: Float = 0.8) {
        externalNotes[note] = velocity
        light(note, velocity: velocity)
    }

    /// Releases a note shown with `noteOn`.
    public func noteOff(_ note: Int) {
        externalNotes[note] = nil
        setNeedsRender()
    }

    /// Releases every note shown with `noteOn`.
    public func allNotesOff() {
        externalNotes.removeAll()
        setNeedsRender()
    }

    private func light(_ note: Int, velocity v: Float) {
        guard let s = slot(note) else { return }
        glow[s] = 1
        velocity[s] = v
        setNeedsRender()
        updateAccessibility()
    }

    private func press(_ note: Int, velocity v: Float) {
        light(note, velocity: v)
        onNoteOn?(note, v)
    }

    private func release(_ note: Int) {
        onNoteOff?(note)
        setNeedsRender()
        updateAccessibility()
    }

    // MARK: Geometry (top-down view coordinates)

    private var topInset: CGFloat { max(bounds.height * 0.08, 4) }

    /// The key at `point` and the velocity from how far down the key it is.
    func key(at point: CGPoint) -> (note: Int, velocity: Float)? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let left: CGFloat = 1
        let whiteWidth = (bounds.width - 2) / CGFloat(max(whiteCount, 1))
        let keysHeight = max(bounds.height - topInset - 1, 1)
        let y = max(point.y - topInset, 0)
        let baseWhite = Self.whiteIndex(lowestNote)
        let white = min(max(Int(floor((point.x - left) / whiteWidth)), 0), whiteCount - 1)

        if y < keysHeight * Self.blackHeight {
            for candidate in [white - 1, white] where candidate >= 0 && candidate < whiteCount - 1 {
                guard Self.hasBlackAfter(baseWhite + candidate) else { continue }
                let note = Self.whiteNote(baseWhite + candidate) + 1
                let centerX = left + CGFloat(candidate + 1) * whiteWidth
                if abs(point.x - centerX) <= whiteWidth * 0.31, slot(note) != nil {
                    let v = Float(y / (keysHeight * Self.blackHeight))
                    return (note, min(max(v, 0.15), 1))
                }
            }
        }
        let note = Self.whiteNote(baseWhite + white)
        guard slot(note) != nil else { return nil }
        return (note, min(max(Float(y / keysHeight), 0.15), 1))
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        let held = activeNotes
        var moving = false
        for s in 0..<glow.count {
            let isHeld = held.contains(lowestNote + s)
            let target: Float = isHeld ? 1 : 0
            if reduceMotion {
                down[s] = target
                if !isHeld { glow[s] = 0 }
                continue
            }
            down[s] += (target - down[s]) * Float(1 - exp(-dt * 40))
            if abs(target - down[s]) < 0.003 { down[s] = target } else { moving = true }
            if !isHeld && glow[s] > 0 {
                glow[s] = max(glow[s] - Float(dt) * 1.8 * max(glow[s], 0.3), 0)
                if glow[s] < 0.003 { glow[s] = 0 } else { moving = true }
            }
        }
        if !moving { lastTime = 0 }
        return base || moving
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        var info = LUPianoInfo()
        info.lowestNote = Int32(lowestNote)
        info.keyCount = Int32(min(keyCount, glow.count))
        info.whiteCount = Int32(whiteCount)
        info.blackHeight = Float(Self.blackHeight)
        info.topInset = Float(topInset)
        withUnsafeMutableBytes(of: &info.keys) { raw in
            let keys = raw.bindMemory(to: SIMD4<Float>.self)
            for s in 0..<min(glow.count, Self.maxKeys) {
                let pc = (lowestNote + s) % 12
                let mark: Float = pc == root ? 2 : (scale.contains(pc) ? 1 : 0)
                keys[s] = SIMD4<Float>(glow[s], velocity[s], down[s], mark)
            }
        }
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUPianoInfo>.stride, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 140) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 140) }
    public override var isFlipped: Bool { true }
    #endif

    // MARK: Accessibility

    static func name(of note: Int) -> String {
        let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
        return names[((note % 12) + 12) % 12] + "\(note / 12 - 1)"
    }

    private func updateAccessibility() {
        let held = activeNotes.sorted().map(Self.name(of:)).joined(separator: ", ")
        let range = "\(Self.name(of: lowestNote)) to \(Self.name(of: highestNote))"
        #if canImport(UIKit)
        accessibilityValue = held.isEmpty ? range : held
        #else
        setAccessibilityValue(held.isEmpty ? range : held)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenPianoView {
    private func setupPlatform() {
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityLabel = "Piano keyboard"
        // VoiceOver users can play it directly.
        accessibilityTraits = .allowsDirectInteraction
        updateAccessibility()
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEnabled else { return }
        for touch in touches {
            guard let key = key(at: touch.location(in: self)) else { continue }
            touchNotes[ObjectIdentifier(touch)] = key.note
            press(key.note, velocity: key.velocity)
        }
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard let current = touchNotes[id], let key = key(at: touch.location(in: self)), key.note != current else { continue }
            touchNotes[id] = key.note
            if !touchNotes.values.contains(current) { release(current) }
            press(key.note, velocity: key.velocity)
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let note = touchNotes.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            if !touchNotes.values.contains(note) { release(note) }
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
#else
extension LumenPianoView {
    private static let mouseID = ObjectIdentifier(NSEvent.self)

    private func setupPlatform() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Piano keyboard")
        updateAccessibility()
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        guard isEnabled, let key = key(at: convert(event.locationInWindow, from: nil)) else { return }
        touchNotes[Self.mouseID] = key.note
        press(key.note, velocity: key.velocity)
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let current = touchNotes[Self.mouseID],
              let key = key(at: convert(event.locationInWindow, from: nil)), key.note != current else { return }
        touchNotes[Self.mouseID] = key.note
        release(current)
        press(key.note, velocity: key.velocity)
    }

    public override func mouseUp(with event: NSEvent) {
        guard let note = touchNotes.removeValue(forKey: Self.mouseID) else { return }
        release(note)
    }
}
#endif
