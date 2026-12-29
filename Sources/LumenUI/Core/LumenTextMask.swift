import Foundation
@preconcurrency import Metal
import CoreText
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Renders one line of text into a tight r8 coverage texture with Metal
/// (see `LumenGlyphCache`).
/// Shaders sample it with `lu_sampleMask` and tint, warp or glow it freely.
/// The texture is only redrawn when the text, font size or scale changes.
final class LumenTextMask {

    private(set) var texture: MTLTexture?
    /// Size of the text box in points.
    private(set) var size: CGSize = .zero

    private var text = ""
    private var fontSize: CGFloat = 0
    private var scale: CGFloat = 0

    /// Font weight (as UIFont.Weight / NSFont.Weight raw values). Semibold by default.
    var weight: CGFloat = 0.3 {
        didSet {
            if weight != oldValue {
                text = ""
                canvasKey = nil
                texture = nil
            }
        }
    }

    /// Read-only after creation, so safe to share across threads.
    nonisolated(unsafe) static let empty: MTLTexture? = {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 1, height: 1,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor) else { return nil }
        var zero: UInt8 = 0
        texture.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 1)
        return texture
    }()

    private func font(size: CGFloat) -> LumenFont {
        LumenFont(size: size, weight: weight)
    }

    /// Rect for the shader: text box centered at the origin (points, y up).
    var centeredRect: SIMD4<Float> {
        SIMD4<Float>(Float(-size.width * 0.5), Float(-size.height * 0.5), Float(size.width), Float(size.height))
    }

    private struct CanvasKey: Equatable {
        let texts: [String]
        let centers: [CGPoint]
        let canvasSize: CGSize
        let fontSize: CGFloat
        let scale: CGFloat
    }

    private var canvasKey: CanvasKey? = nil

    /// Draws several single-line texts into one mask covering a whole canvas
    /// (`canvasSize` points). Each text is centered on its point (points,
    /// origin bottom-left, y up). Use `centeredRect` to place it.
    func update(texts: [String], centers: [CGPoint], canvasSize: CGSize,
                fontSize newSize: CGFloat, scale newScale: CGFloat) {
        let newKey = CanvasKey(texts: texts, centers: centers, canvasSize: canvasSize,
                               fontSize: newSize, scale: newScale)
        guard newKey != canvasKey || texture == nil else { return }
        canvasKey = newKey
        text = ""

        let pixelWidth = Int(ceil(canvasSize.width * newScale))
        let pixelHeight = Int(ceil(canvasSize.height * newScale))
        guard !texts.isEmpty, pixelWidth > 0, pixelHeight > 0, newSize > 0 else {
            texture = nil
            size = .zero
            return
        }
        size = CGSize(width: CGFloat(pixelWidth) / newScale, height: CGFloat(pixelHeight) / newScale)

        let lineFont = font(size: newSize)
        let height = CGFloat(pixelHeight) / newScale
        var draws: [LumenTextDraw] = []
        for (index, string) in texts.enumerated() where index < centers.count && !string.isEmpty {
            let line = LumenTextLine(string, font: lineFont)
            let center = centers[index]
            let x = ((center.x - line.width * 0.5) * newScale).rounded() / newScale
            let baseline = ((center.y - (line.ascent - line.descent) * 0.5) * newScale).rounded() / newScale
            draws.append(LumenTextDraw(line: line, x: x, baseline: height - baseline))
        }
        texture = LumenGlyphCache.shared.renderMask(draws, pixelWidth: pixelWidth, pixelHeight: pixelHeight,
                                                    scale: newScale, reusing: texture)
    }

    func update(text newText: String, fontSize newSize: CGFloat, scale newScale: CGFloat) {
        guard newText != text || abs(newSize - fontSize) > 0.25 || newScale != scale || texture == nil else {
            return
        }
        text = newText
        fontSize = newSize
        scale = newScale
        canvasKey = nil

        guard !newText.isEmpty, newSize > 0, newScale > 0 else {
            texture = nil
            size = .zero
            return
        }

        let line = LumenTextLine(newText, font: font(size: newSize))

        // Pad so anti-aliased edges are not clipped; snap to whole pixels.
        let pad: CGFloat = 2
        let pixelWidth = Int(ceil((line.width + 2 * pad) * newScale))
        let pixelHeight = Int(ceil((line.ascent + line.descent + 2 * pad) * newScale))
        guard pixelWidth > 0, pixelHeight > 0 else { return }
        size = CGSize(width: CGFloat(pixelWidth) / newScale, height: CGFloat(pixelHeight) / newScale)
        let draw = LumenTextDraw(line: line, x: pad, baseline: size.height - pad - line.descent)
        texture = LumenGlyphCache.shared.renderMask([draw], pixelWidth: pixelWidth, pixelHeight: pixelHeight,
                                                    scale: newScale, reusing: texture)
    }
}
