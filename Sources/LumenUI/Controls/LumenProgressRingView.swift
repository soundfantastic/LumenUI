import Foundation
import Metal
import CoreText
import CoreGraphics
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Circular progress indicator rendered by `lumen_progress_fragment`.
/// Determinate: an arc from the top that glides to new values, with a
/// glowing tip and an optional percentage in the middle. Indeterminate:
/// a comet that circles with a breathing tail.
/// Digits are rasterized once into a small atlas; the shader composes the
/// percentage every frame, so changing values costs no CPU text work.
/// Usable directly from UIKit / AppKit, or through `LumenProgressRing` in SwiftUI.
public final class LumenProgressRingView: LumenControlView {

    /// 0...1.
    public var value: Double = 0 {
        didSet {
            value = min(max(value, 0), 1)
            if value != oldValue { setNeedsRender() }
        }
    }

    public var isIndeterminate = false {
        didSet { if isIndeterminate != oldValue { setNeedsRender() } }
    }

    /// Ring thickness in points. nil = 12% of the diameter.
    public var lineWidth: CGFloat? {
        didSet { if lineWidth != oldValue { setNeedsRender() } }
    }

    public var showsPercentage = true {
        didSet { if showsPercentage != oldValue { setNeedsRender() } }
    }

    public var label: String = "Progress" {
        didSet {
            #if canImport(UIKit)
            accessibilityLabel = label
            #endif
        }
    }

    /// Displayed value, easing toward `value`.
    public private(set) var displayValue: Double = 0
    private var headAngle: Double = 0
    private var cometTime: Double = 0
    private var lastTime: CFTimeInterval = 0

    // Digit atlas: "0123456789%".
    private static let atlasCharacters = Array("0123456789%")
    private var atlas: MTLTexture?
    private var atlasKey: (fontSize: CGFloat, scale: CGFloat)?
    private var cellSize: CGSize = .zero

    private static let emptyTexture: MTLTexture? = {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 1, height: 1,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor) else { return nil }
        var zero: UInt8 = 0
        texture.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 1)
        return texture
    }()

    public override var fragmentFunctionName: String { style.progressFragment }

    public override func normalizedValue() -> Float { Float(displayValue) }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupAccessibility()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var busy = false

        if reduceMotion {
            displayValue = value
        } else {
            displayValue += (value - displayValue) * (1 - exp(-dt * 7))
            if abs(value - displayValue) < 0.0005 {
                displayValue = value
            } else {
                busy = true
            }
        }

        if isIndeterminate {
            cometTime += dt
            let speed = reduceMotion ? 2.0 : 4.2
            headAngle = (headAngle + dt * speed).truncatingRemainder(dividingBy: 2 * .pi)
            busy = true
        }

        if !busy { lastTime = 0 }
        return base || busy
    }

    // MARK: Digit atlas

    private func updateAtlasIfNeeded(fontSize: CGFloat, scale: CGFloat) {
        if let key = atlasKey, abs(key.fontSize - fontSize) < 0.25, key.scale == scale, atlas != nil {
            return
        }
        atlasKey = (fontSize, scale)

        // '%' is drawn smaller so every glyph fits the same digit-width cell.
        let lines = Self.atlasCharacters.map { character in
            LumenTextLine(String(character), font: LumenFont(size: character == "%" ? fontSize * 0.68 : fontSize,
                                                             weight: 0.3, monospacedDigits: true))
        }
        let widths = lines.map(\.width)
        let ascent = lines.map(\.ascent).max() ?? 0
        let descent = lines.map(\.descent).max() ?? 0

        let cellWidth = ceil(widths.max() ?? fontSize) + 1
        let cellHeight = ceil(ascent + descent) + 2
        cellSize = CGSize(width: cellWidth, height: cellHeight)

        let pixelCellWidth = Int(ceil(cellWidth * scale))
        let pixelHeight = Int(ceil(cellHeight * scale))
        let pixelWidth = pixelCellWidth * Self.atlasCharacters.count
        guard pixelWidth > 0, pixelHeight > 0 else { return }

        let cellStep = CGFloat(pixelCellWidth) / scale
        let height = CGFloat(pixelHeight) / scale
        let draws = lines.enumerated().map { index, line in
            LumenTextDraw(line: line, x: CGFloat(index) * cellStep + (cellStep - widths[index]) * 0.5,
                          baseline: height - descent - 1)
        }
        atlas = LumenGlyphCache.shared.renderMask(draws, pixelWidth: pixelWidth, pixelHeight: pixelHeight,
                                                  scale: scale, reusing: atlas)
        cellSize.width = cellStep
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let diameter = min(bounds.width, bounds.height)
        let thickness = lineWidth ?? max(diameter * 0.12, 2)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1

        var glyphs: [Int32] = []
        let innerDiameter = diameter - 2 * thickness - 4
        if showsPercentage && !isIndeterminate && innerDiameter > 18 {
            updateAtlasIfNeeded(fontSize: max(innerDiameter * 0.26, 7), scale: scale)
            let percent = Int((displayValue * 100).rounded())
            glyphs = String(percent).compactMap { $0.wholeNumberValue }.map(Int32.init) + [10]
        }

        let breathing = 0.5 + 0.5 * sin(cometTime * 1.3)
        var cells = glyphs
        while cells.count < 4 { cells.append(-1) }

        var info = LUProgressInfo(
            lineWidth: Float(thickness),
            indeterminate: isIndeterminate ? 1 : 0,
            headAngle: Float(headAngle),
            tailLength: Float(.pi * (0.45 + 0.75 * breathing)),
            glyphs: (cells[0], cells[1], cells[2], cells[3]),
            glyphCount: Int32(glyphs.count),
            cellWidth: Float(cellSize.width),
            cellHeight: Float(cellSize.height),
            atlasCells: Float(Self.atlasCharacters.count)
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUProgressInfo>.stride, index: 1)
        encoder.setFragmentTexture(glyphs.isEmpty ? Self.emptyTexture : (atlas ?? Self.emptyTexture), index: 0)
    }

    private var accessibilityDescription: String {
        isIndeterminate ? "In progress" : "\(Int((value * 100).rounded()))%"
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
    public override func accessibilityRole() -> NSAccessibility.Role? { .progressIndicator }
    public override func accessibilityLabel() -> String? { label }
    public override func accessibilityValue() -> Any? { isIndeterminate ? nil : NSNumber(value: value) }
    public override func accessibilityValueDescription() -> String? { accessibilityDescription }
    #endif
}
