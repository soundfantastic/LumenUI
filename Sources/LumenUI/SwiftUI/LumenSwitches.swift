import SwiftUI

/// SwiftUI pill toggle backed by `LumenSwitchView`.
///
///     LumenToggle("Bypass", isOn: $bypass)
///         .frame(width: 64)
public struct LumenToggle: View {
    @Binding private var isOn: Bool
    private let label: String

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Toggle", isOn: Binding<Bool>) {
        self._isOn = isOn
        self.label = label
    }

    public var body: some View {
        LumenSwitchRepresentable(isOn: $isOn,
                                 label: label,
                                 variant: .pill,
                                 behavior: .latching,
                                 style: style,
                                 isEnabled: isEnabled,
                                 reduceMotion: reduceMotion)
            .aspectRatio(1.8, contentMode: .fit)
    }
}

/// SwiftUI stomp button with LED, backed by `LumenSwitchView`.
///
///     LumenStompButton("Drive", isOn: $drive)
///         .frame(width: 80)
///
///     LumenStompButton("Tap", isOn: $held, momentary: true)
public struct LumenStompButton: View {
    @Binding private var isOn: Bool
    private let label: String
    private let momentary: Bool

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ label: String = "Stomp", isOn: Binding<Bool>, momentary: Bool = false) {
        self._isOn = isOn
        self.label = label
        self.momentary = momentary
    }

    public var body: some View {
        LumenSwitchRepresentable(isOn: $isOn,
                                 label: label,
                                 variant: .stomp,
                                 behavior: momentary ? .momentary : .latching,
                                 style: style,
                                 isEnabled: isEnabled,
                                 reduceMotion: reduceMotion)
            .aspectRatio(0.85, contentMode: .fit)
    }
}

@MainActor
struct LumenSwitchRepresentable {
    @Binding var isOn: Bool
    let label: String
    let variant: LumenSwitchView.Variant
    let behavior: LumenSwitchView.Behavior
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var isOn: Binding<Bool>

        init(isOn: Binding<Bool>) {
            self.isOn = isOn
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(isOn: $isOn)
    }

    private func makeSwitch(coordinator: Coordinator) -> LumenSwitchView {
        let view = LumenSwitchView(frame: .zero)
        view.onChange = { coordinator.isOn.wrappedValue = $0 }
        updateSwitch(view, coordinator: coordinator)
        return view
    }

    private func updateSwitch(_ view: LumenSwitchView, coordinator: Coordinator) {
        coordinator.isOn = $isOn

        view.label = label
        view.variant = variant
        view.behavior = behavior
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if !view.isTracking && view.isOn != isOn {
            view.isOn = isOn
        }
    }
}

#if canImport(UIKit)
extension LumenSwitchRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenSwitchView {
        makeSwitch(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenSwitchView, context: Context) {
        updateSwitch(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenSwitchRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenSwitchView {
        makeSwitch(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenSwitchView, context: Context) {
        updateSwitch(nsView, coordinator: context.coordinator)
    }
}
#endif
