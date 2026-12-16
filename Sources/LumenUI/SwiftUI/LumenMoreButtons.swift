import SwiftUI

// SwiftUI wrappers for the slide-to-confirm, split, action and transport
// buttons. Each takes exactly the size SwiftUI gives it.

// MARK: - Slide to confirm

/// Drag the thumb to the end to confirm.
///
///     LumenSlideToConfirm("Slide to delete", confirmedTitle: "Deleted") { deleteItem() }
///         .frame(width: 300, height: 52)
public struct LumenSlideToConfirm: View {
    let title: String
    let confirmedTitle: String
    let resetsAfter: Double?
    let action: () -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter resetsAfter: seconds before it slides back after confirming; nil stays confirmed.
    public init(_ title: String, confirmedTitle: String = "Done", resetsAfter: Double? = 1.5,
                action: @escaping () -> Void) {
        self.title = title
        self.confirmedTitle = confirmedTitle
        self.resetsAfter = resetsAfter
        self.action = action
    }

    public var body: some View {
        LumenSlideRepresentable(slide: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenSlideRepresentable {
    let slide: LumenSlideToConfirm
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var action: () -> Void = {}
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenSlideButtonView {
        let view = LumenSlideButtonView(frame: .zero)
        view.onConfirm = { coordinator.action() }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenSlideButtonView, _ coordinator: Coordinator) {
        coordinator.action = slide.action
        if view.title != slide.title { view.title = slide.title }
        if view.confirmedTitle != slide.confirmedTitle { view.confirmedTitle = slide.confirmedTitle }
        view.resetsAfter = slide.resetsAfter
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Split button

/// A main action with a menu segment beside it.
///
///     LumenSplitButton("Export", items: [
///         LumenMenuItem("PDF"), LumenMenuItem("PNG"), LumenMenuItem("Stems")
///     ], style: .unfold, action: { exportDefault() }) { index in export(index) }
///     .frame(height: 40)
public struct LumenSplitButton: View {
    private let title: String
    private let items: [LumenMenuItem]
    private let menuStyle: LumenMenuStyle
    private let action: () -> Void
    private let onSelect: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, items: [LumenMenuItem], style: LumenMenuStyle = .liquid,
                action: @escaping () -> Void, onSelect: @escaping (Int) -> Void) {
        self.title = title
        self.items = items
        self.menuStyle = style
        self.action = action
        self.onSelect = onSelect
    }

    public var body: some View {
        LumenPopupButtonRepresentable(title: title, items: items, menuStyle: menuStyle,
                                      selection: nil, action: onSelect,
                                      style: style, isEnabled: isEnabled, reduceMotion: reduceMotion,
                                      primaryAction: action)
            .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Action button

/// Floating action button that fans out into a few actions.
///
///     LumenActionButton("New", items: [
///         .init("Camera", systemImage: "camera.fill"),
///         .init("Photo", systemImage: "photo"),
///         .init("Voice", systemImage: "mic.fill")
///     ], anchor: .bottomTrailing) { index in create(index) }
///     .frame(width: 220, height: 200)
public struct LumenActionButton: View {
    let title: String
    let items: [LumenRadialItem]
    let anchor: LumenActionButtonView.Anchor
    let onSelect: (Int) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, items: [LumenRadialItem], anchor: LumenActionButtonView.Anchor = .bottom,
                onSelect: @escaping (Int) -> Void) {
        self.title = title
        self.items = items
        self.anchor = anchor
        self.onSelect = onSelect
    }

    public var body: some View {
        LumenActionRepresentable(button: self, style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenActionRepresentable {
    let button: LumenActionButton
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var onSelect: (Int) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenActionButtonView {
        let view = LumenActionButtonView(frame: .zero)
        view.onSelect = { coordinator.onSelect($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenActionButtonView, _ coordinator: Coordinator) {
        coordinator.onSelect = button.onSelect
        if view.title != button.title { view.title = button.title }
        if view.items != button.items { view.items = button.items }
        if view.anchor != button.anchor { view.anchor = button.anchor }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Transport

/// Play / pause, stop and record (plus optional rewind and fast forward).
///
///     LumenTransport(isPlaying: $playing, isRecording: $recording)
///         .frame(width: 200, height: 60)
public struct LumenTransport: View {
    @Binding var isPlaying: Bool
    @Binding var isRecording: Bool
    let buttons: [LumenTransportView.Kind]
    let isJoined: Bool
    let onPress: (LumenTransportView.Kind) -> Void

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isPlaying: Binding<Bool>, isRecording: Binding<Bool> = .constant(false),
                buttons: [LumenTransportView.Kind] = [.play, .stop, .record],
                isJoined: Bool = true,
                onPress: @escaping (LumenTransportView.Kind) -> Void = { _ in }) {
        self._isPlaying = isPlaying
        self._isRecording = isRecording
        self.buttons = buttons
        self.isJoined = isJoined
        self.onPress = onPress
    }

    public var body: some View {
        LumenTransportRepresentable(transport: self, isPlaying: $isPlaying, isRecording: $isRecording,
                                    style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
    }
}

@MainActor
struct LumenTransportRepresentable {
    let transport: LumenTransport
    @Binding var isPlaying: Bool
    @Binding var isRecording: Bool
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var isPlaying: Binding<Bool>?
        var isRecording: Binding<Bool>?
        var onPress: (LumenTransportView.Kind) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func make(_ coordinator: Coordinator) -> LumenTransportView {
        let view = LumenTransportView(frame: .zero)
        view.onPlayingChange = { coordinator.isPlaying?.wrappedValue = $0 }
        view.onRecordingChange = { coordinator.isRecording?.wrappedValue = $0 }
        view.onPress = { coordinator.onPress($0) }
        update(view, coordinator)
        return view
    }

    private func update(_ view: LumenTransportView, _ coordinator: Coordinator) {
        coordinator.isPlaying = $isPlaying
        coordinator.isRecording = $isRecording
        coordinator.onPress = transport.onPress
        if view.buttons != transport.buttons { view.buttons = transport.buttons }
        if view.isJoined != transport.isJoined { view.isJoined = transport.isJoined }
        if view.isPlaying != isPlaying { view.isPlaying = isPlaying }
        if view.isRecording != isRecording { view.isRecording = isRecording }
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenSlideRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenSlideButtonView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenSlideButtonView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenSlideButtonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 280, height: proposal.height ?? 52)
    }
}

extension LumenActionRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenActionButtonView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenActionButtonView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenActionButtonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 240, height: proposal.height ?? 200)
    }
}

extension LumenTransportRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenTransportView { make(context.coordinator) }
    func updateUIView(_ uiView: LumenTransportView, context: Context) { update(uiView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenTransportView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width, height: proposal.height ?? 64)
    }
}
#elseif canImport(AppKit)
extension LumenSlideRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenSlideButtonView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenSlideButtonView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenSlideButtonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 280, height: proposal.height ?? 48)
    }
}

extension LumenActionRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenActionButtonView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenActionButtonView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenActionButtonView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 240, height: proposal.height ?? 200)
    }
}

extension LumenTransportRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenTransportView { make(context.coordinator) }
    func updateNSView(_ nsView: LumenTransportView, context: Context) { update(nsView, context.coordinator) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenTransportView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.intrinsicContentSize.width, height: proposal.height ?? 56)
    }
}
#endif
