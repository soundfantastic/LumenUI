import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A strobe tuner drawn by a Metal shader. Feed it the detected pitch;
/// the stripes drift left when flat, right when sharp, faster the further
/// off, and stand still when in tune.
public final class LumenTunerView: LumenControlView {

    /// Detected frequency in Hz; nil when there is no signal.
    public var frequency: Double? {
        didSet { updateTarget(); setNeedsRender() }
    }

    /// Frequency of A4.
    public var reference: Double = 440 {
        didSet { updateTarget(); setNeedsRender() }
    }

    /// MIDI notes to tune to (e.g. guitar strings); empty for chromatic.
    public var targets: [Int] = [] {
        didSet { updateTarget(); setNeedsRender() }
    }

    /// Deviation (cents) that counts as in tune.
    public var tolerance: Double = 2

    /// The note being tuned to and the deviation in cents, while there is a signal.
    public private(set) var note: Int?
    public private(set) var cents: Double = 0

    public override var fragmentFunctionName: String { style.tunerFragment }

    private var shownCents: Double = 0
    private var offset: Double = 0
    private var inTuneAmount: Float = 0
    private var signal: Float = 0
    private var lastNote: Int?
    private var lastTime: CFTimeInterval = 0
    private let noteMask = LumenTextMask()
    private let centsMask = LumenTextMask()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        centsMask.weight = 0.23
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        centsMask.weight = 0.23
        setupPlatform()
    }

    // MARK: Pitch

    /// Fractional MIDI note of a frequency.
    static func midi(of frequency: Double, reference: Double) -> Double {
        69 + 12 * log2(frequency / reference)
    }

    static func name(of note: Int) -> String {
        let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
        return names[((note % 12) + 12) % 12] + "\(note / 12 - 1)"
    }

    private func updateTarget() {
        guard let frequency, frequency > 0 else {
            note = nil
            updateAccessibility()
            return
        }
        let m = Self.midi(of: frequency, reference: reference)
        let target = targets.min(by: { abs(Double($0) - m) < abs(Double($1) - m) }) ?? Int(m.rounded())
        note = target
        cents = min(max((m - Double(target)) * 100, -50), 50)
        updateAccessibility()
    }

    var isInTune: Bool { note != nil && abs(cents) <= tolerance }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        let k = Float(1 - exp(-dt * 10))
        signal += ((note != nil ? 1 : 0) - signal) * k
        inTuneAmount += ((isInTune ? 1 : 0) - inTuneAmount) * k
        shownCents += ((note != nil ? cents : 0) - shownCents) * Double(k)
        if note != nil { lastNote = note }
        if !reduceMotion {
            // Points per second: a stripe passes in about a second at 10 cents.
            offset += shownCents * 2.8 * dt
            offset = offset.truncatingRemainder(dividingBy: 28 * 64)
        }
        let settled = note == nil && signal < 0.01
        if settled { lastTime = 0 }
        return base || !settled
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let w = bounds.width
        let h = bounds.height
        let strobeHeight = h * 0.42
        let strobe = CGRect(x: -w * 0.5 + 30, y: h * 0.5 - 14 - strobeHeight, width: max(w - 60, 10), height: strobeHeight)

        let shown = note ?? lastNote
        let noteSize = min(max(h * 0.2, 14), 40)
        noteMask.update(text: shown.map(Self.name(of:)) ?? "–", fontSize: noteSize, scale: scale)
        let centsText = note == nil ? "" : String(format: "%+.1f cents", cents)
        centsMask.update(text: centsText, fontSize: min(max(h * 0.08, 10), 15), scale: scale)

        let textY = strobe.minY - (h * 0.5 + strobe.minY) * 0.5
        var noteRect = noteMask.centeredRect
        noteRect.x = Float(-noteMask.size.width - 6)
        noteRect.y += Float(textY)
        var centsRect = centsMask.centeredRect
        centsRect.x = 4
        centsRect.y += Float(textY)

        var info = LUTunerInfo()
        info.strobe = SIMD4<Float>(Float(strobe.minX), Float(strobe.minY), Float(strobe.width), Float(strobe.height))
        info.noteRect = noteRect
        info.centsRect = centsRect
        info.tuneColor = style.successColor
        info.offset = Float(offset)
        info.cents = Float(shownCents)
        info.inTune = inTuneAmount
        info.signal = signal
        info.hasNote = noteMask.texture != nil ? 1 : 0
        info.hasCents = centsMask.texture != nil ? 1 : 0
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUTunerInfo>.stride, index: 1)
        encoder.setFragmentTexture(noteMask.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(centsMask.texture ?? LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 170) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 170) }
    #endif

    // MARK: Accessibility

    private func updateAccessibility() {
        let value: String
        if let note {
            value = isInTune ? "\(Self.name(of: note)), in tune"
                : String(format: "%@, %.0f cents %@", Self.name(of: note), abs(cents), cents < 0 ? "flat" : "sharp")
        } else {
            value = "No signal"
        }
        #if canImport(UIKit)
        accessibilityValue = value
        #else
        setAccessibilityValue(value)
        #endif
    }

    private func setupPlatform() {
        #if canImport(UIKit)
        isAccessibilityElement = true
        accessibilityLabel = "Tuner"
        accessibilityTraits = .updatesFrequently
        #else
        setAccessibilityElement(true)
        setAccessibilityRole(.levelIndicator)
        setAccessibilityLabel("Tuner")
        #endif
        updateAccessibility()
    }
}
