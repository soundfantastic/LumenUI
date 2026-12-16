import SwiftUI

/// SwiftUI text field with Metal-drawn chrome, backed by `LumenTextFieldView`.
///
///     LumenTextField("Email", text: $email,
///                    isInvalid: !email.isEmpty && !email.contains("@"),
///                    onSubmit: signIn)
///
///     LumenTextField("Password", text: $password, isSecure: true, isFocused: $passwordFocused)
///
/// Height defaults to 60 points (room for the floating label). Below 56 points
/// the title acts as a plain placeholder.
public struct LumenTextField: View {
    @Binding private var text: String
    private let title: String
    private let isSecure: Bool
    private let isInvalid: Bool
    private let isFocused: Binding<Bool>?
    private let onSubmit: () -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String,
                text: Binding<String>,
                isSecure: Bool = false,
                isInvalid: Bool = false,
                isFocused: Binding<Bool>? = nil,
                onSubmit: @escaping () -> Void = {}) {
        self._text = text
        self.title = title
        self.isSecure = isSecure
        self.isInvalid = isInvalid
        self.isFocused = isFocused
        self.onSubmit = onSubmit
    }

    public var body: some View {
        LumenTextFieldRepresentable(text: $text,
                                    title: title,
                                    isSecure: isSecure,
                                    isInvalid: isInvalid,
                                    isFocused: isFocused,
                                    onSubmit: onSubmit,
                                    style: style,
                                    isEnabled: isEnabled,
                                    reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenTextFieldRepresentable {
    @Binding var text: String
    let title: String
    let isSecure: Bool
    let isInvalid: Bool
    let isFocused: Binding<Bool>?
    let onSubmit: () -> Void
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var text: Binding<String>
        var isFocused: Binding<Bool>?
        var onSubmit: () -> Void

        init(text: Binding<String>, isFocused: Binding<Bool>?, onSubmit: @escaping () -> Void) {
            self.text = text
            self.isFocused = isFocused
            self.onSubmit = onSubmit
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, isFocused: isFocused, onSubmit: onSubmit)
    }

    private func makeField(coordinator: Coordinator) -> LumenTextFieldView {
        let view = LumenTextFieldView(frame: .zero)
        view.onTextChange = { coordinator.text.wrappedValue = $0 }
        view.onSubmit = { coordinator.onSubmit() }
        view.onFocusChange = { focused in
            if let binding = coordinator.isFocused, binding.wrappedValue != focused {
                binding.wrappedValue = focused
            }
        }
        updateField(view, coordinator: coordinator)
        return view
    }

    private func updateField(_ view: LumenTextFieldView, coordinator: Coordinator) {
        coordinator.text = $text
        coordinator.isFocused = isFocused
        coordinator.onSubmit = onSubmit

        view.title = title
        view.isSecure = isSecure
        view.isInvalid = isInvalid
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if view.text != text {
            view.text = text
        }

        // Focus changes from SwiftUI wait for the update pass to finish.
        if let wanted = isFocused?.wrappedValue, wanted != view.hasFocus {
            DispatchQueue.main.async { [weak view] in
                MainActor.assumeIsolated {
                    guard let view, view.hasFocus != wanted else { return }
                    if wanted { view.focus() } else { view.unfocus() }
                }
            }
        }
    }
}

#if canImport(UIKit)
extension LumenTextFieldRepresentable: UIViewRepresentable {
    /// Takes the size SwiftUI offers, so the control never draws outside its frame.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenTextFieldView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 280, height: proposal.height ?? uiView.intrinsicContentSize.height)
    }

    func makeUIView(context: Context) -> LumenTextFieldView {
        makeField(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenTextFieldView, context: Context) {
        updateField(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenTextFieldRepresentable: NSViewRepresentable {
    /// Takes the size SwiftUI offers, so the control never draws outside its frame.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenTextFieldView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 280, height: proposal.height ?? nsView.intrinsicContentSize.height)
    }

    func makeNSView(context: Context) -> LumenTextFieldView {
        makeField(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenTextFieldView, context: Context) {
        updateField(nsView, coordinator: context.coordinator)
    }
}
#endif
