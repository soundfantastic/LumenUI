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
        didSet { readPosition = 0; setNeedsRender() }
    }

    /// Input gain applied before plotting.
    public var gain: Float = 1

    /// How long the trace lingers, in seconds to fade to about a third.
    public var persistence: Double = 0.12

    /// Smoothed phase correlation, -1...1.
    public private(set) var correlation: Float = 0

    public override var fragmentFunctionName: String { style.vectorscopeFragment }

    static let resolution = 192

    private var intensity = [Float](repeating: 0, count: resolution * resolution)
    private var pixels = [UInt8](repeating: 0, count: resolution * resolution)
    private var phosphor: MTLTexture?
    private var readPosition = 0
    private var lastTime: CFTimeInterval = 0
    private var active = false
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

    /// Decays the image, splats the new samples, returns whether anything is lit.
    func accumulate(left: [Float], right: [Float], dt: Double) -> Bool {
        let n = Self.resolution
        let decay = Float(exp(-dt / max(persistence, 0.01)))
        var lit = false
        for i in 0..<intensity.count {
            intensity[i] *= decay
            if intensity[i] < 0.002 { intensity[i] = 0 } else { lit = true }
        }
        if !left.isEmpty {
            // Brightness per sample, so busy signals do not just saturate.
            let weight = min(Float(n * n) * 0.02 / Float(left.count), 0.6)
            let half = Float(n) * 0.5
            for i in 0..<min(left.count, right.count) {
                let p = Self.point(left: left[i] * gain, right: right[i] * gain)
                let x = half + p.x * (half - 1) - 0.5
                let y = half - p.y * (half - 1) - 0.5
                let x0 = Int(x.rounded(.down)), y0 = Int(y.rounded(.down))
                guard x0 >= 0, y0 >= 0, x0 < n - 1, y0 < n - 1 else { continue }
                let fx = x - Float(x0), fy = y - Float(y0)
                let base = y0 * n + x0
                intensity[base] += weight * (1 - fx) * (1 - fy)
                intensity[base + 1] += weight * fx * (1 - fy)
                intensity[base + n] += weight * (1 - fx) * fy
                intensity[base + n + 1] += weight * fx * fy
            }
            lit = true
        }
        return lit
    }

    private func upload() {
        let n = Self.resolution
        if phosphor == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: n, height: n, mipmapped: false)
            descriptor.usage = .shaderRead
            phosphor = LumenRenderer.shared.device.makeTexture(descriptor: descriptor)
        }
        for i in 0..<intensity.count {
            pixels[i] = UInt8(min(max(1 - exp(-intensity[i] * 1.5), 0), 1) * 255)
        }
        pixels.withUnsafeBytes { raw in
            phosphor?.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0,
                              withBytes: raw.baseAddress!, bytesPerRow: n)
        }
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
            correlation += (c - correlation) * Float(1 - exp(-dt * 6))
        }
        active = accumulate(left: left, right: right, dt: dt)
        upload()
        // Keep polling the source while one is attached.
        return base || active || source != nil
    }

    // MARK: Rendering

    private var scopeGeometry: (center: CGPoint, radius: CGFloat, meterY: CGFloat, meterWidth: CGFloat) {
        let meterSpace: CGFloat = 26
        let radius = max(min(bounds.width * 0.5 - 14, (bounds.height - meterSpace) * 0.5 - 12), 8)
        let center = CGPoint(x: 0, y: meterSpace * 0.5)
        return (center, radius, -bounds.height * 0.5 + 14, min(radius * 2, bounds.width - 40))
    }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        if phosphor == nil { upload() }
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
        encoder.setFragmentTexture(phosphor, index: 0)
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
