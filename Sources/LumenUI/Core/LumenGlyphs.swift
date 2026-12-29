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

// Text rendered by Metal. Core Text only shapes: it says which glyphs to use
// and where they go, and hands over their outlines as curves. A compute
// kernel turns each outline into a signed distance field in a shared atlas,
// once per glyph, and text masks are drawn from that atlas by a render pass.
// No Core Graphics drawing is involved.

/// A system font for Lumen text.
struct LumenFont: Hashable {
    var size: CGFloat
    /// UIFont.Weight / NSFont.Weight raw value.
    var weight: CGFloat = 0.3
    var monospacedDigits = false

    var ctFont: CTFont {
        #if canImport(UIKit)
        let w = UIFont.Weight(rawValue: weight)
        return (monospacedDigits ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: w)
                                 : UIFont.systemFont(ofSize: size, weight: w)) as CTFont
        #else
        let w = NSFont.Weight(rawValue: weight)
        return (monospacedDigits ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: w)
                                 : NSFont.systemFont(ofSize: size, weight: w)) as CTFont
        #endif
    }
}

/// One shaped line: glyphs with pen positions (points, y up, from the
/// line's origin on the baseline) and its typographic metrics.
struct LumenTextLine {
    struct Glyph {
        var key: LumenGlyphCache.Key
        var font: CTFont
        var position: CGPoint
    }

    let font: LumenFont
    private(set) var glyphs: [Glyph] = []
    private(set) var width: CGFloat = 0
    private(set) var ascent: CGFloat = 0
    private(set) var descent: CGFloat = 0

    init(_ text: String, font: LumenFont) {
        self.font = font
        let ctFont = font.ctFont
        let attributed = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        var a: CGFloat = 0, d: CGFloat = 0, l: CGFloat = 0
        width = CGFloat(CTLineGetTypographicBounds(line, &a, &d, &l))
        ascent = a
        descent = d

        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = (attributes[kCTFontAttributeName as String] as! CTFont?) ?? ctFont
            let name = CTFontCopyPostScriptName(runFont) as String
            var ids = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &ids)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for i in 0..<count {
                let key = LumenGlyphCache.Key(font: name, weight: font.weight, monospacedDigits: font.monospacedDigits,
                                              size: Int(font.size.rounded()), glyph: ids[i])
                glyphs.append(Glyph(key: key, font: runFont, position: positions[i]))
            }
        }
    }
}

/// A line to draw into a mask: `x` is the left of the pen, `baseline` is
/// measured down from the top of the mask, both in points.
struct LumenTextDraw {
    var line: LumenTextLine
    var x: CGFloat
    var baseline: CGFloat
}

/// The shared glyph atlas and the passes that fill it and draw from it.
final class LumenGlyphCache: @unchecked Sendable {

    static let shared = LumenGlyphCache()

    struct Key: Hashable {
        var font: String
        var weight: CGFloat
        var monospacedDigits: Bool
        var size: Int
        var glyph: CGGlyph
    }

    /// Where a glyph's distance field sits in the atlas.
    struct Entry {
        var x = 0, y = 0, width = 0, height = 0
        /// The glyph origin (pen on the baseline) inside the cell, reference pixels, y down.
        var originX: CGFloat = 0, originY: CGFloat = 0
        var isEmpty: Bool { width == 0 }
    }

    static let atlasSize = 2048
    static let em = CGFloat(LU_GLYPH_EM)
    static let padding = Int(LU_GLYPH_SPREAD) + 1

    private let lock = NSLock()
    private var atlas: MTLTexture?
    private var entries: [Key: Entry] = [:]
    private var shelfX = 0, shelfY = 0, shelfHeight = 0
    private var computePipeline: MTLComputePipelineState?
    private var renderPipeline: MTLRenderPipelineState?
    private var failed = false

    /// Glyphs generated so far, for tests and diagnostics.
    var glyphCount: Int {
        lock.lock(); defer { lock.unlock() }
        return entries.count
    }

    /// Text masks drawn so far, for tests and diagnostics.
    private(set) var masksDrawn = 0

    /// Drops every cached pipeline and glyph after the shader libraries changed.
    func invalidate() {
        lock.lock(); defer { lock.unlock() }
        computePipeline = nil
        renderPipeline = nil
        failed = false
        reset()
    }

    private init() {}

    // MARK: Setup

    private func prepare() -> Bool {
        if failed { return false }
        if atlas != nil && computePipeline != nil && renderPipeline != nil { return true }
        let renderer = LumenRenderer.shared
        let device = renderer.device
        do {
            guard let kernel = renderer.function(named: "lumen_glyph_sdf"),
                  let vertex = renderer.function(named: "lumen_glyph_vertex"),
                  let fragment = renderer.function(named: "lumen_glyph_coverage") else {
                throw LumenError.functionNotFound("lumen_glyph_sdf / lumen_glyph_vertex / lumen_glyph_coverage")
            }
            computePipeline = try device.makeComputePipelineState(function: kernel)

            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = "Lumen.text"
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            let attachment = descriptor.colorAttachments[0]!
            attachment.pixelFormat = .r8Unorm
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .max
            attachment.alphaBlendOperation = .max
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .one
            renderPipeline = try device.makeRenderPipelineState(descriptor: descriptor)

            let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Float,
                                                                             width: Self.atlasSize, height: Self.atlasSize,
                                                                             mipmapped: false)
            textureDescriptor.usage = [.shaderRead, .shaderWrite]
            textureDescriptor.storageMode = .private
            atlas = device.makeTexture(descriptor: textureDescriptor)
            atlas?.label = "Lumen.glyphAtlas"
            return atlas != nil
        } catch {
            print("LumenUI: text pipelines failed: \(error)")
            failed = true
            return false
        }
    }

    // MARK: Glyphs

    /// Line segments of a glyph outline, in cell texels (y down), and the
    /// cell size; nil for glyphs without an outline (spaces, color emoji).
    static func outline(font: CTFont, glyph: CGGlyph, size: Int)
        -> (segments: [SIMD4<Float>], width: Int, height: Int, originX: CGFloat, originY: CGFloat)? {
        let outlineSize = CGFloat(max(size, 1))
        let sized = CTFontCreateCopyWithAttributes(font, outlineSize, nil, nil)
        guard let path = CTFontCreatePathForGlyph(sized, glyph, nil), !path.isEmpty else { return nil }
        let box = path.boundingBoxOfPath
        guard box.width > 0, box.height > 0 else { return nil }
        let scale = em / outlineSize
        let pad = CGFloat(padding)
        let width = Int(ceil(box.width * scale)) + 2 * padding
        let height = Int(ceil(box.height * scale)) + 2 * padding
        func map(_ p: CGPoint) -> SIMD2<Float> {
            SIMD2<Float>(Float((p.x - box.minX) * scale + pad), Float((box.maxY - p.y) * scale + pad))
        }

        var segments: [SIMD4<Float>] = []
        var start = SIMD2<Float>.zero
        var current = SIMD2<Float>.zero
        func line(to p: SIMD2<Float>) {
            if p != current { segments.append(SIMD4<Float>(current.x, current.y, p.x, p.y)) }
            current = p
        }
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint:
                if current != start { line(to: start) }
                start = map(element.points[0])
                current = start
            case .addLineToPoint:
                line(to: map(element.points[0]))
            case .addQuadCurveToPoint:
                let p0 = current, p1 = map(element.points[0]), p2 = map(element.points[1])
                for i in 1...8 {
                    let t = Float(i) / 8, u = 1 - t
                    line(to: u * u * p0 + 2 * u * t * p1 + t * t * p2)
                }
            case .addCurveToPoint:
                let p0 = current, p1 = map(element.points[0]), p2 = map(element.points[1]), p3 = map(element.points[2])
                for i in 1...12 {
                    let t = Float(i) / 12, u = 1 - t
                    line(to: u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3)
                }
            case .closeSubpath:
                line(to: start)
            @unknown default:
                break
            }
        }
        if current != start { line(to: start) }
        guard !segments.isEmpty else { return nil }
        return (segments, width, height, pad - box.minX * scale, pad + box.maxY * scale)
    }

    private func allocate(width: Int, height: Int) -> (Int, Int)? {
        let gap = 1
        if shelfX + width + gap > Self.atlasSize {
            shelfX = 0
            shelfY += shelfHeight + gap
            shelfHeight = 0
        }
        guard shelfY + height <= Self.atlasSize, width <= Self.atlasSize else { return nil }
        let origin = (shelfX, shelfY)
        shelfX += width + gap
        shelfHeight = max(shelfHeight, height)
        return origin
    }

    private func reset() {
        entries.removeAll()
        shelfX = 0
        shelfY = 0
        shelfHeight = 0
    }

    /// Makes sure every glyph of `lines` is in the atlas, encoding the
    /// distance fields of new ones into `commandBuffer`. Masks already drawn
    /// stay valid when the atlas fills up and starts over.
    private func ensure(_ lines: [LumenTextLine], commandBuffer: MTLCommandBuffer) {
        var jobs: [LUGlyphJob] = []
        var segments: [SIMD4<Float>] = []

        func add(_ glyph: LumenTextLine.Glyph) -> Bool {
            if entries[glyph.key] != nil { return true }
            guard let outline = Self.outline(font: glyph.font, glyph: glyph.key.glyph, size: glyph.key.size) else {
                entries[glyph.key] = Entry()
                return true
            }
            guard let origin = allocate(width: outline.width, height: outline.height) else { return false }
            entries[glyph.key] = Entry(x: origin.0, y: origin.1, width: outline.width, height: outline.height,
                                       originX: outline.originX, originY: outline.originY)
            var job = LUGlyphJob()
            job.origin = SIMD2<UInt32>(UInt32(origin.0), UInt32(origin.1))
            job.size = SIMD2<UInt32>(UInt32(outline.width), UInt32(outline.height))
            job.firstSegment = UInt32(segments.count)
            job.segmentCount = UInt32(outline.segments.count)
            segments += outline.segments
            jobs.append(job)
            return true
        }

        var complete = lines.allSatisfy { $0.glyphs.allSatisfy(add) }
        if !complete {
            // Full: start over with just what this draw needs.
            reset()
            jobs.removeAll()
            segments.removeAll()
            complete = lines.allSatisfy { $0.glyphs.allSatisfy(add) }
            if !complete { print("LumenUI: text does not fit the glyph atlas") }
        }
        guard !jobs.isEmpty, let atlas, let computePipeline,
              let buffer = LumenRenderer.shared.device.makeBuffer(bytes: segments,
                                                                  length: segments.count * MemoryLayout<SIMD4<Float>>.stride,
                                                                  options: .storageModeShared),
              let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        encoder.label = "Lumen.glyphSDF"
        encoder.setComputePipelineState(computePipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setBuffer(buffer, offset: 0, index: 1)
        let group = MTLSize(width: 8, height: 8, depth: 1)
        for var job in jobs {
            encoder.setBytes(&job, length: MemoryLayout<LUGlyphJob>.stride, index: 0)
            let groups = MTLSize(width: (Int(job.size.x) + 7) / 8, height: (Int(job.size.y) + 7) / 8, depth: 1)
            encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: group)
        }
        encoder.endEncoding()
    }

    // MARK: Masks

    /// Draws `draws` into an r8 coverage texture of `pixelWidth` × `pixelHeight`
    /// (row 0 at the top) at `scale` pixels per point. Reuses `texture` when
    /// it has that size. The work is committed at once on Lumen's queue, so
    /// any frame encoded afterwards sees the finished mask.
    func renderMask(_ draws: [LumenTextDraw], pixelWidth: Int, pixelHeight: Int, scale: CGFloat,
                    reusing texture: MTLTexture? = nil) -> MTLTexture? {
        guard pixelWidth > 0, pixelHeight > 0, pixelWidth <= 16_384, pixelHeight <= 16_384 else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard prepare(), let atlas, let renderPipeline,
              let commandBuffer = LumenRenderer.shared.commandQueue.makeCommandBuffer() else { return nil }
        commandBuffer.label = "Lumen.text"

        var target = texture
        if target == nil || target?.width != pixelWidth || target?.height != pixelHeight
            || target?.usage.contains(.renderTarget) != true {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                      width: pixelWidth, height: pixelHeight,
                                                                      mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .private
            target = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        }
        guard let target else { return nil }

        ensure(draws.map(\.line), commandBuffer: commandBuffer)

        let atlasSize = Float(Self.atlasSize)
        var quads: [LUGlyphQuad] = []
        for draw in draws {
            let k = draw.line.font.size * scale / Self.em
            for glyph in draw.line.glyphs {
                guard let entry = entries[glyph.key], !entry.isEmpty else { continue }
                // Half a texel in from the cell edge: only written texels are sampled.
                let penX = (draw.x + glyph.position.x) * scale
                let penY = (draw.baseline - glyph.position.y) * scale
                var quad = LUGlyphQuad()
                quad.rect = SIMD4<Float>(Float(penX - (entry.originX - 0.5) * k), Float(penY - (entry.originY - 0.5) * k),
                                         Float(CGFloat(entry.width - 1) * k), Float(CGFloat(entry.height - 1) * k))
                quad.uv = SIMD4<Float>((Float(entry.x) + 0.5) / atlasSize, (Float(entry.y) + 0.5) / atlasSize,
                                       (Float(entry.x + entry.width) - 0.5) / atlasSize,
                                       (Float(entry.y + entry.height) - 0.5) / atlasSize)
                quad.pixelsPerUnit = Float(k)
                quads.append(quad)
            }
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.label = "Lumen.textMask"
        if !quads.isEmpty {
            encoder.setRenderPipelineState(renderPipeline)
            var size = SIMD2<Float>(Float(pixelWidth), Float(pixelHeight))
            let length = quads.count * MemoryLayout<LUGlyphQuad>.stride
            if length <= 4096 {
                encoder.setVertexBytes(&quads, length: length, index: 0)
            } else if let buffer = LumenRenderer.shared.device.makeBuffer(bytes: &quads, length: length,
                                                                           options: .storageModeShared) {
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            }
            encoder.setVertexBytes(&size, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
            encoder.setFragmentTexture(atlas, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: quads.count)
        }
        encoder.endEncoding()
        masksDrawn += 1
        commandBuffer.commit()
        return target
    }
}
