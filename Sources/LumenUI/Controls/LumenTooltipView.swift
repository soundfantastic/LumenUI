import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Shows Metal-drawn tooltips. One tooltip at a time; showing another
/// replaces it. In SwiftUI use `.lumenTooltip(_:)`, which shows it after the
/// pointer rests on a view or after a long press.
@MainActor
public enum LumenTooltip {

    private static var current: (view: LumenTooltipView, overlay: LumenOverlay, anchor: Weak)?

    private final class Weak {
        weak var view: LumenPlatformView?
        init(_ view: LumenPlatformView) { self.view = view }
    }

    /// Shows `text` above `view` (below it when there is no room above).
    public static func show(_ text: String, from view: LumenPlatformView, style: LumenStyle? = nil) {
        if let current, current.anchor.view === view, current.view.text == text, !current.view.isHiding {
            return
        }
        removeCurrent()
        guard !text.isEmpty, let context = LumenOverlay.context(for: view) else { return }

        let placement = LumenTooltipView.place(text: text, anchor: context.anchor,
                                               hostSize: context.hostSize, safeTop: context.safeTop)
        let tooltip = LumenTooltipView(frame: .zero)
        tooltip.style = LumenOverlay.style(style, for: view)
        tooltip.reduceMotion = LumenOverlay.prefersReducedMotion
        tooltip.text = text
        tooltip.apply(placement)
        let overlay = LumenOverlay(content: tooltip)
        overlay.install(frame: placement.frame, over: view, interactive: false)
        tooltip.onHidden = { [weak tooltip] in
            guard let tooltip, let current = LumenTooltip.current, current.view === tooltip else { return }
            current.overlay.remove()
            LumenTooltip.current = nil
        }
        current = (tooltip, overlay, Weak(view))
        tooltip.show()
    }

    /// Hides the tooltip shown from `view`, or any tooltip when `view` is nil.
    public static func hide(from view: LumenPlatformView? = nil) {
        guard let current else { return }
        if let view, current.anchor.view !== view { return }
        current.view.hide()
    }

    private static func removeCurrent() {
        current?.overlay.remove()
        current = nil
    }
}

/// The tooltip bubble (internal; see `LumenTooltip`).
final class LumenTooltipView: LumenControlView {

    var text = "" {
        didSet { setNeedsRender() }
    }

    /// Bubble and arrow tip in this view, top-down.
    private(set) var bubble: CGRect = .zero
    private(set) var tip: CGPoint = .zero
    private(set) var pointsDown = true

    var onHidden: (() -> Void)?

    private(set) var appear: Float = 0
    private var target: Float = 0
    private var hiddenNotified = true
    private var lastTime: CFTimeInterval = 0
    private let textMask = LumenTextMask()

    var isHiding: Bool { target == 0 }

    override var fragmentFunctionName: String { style.tooltipFragment }

    static let fontSize: CGFloat = 12.5
    static let paddingX: CGFloat = 10
    static let paddingY: CGFloat = 6
    static let arrowWidth: CGFloat = 12
    static let arrowHeight: CGFloat = 6
    static let gap: CGFloat = 3
    static let margin: CGFloat = 12

    struct Placement {
        var frame: CGRect   // in the host, top-down
        var bubble: CGRect  // in the tooltip view
        var tip: CGPoint
        var pointsDown: Bool
    }

    static func place(text: String, anchor: CGRect, hostSize: CGSize, safeTop: CGFloat) -> Placement {
        let textWidth = LumenTextAtlas.measure([text], fontSize: fontSize).first ?? 0
        let width = min(ceil(textWidth) + 2 * paddingX, max(hostSize.width - 16, 40))
        let height = ceil(fontSize * 1.3) + 2 * paddingY

        let above = anchor.minY - gap - arrowHeight - height >= safeTop + 4
        let tipY = above ? anchor.minY - gap : anchor.maxY + gap
        let bubbleY = above ? tipY - arrowHeight - height : tipY + arrowHeight
        let bubbleX = min(max(anchor.midX - width * 0.5, 8), max(hostSize.width - 8 - width, 8))
        let bubble = CGRect(x: bubbleX, y: bubbleY, width: width, height: height)
        let tipX = min(max(anchor.midX, bubble.minX + 12), bubble.maxX - 12)

        let frame = bubble.union(CGRect(x: tipX, y: tipY, width: 0.5, height: 0.5))
            .insetBy(dx: -margin, dy: -margin).integral
        return Placement(frame: frame,
                         bubble: bubble.offsetBy(dx: -frame.minX, dy: -frame.minY),
                         tip: CGPoint(x: tipX - frame.minX, y: tipY - frame.minY),
                         pointsDown: above)
    }

    func apply(_ placement: Placement) {
        bubble = placement.bubble
        tip = placement.tip
        pointsDown = placement.pointsDown
        setNeedsRender()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        textMask.weight = 0.23
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        textMask.weight = 0.23
    }

    func show() {
        target = 1
        hiddenNotified = false
        if reduceMotion { appear = 1 }
        setNeedsRender()
    }

    func hide() {
        target = 0
        if reduceMotion { appear = 0 }
        setNeedsRender()
    }

    /// Tests: fully shown.
    func snapShown() {
        target = 1
        appear = 1
        hiddenNotified = false
    }

    override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var moving = false
        if !reduceMotion {
            appear += (target - appear) * Float(1 - exp(-dt * (target > appear ? 18 : 26)))
        }
        if abs(target - appear) < 0.003 || reduceMotion {
            appear = target
        } else {
            moving = true
        }
        if target == 0 && appear == 0 && !hiddenNotified {
            hiddenNotified = true
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.onHidden?() }
            }
        }
        if !moving { lastTime = 0 }
        return base || moving
    }

    override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        textMask.update(text: text, fontSize: Self.fontSize, scale: scale)

        let halfW = bounds.width * 0.5
        let halfH = bounds.height * 0.5
        let maskSize = textMask.size
        let textRect = SIMD4<Float>(Float(bubble.minX + Self.paddingX - 2 - halfW),
                                    Float(halfH - bubble.midY - maskSize.height * 0.5),
                                    Float(maskSize.width), Float(maskSize.height))
        var info = LUTooltipInfo(
            bubble: SIMD4<Float>(Float(bubble.midX - halfW), Float(halfH - bubble.midY),
                                 Float(bubble.width), Float(bubble.height)),
            textRect: textRect,
            tip: SIMD2<Float>(Float(tip.x - halfW), Float(halfH - tip.y)),
            appear: appear,
            direction: pointsDown ? 1 : -1,
            cornerRadius: Float(min(8, bubble.height * 0.5)),
            arrowWidth: Float(Self.arrowWidth),
            arrowHeight: Float(Self.arrowHeight),
            hasText: textMask.texture != nil ? 1 : 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUTooltipInfo>.stride, index: 1)
        encoder.setFragmentTexture(textMask.texture ?? LumenTextMask.empty, index: 0)
    }
}
