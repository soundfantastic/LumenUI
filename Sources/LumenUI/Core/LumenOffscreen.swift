import Foundation
import Metal
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A control rendered off screen: used by tests and benchmarks.
struct LumenRenderedImage {
    let width: Int
    let height: Int
    let bytesPerRow: Int
    /// BGRA8, premultiplied alpha, top row first.
    let pixels: [UInt8]
    /// GPU time of the command buffer that drew it, in seconds.
    let gpuTime: CFTimeInterval

    /// Number of pixels with any coverage.
    var coveredPixelCount: Int {
        var count = 0
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width where pixels[row + x * 4 + 3] > 0 {
                count += 1
            }
        }
        return count
    }

    func makeCGImage() -> CGImage? {
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
                                | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: bytesPerRow, space: space, bitmapInfo: info,
                       provider: provider, decode: nil, shouldInterpolate: false,
                       intent: .defaultIntent)
    }

    func pngData() -> Data? {
        guard let image = makeCGImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

enum LumenOffscreenError: Error {
    case resourceCreationFailed
    case encodingFailed
    case commandBufferFailed(Error?)
}

extension LumenMetalView {

    /// Lays the view out at `size`, advances its animations in fixed 60 Hz
    /// steps until they settle (at most `settleFrames`), and draws one frame
    /// into an offscreen texture. Deterministic for a given state and `time`.
    func renderOffscreen(size: CGSize,
                         scale: CGFloat = 2,
                         time: CFTimeInterval = 100,
                         settleFrames: Int = 240) throws -> LumenRenderedImage {
        frame = CGRect(origin: .zero, size: size)
        #if canImport(UIKit)
        layoutIfNeeded()
        #else
        layoutSubtreeIfNeeded()
        #endif

        let width = max(Int((size.width * scale).rounded()), 1)
        let height = max(Int((size.height * scale).rounded()), 1)
        metalLayer.drawableSize = CGSize(width: width, height: height)

        var t = time
        for _ in 0..<settleFrames {
            if !advanceAnimations(time: t) { break }
            t += 1.0 / 60.0
        }

        let renderer = LumenRenderer.shared
        let pipeline = try renderer.pipeline(fragment: fragmentFunctionName, pixelFormat: .bgra8Unorm)

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                  width: width, height: height,
                                                                  mipmapped: false)
        descriptor.usage = [.renderTarget]
        descriptor.storageMode = .private

        let bytesPerRow = width * 4
        guard let texture = renderer.device.makeTexture(descriptor: descriptor),
              let buffer = renderer.device.makeBuffer(length: bytesPerRow * height, options: .storageModeShared),
              let commandBuffer = renderer.commandQueue.makeCommandBuffer() else {
            throw LumenOffscreenError.resourceCreationFailed
        }
        commandBuffer.label = "Lumen.offscreen"

        guard encodePass(into: commandBuffer, target: texture, pipeline: pipeline, time: t),
              let blit = commandBuffer.makeBlitCommandEncoder() else {
            throw LumenOffscreenError.encodingFailed
        }
        blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0,
                  sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: buffer, destinationOffset: 0,
                  destinationBytesPerRow: bytesPerRow,
                  destinationBytesPerImage: bytesPerRow * height)
        blit.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        guard commandBuffer.status == .completed else {
            throw LumenOffscreenError.commandBufferFailed(commandBuffer.error)
        }

        let bytes = buffer.contents().assumingMemoryBound(to: UInt8.self)
        return LumenRenderedImage(width: width, height: height, bytesPerRow: bytesPerRow,
                                  pixels: Array(UnsafeBufferPointer(start: bytes, count: bytesPerRow * height)),
                                  gpuTime: commandBuffer.gpuEndTime - commandBuffer.gpuStartTime)
    }
}
