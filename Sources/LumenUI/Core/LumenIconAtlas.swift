import Foundation
import Metal
import CoreGraphics
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Renders SF Symbols side by side into one r8 coverage texture: cell `i`
/// holds symbol `i`, centered and scaled to fit. Shaders tint and glow them.
/// Redrawn only when the symbols, cell size or scale change.
final class LumenIconAtlas {

    private(set) var texture: MTLTexture?
    private(set) var cellCount = 0

    private struct Key: Equatable {
        let symbols: [String]
        let cellPixels: Int
    }

    private var key: Key? = nil

    func update(symbols: [String], cellSize: CGFloat, scale: CGFloat) {
        let newKey = Key(symbols: symbols, cellPixels: Int(cellSize * scale))
        guard newKey != key || texture == nil else { return }
        key = newKey

        let cellPixels = max(Int(ceil(cellSize * scale)), 1)
        guard !symbols.isEmpty else {
            texture = nil
            cellCount = 0
            return
        }

        let width = cellPixels * symbols.count
        let height = cellPixels

        // Draw into RGBA, then keep only alpha: the symbol's shape, whatever
        // its color (white on iOS, black template images on macOS).
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .high
            for (index, name) in symbols.enumerated() {
                guard let image = Self.symbolImage(name, pixelSize: CGFloat(cellPixels) * 0.7) else { continue }
                let w = CGFloat(image.width)
                let h = CGFloat(image.height)
                let fit = min(CGFloat(cellPixels) * 0.8 / max(w, 1), CGFloat(cellPixels) * 0.8 / max(h, 1), 1)
                let drawW = w * fit
                let drawH = h * fit
                let rect = CGRect(x: CGFloat(index * cellPixels) + (CGFloat(cellPixels) - drawW) * 0.5,
                                  y: (CGFloat(cellPixels) - drawH) * 0.5,
                                  width: drawW, height: drawH)
                context.draw(image, in: rect)
            }
            return true
        }
        guard drawn else { return }

        var pixels = [UInt8](repeating: 0, count: width * height)
        for index in 0..<(width * height) {
            pixels[index] = rgba[index * 4 + 3]
        }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height,
                                                                  mipmapped: false)
        descriptor.usage = .shaderRead
        let newTexture = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        newTexture?.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                            withBytes: pixels, bytesPerRow: width)
        texture = newTexture
        cellCount = symbols.count
    }

    /// A symbol as a CGImage about `pixelSize` pixels tall (alpha = shape).
    private static func symbolImage(_ name: String, pixelSize: CGFloat) -> CGImage? {
        #if canImport(UIKit)
        let configuration = UIImage.SymbolConfiguration(pointSize: pixelSize, weight: .semibold)
        guard let image = UIImage(systemName: name, withConfiguration: configuration) else { return nil }
        let renderer = UIGraphicsImageRenderer(size: image.size, format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }())
        let rendered = renderer.image { _ in
            image.withTintColor(.white, renderingMode: .alwaysOriginal).draw(at: .zero)
        }
        return rendered.cgImage
        #else
        let configuration = NSImage.SymbolConfiguration(pointSize: pixelSize, weight: .semibold)
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return nil }
        var rect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #endif
    }
}
