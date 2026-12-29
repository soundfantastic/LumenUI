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

    /// A redraw was asked for and has not been drawn yet.
    var drawRequested = true

    /// Set to true by `advanceAnimations` in views that poll a live source
    /// when this step left the picture as it was.
    var contentUnchanged = false

    /// The view has been hidden or scrolled away for `outOfSightDelay`.
    private(set) var isOutOfSight = false
    private var outOfSightSince: CFTimeInterval?
    private var sightCounter = 0
    private static let outOfSightDelay: CFTimeInterval = 0.5

    /// Replaces the visibility test in unit tests.
    var sightOverride: Bool?

    public func setNeedsRender() {
        drawRequested = true
        LumenFrameScheduler.shared.request(self)
    }

    struct FrameStep: Equatable {
        /// The view wants another step on the next frame.
        var wantsMore: Bool
        /// The picture has to be drawn in this frame.
        var needsDraw: Bool
    }

    enum FrameResult {
        case drawn
        /// No drawable was free: try again on the next frame.
        case noDrawable
        /// The pipeline or encoder could not be made.
        case failed
    }

    /// In a window and with an area to draw into.
    final var canRender: Bool {
        window != nil && bounds.width > 0 && bounds.height > 0
    }

    /// Advances the animations by one frame and says whether to draw.
    final func stepFrame(time: CFTimeInterval) -> FrameStep {
        updateSight(time: time)
        contentUnchanged = false
        let wantsMore = advanceAnimations(time: time)
        if isOutOfSight && wantsMore {
            // Whatever moves now has to be drawn once the view is back in sight.
            drawRequested = true
            return FrameStep(wantsMore: true, needsDraw: false)
        }
        return FrameStep(wantsMore: wantsMore, needsDraw: drawRequested || !contentUnchanged)
    }

    /// Draws the current state into the next drawable.
    final func encodeFrame(into commandBuffer: MTLCommandBuffer, time: CFTimeInterval) -> FrameResult {
        let pipeline: MTLRenderPipelineState
        do {
            pipeline = try LumenRenderer.shared.pipeline(fragment: fragmentFunctionName,
                                                          pixelFormat: metalLayer.pixelFormat)
        } catch {
            return .failed
        }
        guard let drawable = metalLayer.nextDrawable() else {
            LumenDiagnostics.noteMissedDrawable()
            return .noDrawable
        }
        guard encodePass(into: commandBuffer, target: drawable.texture, pipeline: pipeline, time: time) else {
            return .failed
        }
        commandBuffer.present(drawable)
        drawRequested = false
        return .drawn
    }

    /// Walks up the view tree, so it runs only every 8th step while in sight.
    private func updateSight(time: CFTimeInterval) {
        sightCounter &+= 1
        guard outOfSightSince != nil || sightOverride != nil || sightCounter % 8 == 0 else { return }
        if sightOverride ?? isInSight {
            outOfSightSince = nil
            isOutOfSight = false
        } else {
            let since = outOfSightSince ?? time
            outOfSightSince = since
            isOutOfSight = time - since >= Self.outOfSightDelay
        }
    }

    private var isInSight: Bool {
        #if canImport(UIKit)
        guard let window, !window.isHidden else { return false }
        var rect = bounds
        var view: UIView = self
        while let parent = view.superview {
            if view.isHidden || view.alpha < 0.01 { return false }
            rect = view.convert(rect, to: parent)
            if parent.clipsToBounds || parent === window {
                rect = rect.intersection(parent.bounds)
                if rect.isEmpty { return false }
            }
            view = parent
        }
        return true
        #else
        // Not the window's own state: inside a plug-in host it is not reliable.
        return !isHiddenOrHasHiddenAncestor && !visibleRect.isEmpty
        #endif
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
