import Foundation
import Metal
import CoreText
import CoreGraphics
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Renders one line of text into a tight r8 coverage texture with Core Text.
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
                canvasKey = ""
                texture = nil
            }
        }
    }

    static let empty: MTLTexture? = {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 1, height: 1,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor) else { return nil }
        var zero: UInt8 = 0
        texture.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 1)
        return texture
    }()

    private func font(size: CGFloat) -> CTFont {
        #if canImport(UIKit)
        return UIFont.systemFont(ofSize: size, weight: UIFont.Weight(rawValue: weight)) as CTFont
        #else
        return NSFont.systemFont(ofSize: size, weight: NSFont.Weight(rawValue: weight)) as CTFont
        #endif
    }

    /// Rect for the shader: text box centered at the origin (points, y up).
    var centeredRect: SIMD4<Float> {
        SIMD4<Float>(Float(-size.width * 0.5), Float(-size.height * 0.5), Float(size.width), Float(size.height))
    }

    private var canvasKey = ""

    /// Draws several single-line texts into one mask covering a whole canvas
    /// (`canvasSize` points). Each text is centered on its point (points,
    /// origin bottom-left, y up). Use `centeredRect` to place it.
    func update(texts: [String], centers: [CGPoint], canvasSize: CGSize,
                fontSize newSize: CGFloat, scale newScale: CGFloat) {
        let key = "\(texts.joined(separator: "\u{1F}"))|\(centers)|\(canvasSize)|\(newSize)|\(newScale)"
        guard key != canvasKey || texture == nil else { return }
        canvasKey = key
        text = ""

        let pixelWidth = Int(ceil(canvasSize.width * newScale))
        let pixelHeight = Int(ceil(canvasSize.height * newScale))
        guard !texts.isEmpty, pixelWidth > 0, pixelHeight > 0, newSize > 0 else {
            texture = nil
            size = .zero
            return
        }
        size = CGSize(width: CGFloat(pixelWidth) / newScale, height: CGFloat(pixelHeight) / newScale)

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size: newSize),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]

        var pixels = [UInt8](repeating: 0, count: pixelWidth * pixelHeight)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: pixelWidth, height: pixelHeight,
                                          bitsPerComponent: 8, bytesPerRow: pixelWidth,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setAllowsAntialiasing(true)
            context.setShouldAntialias(true)
            context.setAllowsFontSmoothing(false)
            context.setShouldSmoothFonts(false)
            context.scaleBy(x: newScale, y: newScale)
            context.textMatrix = .identity

            for (index, string) in texts.enumerated() where index < centers.count && !string.isEmpty {
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                var leading: CGFloat = 0
                let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
                let center = centers[index]
                let x = ((center.x - width * 0.5) * newScale).rounded() / newScale
                let baseline = ((center.y - (ascent - descent) * 0.5) * newScale).rounded() / newScale
                context.textPosition = CGPoint(x: x, y: baseline)
                CTLineDraw(line, context)
            }
            return true
        }
        guard drawn else { return }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                  width: pixelWidth, height: pixelHeight,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        let newTexture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        newTexture?.replace(region: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight), mipmapLevel: 0,
                            withBytes: pixels, bytesPerRow: pixelWidth)
        texture = newTexture
    }

    func update(text newText: String, fontSize newSize: CGFloat, scale newScale: CGFloat) {
        guard newText != text || abs(newSize - fontSize) > 0.25 || newScale != scale || texture == nil else {
            return
        }
        text = newText
        fontSize = newSize
        scale = newScale
        canvasKey = ""

        guard !newText.isEmpty, newSize > 0, newScale > 0 else {
            texture = nil
            size = .zero
            return
        }

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size: newSize),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: newText, attributes: attributes))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

        // Pad so anti-aliased edges are not clipped; snap to whole pixels.
        let pad: CGFloat = 2
        let pixelWidth = Int(ceil((width + 2 * pad) * newScale))
        let pixelHeight = Int(ceil((ascent + descent + 2 * pad) * newScale))
        guard pixelWidth > 0, pixelHeight > 0 else { return }
        size = CGSize(width: CGFloat(pixelWidth) / newScale, height: CGFloat(pixelHeight) / newScale)

        var pixels = [UInt8](repeating: 0, count: pixelWidth * pixelHeight)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: pixelWidth, height: pixelHeight,
                                          bitsPerComponent: 8, bytesPerRow: pixelWidth,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setAllowsAntialiasing(true)
            context.setShouldAntialias(true)
            context.setAllowsFontSmoothing(false)
            context.setShouldSmoothFonts(false)
            context.scaleBy(x: newScale, y: newScale)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: pad, y: pad + descent)
            CTLineDraw(line, context)
            return true
        }
        guard drawn else { return }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                  width: pixelWidth, height: pixelHeight,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        let newTexture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        newTexture?.replace(region: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight), mipmapLevel: 0,
                            withBytes: pixels, bytesPerRow: pixelWidth)
        texture = newTexture
    }
}
