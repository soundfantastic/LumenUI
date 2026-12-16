import Metal
import QuartzCore
#if canImport(UIKit)
import UIKit
public typealias LumenPlatformView = UIView
#elseif canImport(AppKit)
import AppKit
public typealias LumenPlatformView = NSView
#endif

/// Base view backed by a CAMetalLayer. Renders on demand through
/// `LumenFrameScheduler`. Subclasses provide a fragment function and uniforms.
open class LumenMetalView: LumenPlatformView {

    public var metalLayer: CAMetalLayer {
        layer as! CAMetalLayer
    }

    // MARK: Subclass hooks

    /// Name of the fragment function to draw with.
    open var fragmentFunctionName: String { "" }

    /// Bind uniforms / buffers for the fragment stage.
    open func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {}

    /// Advance animations. Return true to request another frame.
    open func advanceAnimations(time: CFTimeInterval) -> Bool { false }

    // MARK: Init

    #if canImport(UIKit)
    open override class var layerClass: AnyClass { CAMetalLayer.self }
    #else
    open override func makeBackingLayer() -> CALayer { CAMetalLayer() }
    #endif

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        #if canImport(UIKit)
        isOpaque = false
        backgroundColor = .clear
        #else
        wantsLayer = true
        #endif

        let metalLayer = self.metalLayer
        metalLayer.device = LumenRenderer.shared.device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = false
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    }

    // MARK: Rendering

    public func setNeedsRender() {
        LumenFrameScheduler.shared.request(self)
    }

    private var contentScale: CGFloat {
        #if canImport(UIKit)
        let scale = traitCollection.displayScale
        return scale > 0 ? scale : 2
        #else
        return window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        #endif
    }

    func updateDrawableSize() {
        let scale = contentScale
        metalLayer.contentsScale = scale
        let size = CGSize(width: max(bounds.width * scale, 1),
                          height: max(bounds.height * scale, 1))
        if metalLayer.drawableSize != size {
            metalLayer.drawableSize = size
        }
        setNeedsRender()
    }

    /// Encodes one frame. Returns true when the view wants another frame.
    final func encodeFrame(into commandBuffer: MTLCommandBuffer, time: CFTimeInterval) -> Bool {
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return false }

        let wantsMore = advanceAnimations(time: time)

        let pipeline: MTLRenderPipelineState
        do {
            pipeline = try LumenRenderer.shared.pipeline(fragment: fragmentFunctionName,
                                                          pixelFormat: metalLayer.pixelFormat)
        } catch {
            return false
        }

        guard let drawable = metalLayer.nextDrawable() else {
            LumenDiagnostics.noteMissedDrawable()
            return true
        }

        guard encodePass(into: commandBuffer, target: drawable.texture, pipeline: pipeline, time: time) else {
            return wantsMore
        }

        commandBuffer.present(drawable)
        return wantsMore
    }

    /// Clears `target` and draws the control into it. Shared by on-screen
    /// frames and offscreen rendering.
    func encodePass(into commandBuffer: MTLCommandBuffer,
                    target: MTLTexture,
                    pipeline: MTLRenderPipelineState,
                    time: CFTimeInterval) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            return false
        }
        encoder.setRenderPipelineState(pipeline)
        encodeUniforms(encoder, time: time)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }

    // MARK: Layout

    #if canImport(UIKit)
    open override func layoutSubviews() {
        super.layoutSubviews()
        updateDrawableSize()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        updateDrawableSize()
    }
    #else
    open override func layout() {
        super.layout()
        updateDrawableSize()
    }

    open override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateDrawableSize()
    }

    open override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateDrawableSize()
    }

    open override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateDrawableSize()
    }
    #endif
}
