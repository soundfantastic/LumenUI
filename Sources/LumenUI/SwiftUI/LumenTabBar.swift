import SwiftUI

/// SwiftUI gooey tab bar backed by `LumenTabBarView`.
///
///     @State var tab = 0
///
///     LumenTabBar(selection: $tab, items: [
///         .init("Home", systemImage: "house.fill"),
///         .init("Music", systemImage: "music.note"),
///         .init("Search", systemImage: "magnifyingglass"),
///         .init("Profile", systemImage: "person.fill")
///     ])
///     .frame(height: 96)            // the bar sits at the bottom; the bubble rises above it
public struct LumenTabBar: View {
    @Binding private var selection: Int
    private let label: String
    private let items: [LumenTabItem]
    private let showsTitles: Bool

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Tabs",
                selection: Binding<Int>,
                items: [LumenTabItem],
                showsTitles: Bool = true) {
        self._selection = selection
        self.label = label
        self.items = items
        self.showsTitles = showsTitles
    }

    public var body: some View {
        LumenTabBarRepresentable(selection: $selection,
                                 label: label,
                                 items: items,
                                 showsTitles: showsTitles,
                                 style: style,
                                 isEnabled: isEnabled,
                                 reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenTabBarRepresentable {
    @Binding var selection: Int
    let label: String
    let items: [LumenTabItem]
    let showsTitles: Bool
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var selection: Binding<Int>

        init(selection: Binding<Int>) {
            self.selection = selection
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    private func makeBar(coordinator: Coordinator) -> LumenTabBarView {
        let view = LumenTabBarView(frame: .zero)
        view.onSelectionChange = { coordinator.selection.wrappedValue = $0 }
        updateBar(view, coordinator: coordinator)
        return view
    }

    private func updateBar(_ view: LumenTabBarView, coordinator: Coordinator) {
        coordinator.selection = $selection

        view.label = label
        if view.items != items { view.items = items }
        view.showsTitles = showsTitles
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if view.selectedIndex != selection {
            view.selectedIndex = selection
        }
    }
}

#if canImport(UIKit)
extension LumenTabBarRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenTabBarView {
        makeBar(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenTabBarView, context: Context) {
        updateBar(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenTabBarRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenTabBarView {
        makeBar(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenTabBarView, context: Context) {
        updateBar(nsView, coordinator: context.coordinator)
    }
}
#endif
