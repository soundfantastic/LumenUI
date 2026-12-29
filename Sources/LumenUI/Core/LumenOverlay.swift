import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Floats a Lumen view above a window: on iOS as a subview of the window,
/// on macOS in a borderless child window (independent of SwiftUI's views).
/// Frames are given top-down in the window's content area.
@MainActor
final class LumenOverlay {

    /// Where things are, for placing an overlay next to `view`.
    struct Context {
        /// Size of the window's content area.
        var hostSize: CGSize
        /// `view`'s frame in the content area, top-down.
        var anchor: CGRect
        /// Space taken by the status bar or title bar at the top.
        var safeTop: CGFloat
    }

    let content: LumenMetalView

    #if canImport(UIKit)
    private weak var window: UIWindow?
    #else
    private weak var window: NSWindow?
    private var panel: NSWindow?
    #endif

    init(content: LumenMetalView) {
        self.content = content
    }

    #if canImport(UIKit)
    static func context(for view: UIView) -> Context? {
        guard let window = view.window else { return nil }
        return Context(hostSize: window.bounds.size,
                       anchor: view.convert(view.bounds, to: window),
                       safeTop: window.safeAreaInsets.top)
    }

    func install(frame: CGRect, over view: UIView, interactive: Bool) {
        guard let window = view.window else { return }
        self.window = window
        content.frame = frame
        content.isUserInteractionEnabled = interactive
        window.addSubview(content)
    }

    func remove() {
        content.removeFromSuperview()
    }
    #else
    static func context(for view: NSView) -> Context? {
        guard let host = view.window?.contentView else { return nil }
        var anchor = view.convert(view.bounds, to: host)
        if !host.isFlipped { anchor.origin.y = host.bounds.height - anchor.maxY }
        return Context(hostSize: host.bounds.size, anchor: anchor, safeTop: host.safeAreaInsets.top)
    }

    func install(frame: CGRect, over view: NSView, interactive: Bool) {
        guard let window = view.window, let host = window.contentView else { return }
        self.window = window
        var hostFrame = frame
        if !host.isFlipped { hostFrame.origin.y = host.bounds.height - frame.maxY }
        let screenFrame = window.convertToScreen(host.convert(hostFrame, to: nil))

        let panel = LumenMenuPanel(contentRect: screenFrame)
        panel.ignoresMouseEvents = !interactive
        content.frame = CGRect(origin: .zero, size: screenFrame.size)
        content.autoresizingMask = [.width, .height]
        panel.contentView = content
        window.addChildWindow(panel, ordered: .above)
        self.panel = panel
    }

    func remove() {
        if let panel {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        panel = nil
    }
    #endif

    /// `style` when given, else the anchor control's style, else the appearance preset.
    static func style(_ style: LumenStyle?, for view: LumenPlatformView) -> LumenStyle {
        if let style { return style }
        if let control = view as? LumenControlView { return control.style }
        #if canImport(UIKit)
        return LumenStyle.preset(isDark: view.traitCollection.userInterfaceStyle != .light)
        #else
        return LumenStyle.preset(isDark: view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        #endif
    }

    /// The system's Reduce Motion setting.
    static var prefersReducedMotion: Bool {
        #if canImport(UIKit)
        return UIAccessibility.isReduceMotionEnabled
        #else
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }
}
