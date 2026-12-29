import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A vectorscope (goniometer) drawn by a Metal shader: the stereo image as
/// a glowing phosphor trace with persistence, mid up and side across, and a
/// phase-correlation meter (+1 mono, 0 wide, -1 out of phase).
public final class LumenVectorscopeView: LumenControlView {

    public var source: LumenStereoSource? {
        didSet { readPosition = 0; hasCorrelation = false; setNeedsRender() }
    }

    /// Input gain applied before plotting.
    public var gain: Float = 1

    /// How long the trace lingers, in seconds to fade to about a third.
    public var persistence: Double = 0.12

    /// Smoothed phase correlation, -1...1.
    public private(set) var correlation: Float = 0

    public override var fragmentFunctionName: String { style.vectorscopeFragment }

    static let resolution = 192

    // GPU state: persistent intensity, this frame's fixed-point hits, and
    // the tone-mapped image the fragment shader samples.
    private var intensity: MTLBuffer?
    private var accumulator: MTLBuffer?
    private var phosphor: MTLTexture?
    private var readPosition = 0
    private var lastTime: CFTimeInterval = 0
    private var lastSignalTime: CFTimeInterval = 0
    private var hasCorrelation = false
    private let labels = LumenTextMask()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        labels.weight = 0.3
        setupPlatform()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        labels.weight = 0.3
        setupPlatform()
    }

    // MARK: Signal

    /// Correlation of a block: sum(L·R) / sqrt(sum(L²)·sum(R²)).
    static func correlation(left: [Float], right: [Float]) -> Float? {
        var lr: Float = 0, ll: Float = 0, rr: Float = 0
        for i in 0..<min(left.count, right.count) {
            lr += left[i] * right[i]; ll += left[i] * left[i]; rr += right[i] * right[i]
        }
        let norm = (ll * rr).squareRoot()
        return norm > 1e-9 ? lr / norm : nil
    }

    /// Point on the scope, -1...1 each way: side across, mid up.
    static func point(left: Float, right: Float) -> SIMD2<Float> {
        SIMD2<Float>((right - left) * 0.7071, (left + right) * 0.7071)
    }

    private func makeResources() -> Bool {
        if phosphor != nil { return true }
        let device = LumenRenderer.shared.device
        let n = Self.resolution
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: n, height: n, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor),
              let intensity = device.makeBuffer(length: n * n * MemoryLayout<Float>.stride, options: .storageModeShared),
              let accumulator = device.makeBuffer(length: n * n * MemoryLayout<UInt32>.stride, options: .storageModeShared)
        else { return false }
        memset(intensity.contents(), 0, intensity.length)
        memset(accumulator.contents(), 0, accumulator.length)
        self.intensity = intensity
        self.accumulator = accumulator
        phosphor = texture
        return true
    }

    /// Fades the phosphor, splats the new samples and redraws the image, on
    /// the GPU. Committed at once, ahead of the frame that shows it.
    private func runPhosphor(left: [Float], right: [Float], dt: Double) {
        guard makeResources(), let intensity, let accumulator, let phosphor,
              let splat = try? LumenRenderer.shared.computePipeline("lumen_phosphor_splat"),
              let resolve = try? LumenRenderer.shared.computePipeline("lumen_phosphor_resolve"),
              let commandBuffer = LumenRenderer.shared.commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        commandBuffer.label = "Lumen.vectorscope"
        let n = Self.resolution
        let count = min(left.count, right.count)
        var info = LUPhosphorInfo()
        info.gain = gain
        // Brightness per sample, so busy signals do not just saturate.
        info.weight = count > 0 ? min(Float(n * n) * 0.02 / Float(count), 0.6) : 0
        info.decay = Float(exp(-dt / max(persistence, 0.01)))
        info.count = UInt32(count)
        info.resolution = UInt32(n)

        if count > 0 {
            var pairs = [SIMD2<Float>](repeating: .zero, count: count)
            for i in 0..<count { pairs[i] = SIMD2<Float>(left[i], right[i]) }
            if let samples = LumenRenderer.shared.device.makeBuffer(bytes: pairs, length: count * MemoryLayout<SIMD2<Float>>.stride,
                                                                     options: .storageModeShared) {
                encoder.setComputePipelineState(splat)
                encoder.setBuffer(samples, offset: 0, index: 0)
                encoder.setBuffer(accumulator, offset: 0, index: 1)
                encoder.setBytes(&info, length: MemoryLayout<LUPhosphorInfo>.stride, index: 2)
                encoder.dispatchThreadgroups(MTLSize(width: (count + 63) / 64, height: 1, depth: 1),
                                             threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
            }
        }
        encoder.setComputePipelineState(resolve)
        encoder.setBuffer(intensity, offset: 0, index: 0)
        encoder.setBuffer(accumulator, offset: 0, index: 1)
        encoder.setBytes(&info, length: MemoryLayout<LUPhosphorInfo>.stride, index: 2)
        encoder.setTexture(phosphor, index: 0)
        encoder.dispatchThreadgroups(MTLSize(width: (n + 15) / 16, height: (n + 15) / 16, depth: 1),
                                     threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        encoder.endEncoding()
        commandBuffer.commit()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var left: [Float] = [], right: [Float] = []
        if let source {
            let block = source.read(since: readPosition, limit: 4096)
            readPosition = block.written
            left = block.left
            right = block.right
        }
        if let c = Self.correlation(left: left, right: right) {
            // The first measurement is shown as is; later ones are smoothed.
            correlation = hasCorrelation ? correlation + (c - correlation) * Float(1 - exp(-dt * 6)) : c
            hasCorrelation = true
        }
        if !left.isEmpty { lastSignalTime = time }
        // Keep running while a source is attached, or until the trace has faded.
        let fading = time - lastSignalTime < persistence * 14
        let active = !left.isEmpty || fading || phosphor == nil
        if active && !isOutOfSight {
            runPhosphor(left: left, right: right, dt: dt)
        }
        contentUnchanged = !base && !active
        return base || source != nil || fading
    }

    // MARK: Rendering

    private var scopeGeometry: (center: CGPoint, radius: CGFloat, meterY: CGFloat, meterWidth: CGFloat) {
        let meterSpace: CGFloat = 26
        let radius = max(min(bounds.width * 0.5 - 14, (bounds.height - meterSpace) * 0.5 - 12), 8)
        let center = CGPoint(x: 0, y: meterSpace * 0.5)
        // Leave room for the −1 and +1 labels beside the meter.
        return (center, radius, -bounds.height * 0.5 + 14, max(min(radius * 2, bounds.width - 64), 20))
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        if phosphor == nil { runPhosphor(left: [], right: [], dt: 0) }
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let g = scopeGeometry
        let cx = bounds.width * 0.5 + g.center.x
        let cy = bounds.height * 0.5 + g.center.y
        let d = g.radius * 0.7071 + 8
        labels.update(texts: ["M", "L", "R", "−1", "+1"],
                      centers: [CGPoint(x: cx, y: cy + g.radius + 7),
                                CGPoint(x: cx - d, y: cy + d), CGPoint(x: cx + d, y: cy + d),
                                CGPoint(x: cx - g.meterWidth * 0.5 - 12, y: bounds.height * 0.5 + g.meterY),
                                CGPoint(x: cx + g.meterWidth * 0.5 + 12, y: bounds.height * 0.5 + g.meterY)],
                      canvasSize: bounds.size, fontSize: 9, scale: scale)

        var info = LUVectorscopeInfo()
        info.scope = SIMD4<Float>(Float(g.center.x), Float(g.center.y), Float(g.radius), 0)
        info.labelRect = labels.centeredRect
        info.correlation = correlation
        info.hasLabels = labels.texture != nil ? 1 : 0
        info.meterY = Float(g.meterY)
        info.meterWidth = Float(g.meterWidth)
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUVectorscopeInfo>.stride, index: 1)
        encoder.setFragmentTexture(phosphor ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(labels.texture ?? LumenTextMask.empty, index: 1)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: 220, height: 240) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: 220, height: 240) }
    #endif

    private func setupPlatform() {
        #if canImport(UIKit)
        isAccessibilityElement = true
        accessibilityLabel = "Vectorscope"
        accessibilityTraits = .updatesFrequently
        #else
        setAccessibilityElement(true)
        setAccessibilityRole(.levelIndicator)
        setAccessibilityLabel("Vectorscope")
        #endif
    }

    #if canImport(UIKit)
    public override var accessibilityValue: String? {
        get { String(format: "Correlation %.2f", correlation) }
        set {}
    }
    #else
    public override func accessibilityValue() -> Any? { String(format: "Correlation %.2f", correlation) }
    #endif
}
