import SwiftUI

/// SwiftUI action menu: a button that opens a Metal-drawn popup menu.
///
///     LumenMenu("Options", items: [
///         LumenMenuItem("Duplicate", systemImage: "plus.square.on.square"),
///         LumenMenuItem("Delete", systemImage: "trash", isDestructive: true)
///     ], style: .liquid) { index in
///         perform(index)
///     }
public struct LumenMenu: View {
    private let title: String
    private let items: [LumenMenuItem]
    private let menuStyle: LumenMenuStyle
    private let action: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, items: [LumenMenuItem], style: LumenMenuStyle = .liquid,
                action: @escaping (Int) -> Void) {
        self.title = title
        self.items = items
        self.menuStyle = style
        self.action = action
    }

    public var body: some View {
        LumenPopupButtonRepresentable(title: title, items: items, menuStyle: menuStyle,
                                      selection: nil, action: action,
                                      style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// SwiftUI picker shown as a popup button; the menu marks the selection.
///
///     LumenPicker("Channel", selection: $channel,
///                 items: (1...16).map { LumenMenuItem("Channel \($0)") }, style: .drum)
public struct LumenPicker: View {
    private let title: String
    @Binding private var selection: Int
    private let items: [LumenMenuItem]
    private let menuStyle: LumenMenuStyle

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, selection: Binding<Int>, items: [LumenMenuItem],
                style: LumenMenuStyle = .liquid) {
        self.title = title
        self._selection = selection
        self.items = items
        self.menuStyle = style
    }

    public var body: some View {
        LumenPopupButtonRepresentable(title: title, items: items, menuStyle: menuStyle,
                                      selection: $selection, action: { _ in },
                                      style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
            .fixedSize(horizontal: true, vertical: false)
    }
}

@MainActor
struct LumenPopupButtonRepresentable {
    let title: String
    let items: [LumenMenuItem]
    let menuStyle: LumenMenuStyle
    let selection: Binding<Int>?
    let action: (Int) -> Void
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    var primaryAction: (() -> Void)? = nil

    final class Coordinator {
        var selection: Binding<Int>?
        var action: (Int) -> Void
        var primaryAction: (() -> Void)?

        init(selection: Binding<Int>?, action: @escaping (Int) -> Void) {
            self.selection = selection
            self.action = action
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: selection, action: action)
    }

    private func makeButton(coordinator: Coordinator) -> LumenPopupButtonView {
        let view = LumenPopupButtonView(frame: .zero)
        view.onSelect = { index in
            coordinator.selection?.wrappedValue = index
            coordinator.action(index)
        }
        updateButton(view, coordinator: coordinator)
        return view
    }

    private func updateButton(_ view: LumenPopupButtonView, coordinator: Coordinator) {
        coordinator.selection = selection
        coordinator.action = action
        coordinator.primaryAction = primaryAction
        if (primaryAction == nil) != (view.primaryAction == nil) {
            view.primaryAction = primaryAction == nil ? nil : { coordinator.primaryAction?() }
        }

        view.title = title
        if view.items != items { view.items = items }
        view.menuStyle = menuStyle
        view.showsSelection = selection != nil
        if let selection, view.selectedIndex != selection.wrappedValue {
            view.selectedIndex = selection.wrappedValue
        }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

#if canImport(UIKit)
extension LumenPopupButtonRepresentable: UIViewRepresentable {
    /// Takes the size SwiftUI offers, so the control never draws outside its frame.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenPopupButtonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width, height: proposal.height ?? uiView.intrinsicContentSize.height)
    }

    func makeUIView(context: Context) -> LumenPopupButtonView {
        makeButton(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenPopupButtonView, context: Context) {
        updateButton(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenPopupButtonRepresentable: NSViewRepresentable {
    /// Takes the size SwiftUI offers, so the control never draws outside its frame.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenPopupButtonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.intrinsicContentSize.width, height: proposal.height ?? nsView.intrinsicContentSize.height)
    }

    func makeNSView(context: Context) -> LumenPopupButtonView {
        makeButton(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenPopupButtonView, context: Context) {
        updateButton(nsView, coordinator: context.coordinator)
    }
}
#endif
