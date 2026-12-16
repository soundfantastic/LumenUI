import SwiftUI

/// SwiftUI radial menu backed by `LumenRadialMenuView`.
///
///     LumenRadialMenu("Actions", items: [
///         .init("Edit", systemImage: "pencil"),
///         .init("Copy", systemImage: "doc.on.doc"),
///         .init("Favorite", systemImage: "star.fill"),
///         .init("Share", systemImage: "square.and.arrow.up"),
///         .init("Delete", systemImage: "trash")
///     ]) { index in perform(index) }
///     .frame(width: 240, height: 240)
///
/// The frame is the area the petals open into. While closed only the center
/// button takes touches, so the menu can float over other content.
/// For a fan above the button: `startAngle: .pi, sweep: -.pi`.
public struct LumenRadialMenu: View {
    private let label: String
    private let items: [LumenRadialItem]
    private let startAngle: Double
    private let sweep: Double
    private let radius: CGFloat?
    private let onOpenChange: (Bool) -> Void
    private let onSelect: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Menu",
                items: [LumenRadialItem],
                startAngle: Double = .pi / 2,
                sweep: Double = -2 * .pi,
                radius: CGFloat? = nil,
                onOpenChange: @escaping (Bool) -> Void = { _ in },
                onSelect: @escaping (Int) -> Void) {
        self.label = label
        self.items = items
        self.startAngle = startAngle
        self.sweep = sweep
        self.radius = radius
        self.onOpenChange = onOpenChange
        self.onSelect = onSelect
    }

    public var body: some View {
        LumenRadialMenuRepresentable(label: label,
                                     items: items,
                                     startAngle: startAngle,
                                     sweep: sweep,
                                     radius: radius,
                                     style: style,
                                     isEnabled: isEnabled,
                                     reduceMotion: reduceMotion,
                                     onOpenChange: onOpenChange,
                                     onSelect: onSelect)
    }
}

@MainActor
struct LumenRadialMenuRepresentable {
    let label: String
    let items: [LumenRadialItem]
    let startAngle: Double
    let sweep: Double
    let radius: CGFloat?
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onOpenChange: (Bool) -> Void
    let onSelect: (Int) -> Void

    final class Coordinator {
        var onOpenChange: (Bool) -> Void = { _ in }
        var onSelect: (Int) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func makeMenu(coordinator: Coordinator) -> LumenRadialMenuView {
        let view = LumenRadialMenuView(frame: .zero)
        view.onSelect = { coordinator.onSelect($0) }
        view.onOpenChange = { coordinator.onOpenChange($0) }
        updateMenu(view, coordinator: coordinator)
        return view
    }

    private func updateMenu(_ view: LumenRadialMenuView, coordinator: Coordinator) {
        coordinator.onSelect = onSelect
        coordinator.onOpenChange = onOpenChange

        view.label = label
        if view.items != items { view.items = items }
        if view.startAngle != startAngle { view.startAngle = startAngle }
        if view.sweep != sweep { view.sweep = sweep }
        if view.radius != radius { view.radius = radius }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

#if canImport(UIKit)
extension LumenRadialMenuRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenRadialMenuView {
        makeMenu(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenRadialMenuView, context: Context) {
        updateMenu(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenRadialMenuRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenRadialMenuView {
        makeMenu(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenRadialMenuView, context: Context) {
        updateMenu(nsView, coordinator: context.coordinator)
    }
}
#endif
