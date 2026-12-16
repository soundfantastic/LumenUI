import SwiftUI

/// SwiftUI liquid segmented control backed by `LumenSegmentedView`.
///
///     @State var range = 1
///     LumenSegmentedPicker("Range", selection: $range, titles: ["Day", "Week", "Month"])
///         .frame(width: 280, height: 40)
public struct LumenSegmentedPicker: View {
    @Binding private var selection: Int
    private let label: String
    private let titles: [String]

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Picker", selection: Binding<Int>, titles: [String]) {
        self._selection = selection
        self.label = label
        self.titles = titles
    }

    public var body: some View {
        LumenSegmentedRepresentable(selection: $selection,
                                    label: label,
                                    titles: titles,
                                    style: style,
                                    isEnabled: isEnabled,
                                    reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenSegmentedRepresentable {
    @Binding var selection: Int
    let label: String
    let titles: [String]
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

    private func makeControl(coordinator: Coordinator) -> LumenSegmentedView {
        let view = LumenSegmentedView(frame: .zero)
        view.onSelectionChange = { coordinator.selection.wrappedValue = $0 }
        updateControl(view, coordinator: coordinator)
        return view
    }

    private func updateControl(_ view: LumenSegmentedView, coordinator: Coordinator) {
        coordinator.selection = $selection

        view.label = label
        view.titles = titles
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && view.selectedIndex != selection {
            view.selectedIndex = selection
        }
    }
}

#if canImport(UIKit)
extension LumenSegmentedRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenSegmentedView {
        makeControl(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenSegmentedView, context: Context) {
        updateControl(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenSegmentedRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenSegmentedView {
        makeControl(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenSegmentedView, context: Context) {
        updateControl(nsView, coordinator: context.coordinator)
    }
}
#endif
