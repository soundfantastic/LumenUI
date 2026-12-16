import Foundation
import Metal
import CoreText
import CoreGraphics
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Renders single lines of text into one r8 texture, one cell per line,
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
    private var key = ""

    static func font(size: CGFloat, weight: CGFloat) -> CTFont {
        #if canImport(UIKit)
        return UIFont.systemFont(ofSize: size, weight: UIFont.Weight(rawValue: weight)) as CTFont
        #else
        return NSFont.systemFont(ofSize: size, weight: NSFont.Weight(rawValue: weight)) as CTFont
        #endif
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
        let newKey = "\(texts.joined(separator: "\u{1F}"))|\(fontSize)|\(scale)|\(weight)"
        guard newKey != key || texture == nil else { return }
        key = newKey

        guard !texts.isEmpty, fontSize > 0, scale > 0 else {
            texture = nil
            cellSize = .zero
            widths = []
            count = 0
            return
        }

        let ctFont = Self.font(size: fontSize, weight: weight)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let lines = texts.map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attributes)) }
        let ascent = CTFontGetAscent(ctFont)
        let descent = CTFontGetDescent(ctFont)
        widths = lines.map { CGFloat(CTLineGetTypographicBounds($0, nil, nil, nil)) }

        let cellPixelWidth = max(Int(ceil(((widths.max() ?? 0) + 2 * padding) * scale)), 1)
        let cellPixelHeight = max(Int(ceil((ascent + descent + 2 * padding) * scale)), 1)
        let pixelHeight = cellPixelHeight * texts.count
        guard pixelHeight <= 16_384, cellPixelWidth <= 16_384 else { return }
        cellSize = CGSize(width: CGFloat(cellPixelWidth) / scale, height: CGFloat(cellPixelHeight) / scale)

        var pixels = [UInt8](repeating: 0, count: cellPixelWidth * pixelHeight)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: cellPixelWidth, height: pixelHeight,
                                          bitsPerComponent: 8, bytesPerRow: cellPixelWidth,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setAllowsAntialiasing(true)
            context.setShouldAntialias(true)
            context.setAllowsFontSmoothing(false)
            context.setShouldSmoothFonts(false)
            context.scaleBy(x: scale, y: scale)
            context.textMatrix = .identity
            let totalHeight = CGFloat(pixelHeight) / scale
            for (index, line) in lines.enumerated() {
                // Cell `index` is the index-th from the top; CG's y axis points up.
                let cellBottom = totalHeight - CGFloat(index + 1) * cellSize.height
                let baseline = ((cellBottom + (cellSize.height - ascent - descent) * 0.5 + descent) * scale).rounded() / scale
                context.textPosition = CGPoint(x: padding, y: baseline)
                CTLineDraw(line, context)
            }
            return true
        }
        guard drawn else { return }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                  width: cellPixelWidth, height: pixelHeight,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        let newTexture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        newTexture?.replace(region: MTLRegionMake2D(0, 0, cellPixelWidth, pixelHeight), mipmapLevel: 0,
                            withBytes: pixels, bytesPerRow: cellPixelWidth)
        texture = newTexture
        count = texts.count
    }
}
