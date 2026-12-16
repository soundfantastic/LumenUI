import SwiftUI

/// SwiftUI list row backed by `LumenListRowView`.
///
/// Rows are 48 points tall (60 with a subtitle). Pass `height:` for another
/// size; text, icon, accessory and swipe actions scale with it.
///
///     VStack(spacing: 0) {
///         LumenListRow("Wi-Fi", systemImage: "wifi", accessory: .value("Home"), position: .first) { … }
///         LumenListRow("Airplane mode", systemImage: "airplane", iconColor: .orange,
///                      accessory: .toggle($airplane), position: .last)
///     }
///
///     LumenListRow("Inbox", subtitle: "3 new", actions: [
///         LumenRowAction("Delete", systemImage: "trash", isDestructive: true) { delete() }
///     ])
public struct LumenListRow: View {
    public enum Accessory {
        case none
        case chevron
        /// Shows a checkmark when true.
        case checkmark(Bool)
        case value(String)
        case badge(Int)
        case toggle(Binding<Bool>)
    }

    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let iconColor: Color?
    private let accessory: Accessory
    private let position: LumenRowPosition
    private let isSelected: Bool
    private let actions: [LumenRowAction]
    private let height: CGFloat?
    private let action: (() -> Void)?

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String,
                subtitle: String? = nil,
                systemImage: String? = nil,
                iconColor: Color? = nil,
                accessory: Accessory = .none,
                position: LumenRowPosition = .plain,
                isSelected: Bool = false,
                actions: [LumenRowAction] = [],
                height: CGFloat? = nil,
                action: (() -> Void)? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.iconColor = iconColor
        self.accessory = accessory
        self.position = position
        self.isSelected = isSelected
        self.actions = actions
        self.height = height
        self.action = action
    }

    public var body: some View {
        LumenListRowRepresentable(title: title, subtitle: subtitle, systemImage: systemImage,
                                  iconColor: iconColor, accessory: accessory, position: position,
                                  isSelected: isSelected, actions: actions, action: action,
                                  style: style, isEnabled: isEnabled, reduceMotion: reduceMotion)
            .frame(height: height ?? ((subtitle ?? "").isEmpty ? 48 : 60))
    }
}

@MainActor
struct LumenListRowRepresentable {
    let title: String
    let subtitle: String?
    let systemImage: String?
    let iconColor: Color?
    let accessory: LumenListRow.Accessory
    let position: LumenRowPosition
    let isSelected: Bool
    let actions: [LumenRowAction]
    let action: (() -> Void)?
    let style: LumenStyle
    let isEnabled: Bool
    let reduceMotion: Bool

    final class Coordinator {
        var action: (() -> Void)?
        var toggle: Binding<Bool>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func makeRow(coordinator: Coordinator) -> LumenListRowView {
        let view = LumenListRowView(frame: .zero)
        view.onTap = { coordinator.action?() }
        view.onToggle = { coordinator.toggle?.wrappedValue = $0 }
        updateRow(view, coordinator: coordinator)
        return view
    }

    private func updateRow(_ view: LumenListRowView, coordinator: Coordinator) {
        coordinator.action = action
        view.title = title
        view.subtitle = subtitle
        view.systemImage = systemImage
        view.iconColor = iconColor.map { LumenStyle.rgba($0) }
        view.position = position
        view.isSelected = isSelected
        view.actions = actions
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        let mapped: LumenRowAccessory
        coordinator.toggle = nil
        switch accessory {
        case .none: mapped = .none
        case .chevron: mapped = .chevron
        case .checkmark(let on): mapped = on ? .checkmark : .none
        case .value(let text): mapped = .value(text)
        case .badge(let count): mapped = .badge(count)
        case .toggle(let binding):
            coordinator.toggle = binding
            mapped = .toggle(binding.wrappedValue)
        }
        if view.accessory != mapped { view.accessory = mapped }
    }
}

#if canImport(UIKit)
extension LumenListRowRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenListRowView {
        makeRow(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenListRowView, context: Context) {
        updateRow(uiView, coordinator: context.coordinator)
    }

    /// Exactly the size SwiftUI lays out. Without this the row's intrinsic
    /// height wins and the row spills into the next one when resized.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LumenListRowView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? uiView.intrinsicContentSize.height)
    }
}
#elseif canImport(AppKit)
extension LumenListRowRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenListRowView {
        makeRow(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenListRowView, context: Context) {
        updateRow(nsView, coordinator: context.coordinator)
    }

    /// Exactly the size SwiftUI lays out. Without this the row's intrinsic
    /// height wins and the row spills into the next one when resized.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LumenListRowView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? nsView.intrinsicContentSize.height)
    }
}
#endif
