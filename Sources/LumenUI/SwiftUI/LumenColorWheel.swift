import SwiftUI

/// SwiftUI color wheel backed by `LumenColorWheelView`.
///
///     @State var accent = LumenHSB(hue: 0.58, saturation: 0.7, brightness: 1)
///
///     LumenColorWheel("Accent", selection: $accent)
///         .frame(width: 240)
///
///     Circle().fill(accent.color)                    // SwiftUI Color
///     LumenStyle(accent: accent.rgba, ...)           // restyle Lumen controls
public struct LumenColorWheel: View {
    @Binding private var selection: LumenHSB
    private let label: String
    private let defaultSelection: LumenHSB?
    private let showsLoupe: Bool?
    private let onEditingChanged: (Bool) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `showsLoupe` nil = on for touch screens, off on the Mac.
    public init(_ label: String = "Color",
                selection: Binding<LumenHSB>,
                defaultSelection: LumenHSB? = nil,
                showsLoupe: Bool? = nil,
                onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._selection = selection
        self.label = label
        self.defaultSelection = defaultSelection
        self.showsLoupe = showsLoupe
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        LumenColorWheelRepresentable(selection: $selection,
                                     label: label,
                                     defaultSelection: defaultSelection,
                                     showsLoupe: showsLoupe,
                                     style: style,
                                     isEnabled: isEnabled,
                                     reduceMotion: reduceMotion,
                                     onEditingChanged: onEditingChanged)
            .aspectRatio(1, contentMode: .fit)
    }
}

@MainActor
struct LumenColorWheelRepresentable {
    @Binding var selection: LumenHSB
    let label: String
    let defaultSelection: LumenHSB?
    let showsLoupe: Bool?
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool
    let onEditingChanged: (Bool) -> Void

    final class Coordinator {
        var selection: Binding<LumenHSB>
        var onEditingChanged: (Bool) -> Void

        init(selection: Binding<LumenHSB>, onEditingChanged: @escaping (Bool) -> Void) {
            self.selection = selection
            self.onEditingChanged = onEditingChanged
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection, onEditingChanged: onEditingChanged)
    }

    private func makeWheel(coordinator: Coordinator) -> LumenColorWheelView {
        let view = LumenColorWheelView(frame: .zero)
        view.onSelectionChange = { coordinator.selection.wrappedValue = $0 }
        view.onEditingChanged = { coordinator.onEditingChanged($0) }
        updateWheel(view, coordinator: coordinator)
        return view
    }

    private func updateWheel(_ view: LumenColorWheelView, coordinator: Coordinator) {
        coordinator.selection = $selection
        coordinator.onEditingChanged = onEditingChanged

        view.label = label
        view.defaultSelection = defaultSelection
        if let showsLoupe { view.showsLoupe = showsLoupe }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && view.selection != selection {
            view.selection = selection
        }
    }
}

#if canImport(UIKit)
extension LumenColorWheelRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenColorWheelView {
        makeWheel(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenColorWheelView, context: Context) {
        updateWheel(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenColorWheelRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenColorWheelView {
        makeWheel(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenColorWheelView, context: Context) {
        updateWheel(nsView, coordinator: context.coordinator)
    }
}
#endif
