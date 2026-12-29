import Foundation
import Metal
import CoreText
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Renders single lines of text with Metal into one r8 texture, one cell per line,
/// stacked top to bottom. Each line is left aligned in its cell with
/// `padding` points of space, so shaders can place, rotate or squash every
/// line on its own (`lu_textCell`). Redrawn only when the input changes.
final class LumenTextAtlas {

    private(set) var texture: MTLTexture?
    /// Cell size in points (all cells are the same size).
    private(set) var cellSize: CGSize = .zero
    /// Typographic width of each line in points.
    private(set) var widths: [CGFloat] = []
    private(set) var count = 0

    let padding: CGFloat = 2

    private struct Key: Equatable {
        let texts: [String]
        let fontSize: CGFloat
        let scale: CGFloat
        let weight: CGFloat
    }

    private var key: Key? = nil

    static func font(size: CGFloat, weight: CGFloat) -> CTFont {
        LumenFont(size: size, weight: weight).ctFont
    }

    /// Widths of `texts` without drawing them, for layout.
    static func measure(_ texts: [String], fontSize: CGFloat, weight: CGFloat = 0.23) -> [CGFloat] {
        let ctFont = font(size: fontSize, weight: weight)
        return texts.map { text in
            let attributed = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): ctFont
            ])
            return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
        }
    }

    func update(texts: [String], fontSize: CGFloat, scale: CGFloat, weight: CGFloat = 0.23) {
        let newKey = Key(texts: texts, fontSize: fontSize, scale: scale, weight: weight)
        guard newKey != key || texture == nil else { return }
        key = newKey

        guard !texts.isEmpty, fontSize > 0, scale > 0 else {
            texture = nil
            cellSize = .zero
            widths = []
            count = 0
            return
        }

        let font = LumenFont(size: fontSize, weight: weight)
        let lines = texts.map { LumenTextLine($0, font: font) }
        let ctFont = font.ctFont
        let ascent = CTFontGetAscent(ctFont)
        let descent = CTFontGetDescent(ctFont)
        widths = lines.map(\.width)

        let cellPixelWidth = max(Int(ceil(((widths.max() ?? 0) + 2 * padding) * scale)), 1)
        let cellPixelHeight = max(Int(ceil((ascent + descent + 2 * padding) * scale)), 1)
        let pixelHeight = cellPixelHeight * texts.count
        guard pixelHeight <= 16_384, cellPixelWidth <= 16_384 else { return }
        cellSize = CGSize(width: CGFloat(cellPixelWidth) / scale, height: CGFloat(cellPixelHeight) / scale)

        let totalHeight = CGFloat(pixelHeight) / scale
        let draws = lines.enumerated().map { index, line -> LumenTextDraw in
            // Cell `index` is the index-th from the top.
            let cellBottom = totalHeight - CGFloat(index + 1) * cellSize.height
            let baseline = ((cellBottom + (cellSize.height - ascent - descent) * 0.5 + descent) * scale).rounded() / scale
            return LumenTextDraw(line: line, x: padding, baseline: totalHeight - baseline)
        }
        texture = LumenGlyphCache.shared.renderMask(draws, pixelWidth: cellPixelWidth, pixelHeight: pixelHeight,
                                                    scale: scale, reusing: texture)
        count = texts.count
    }
}
