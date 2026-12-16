import SwiftUI

public extension View {
    /// Shows `text` in a Metal-drawn tooltip after the pointer rests on this
    /// view for half a second, or after a long press on touch screens.
    ///
    ///     LumenKnob("Drive", value: $drive)
    ///         .lumenTooltip("Drive")
    func lumenTooltip(_ text: String) -> some View {
        modifier(LumenTooltipModifier(text: text))
    }

    /// Shows a Metal-drawn toast at the top of the window whenever `toast`
    /// is set, and sets it back to nil once the toast has left.
    ///
    ///     @State private var toast: LumenToast?
    ///     …
    ///     .lumenToast($toast)
    ///     Button("Save") { toast = LumenToast("Preset saved", kind: .success) }
    func lumenToast(_ toast: Binding<LumenToast?>) -> some View {
        modifier(LumenToastModifier(toast: toast))
    }
}

// MARK: - Tooltip

struct LumenTooltipModifier: ViewModifier {
    let text: String

    @State private var isVisible = false
    @State private var isHovering = false
    @Environment(\.lumenStyle) private var style

    func body(content: Content) -> some View {
        content
            .background(LumenTooltipAnchor(text: text, isVisible: isVisible, style: style))
            .onHover { inside in
                isHovering = inside
                if inside {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        if isHovering { isVisible = true }
                    }
                } else {
                    isVisible = false
                }
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    isVisible = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        if !isHovering { isVisible = false }
                    }
                }
            )
            .simultaneousGesture(TapGesture().onEnded { isVisible = false })
    }
}

/// An invisible view behind the content that knows where it is on screen.
struct LumenTooltipAnchor {
    let text: String
    let isVisible: Bool
    let style: LumenStyle

    final class Coordinator {
        var isShowing = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    fileprivate func update(_ view: LumenPlatformView, coordinator: Coordinator) {
        if isVisible && !coordinator.isShowing {
            coordinator.isShowing = true
            let text = self.text
            let style = self.style
            DispatchQueue.main.async { [weak view] in
                MainActor.assumeIsolated {
                    guard let view else { return }
                    LumenTooltip.show(text, from: view, style: style)
                }
            }
        } else if !isVisible && coordinator.isShowing {
            coordinator.isShowing = false
            LumenTooltip.hide(from: view)
        }
    }
}

// MARK: - Toast

struct LumenToastModifier: ViewModifier {
    @Binding var toast: LumenToast?
    @Environment(\.lumenStyle) private var style

    func body(content: Content) -> some View {
        content.background(LumenToastAnchor(toast: $toast, style: style))
    }
}

struct LumenToastAnchor {
    @Binding var toast: LumenToast?
    let style: LumenStyle

    final class Coordinator {
        var shownID: UUID?
        var binding: Binding<LumenToast?>

        init(binding: Binding<LumenToast?>) {
            self.binding = binding
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(binding: $toast) }

    @MainActor
    fileprivate func update(_ view: LumenPlatformView, coordinator: Coordinator) {
        coordinator.binding = $toast
        guard toast?.id != coordinator.shownID else { return }

        if let toast {
            coordinator.shownID = toast.id
            let style = self.style
            DispatchQueue.main.async { [weak view, weak coordinator] in
                MainActor.assumeIsolated {
                    guard let view else { return }
                    LumenToastCenter.show(toast, from: view, style: style) { id in
                        guard let coordinator else { return }
                        if coordinator.shownID == id { coordinator.shownID = nil }
                        if coordinator.binding.wrappedValue?.id == id {
                            coordinator.binding.wrappedValue = nil
                        }
                    }
                }
            }
        } else if let shown = coordinator.shownID {
            coordinator.shownID = nil
            LumenToastCenter.dismiss(id: shown)
        }
    }
}

// MARK: - Platform anchors

#if canImport(UIKit)
/// Transparent and untouchable: only there to be found in the window.
final class LumenAnchorView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        isUserInteractionEnabled = false
    }
}

extension LumenTooltipAnchor: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenAnchorView { LumenAnchorView(frame: .zero) }
    func updateUIView(_ uiView: LumenAnchorView, context: Context) { update(uiView, coordinator: context.coordinator) }
}

extension LumenToastAnchor: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenAnchorView { LumenAnchorView(frame: .zero) }
    func updateUIView(_ uiView: LumenAnchorView, context: Context) { update(uiView, coordinator: context.coordinator) }
}
#elseif canImport(AppKit)
/// Transparent and click-through: only there to be found in the window.
final class LumenAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
}

extension LumenTooltipAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenAnchorView { LumenAnchorView(frame: .zero) }
    func updateNSView(_ nsView: LumenAnchorView, context: Context) { update(nsView, coordinator: context.coordinator) }
}

extension LumenToastAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenAnchorView { LumenAnchorView(frame: .zero) }
    func updateNSView(_ nsView: LumenAnchorView, context: Context) { update(nsView, coordinator: context.coordinator) }
}
#endif
