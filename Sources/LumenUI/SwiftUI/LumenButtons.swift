import SwiftUI

/// Tap button: `.ripple` (default), `.aurora`, `.jelly`, a momentary `.keycap`,
/// `.magnetic`, `.neon` or `.arcade`.
///
///     LumenButton("Continue") { submit() }
///         .frame(width: 180, height: 48)
///
///     @State var phase: LumenButton.Phase = .idle
///     LumenButton("Upload", phase: $phase) {
///         phase = .loading
///         Task { await upload(); phase = .done }
///     }
///
///     LumenButton("Get started", variant: .aurora) { start() }
///         .frame(width: 180, height: 60)       // aurora keeps 8 pt around for its glow
///
///     LumenButton("Continue", variant: .magnetic) { next() }   // 6 pt around for its lean
///     LumenButton("PLAY", variant: .neon) { play() }           // 8 pt around for its glow
///     LumenButton("FIRE", variant: .arcade) { fire() }         // round, keeps a square shape
public struct LumenButton: View {
    public enum Variant {
        case ripple, aurora, jelly, keycap, magnetic, neon, arcade
    }

    public typealias Phase = LumenButtonView.Phase

    private let title: String
    private let variant: Variant
    private let phase: Binding<Phase>?
    private let cornerRadius: CGFloat?
    private let action: () -> Void

    public init(_ title: String,
                variant: Variant = .ripple,
                phase: Binding<Phase>? = nil,
                cornerRadius: CGFloat? = nil,
                action: @escaping () -> Void) {
        self.title = title
        self.variant = variant
        self.phase = phase
        self.cornerRadius = cornerRadius
        self.action = action
    }

    private var viewVariant: LumenButtonView.Variant {
        switch variant {
        case .ripple: .ripple
        case .aurora: .aurora
        case .jelly: .jelly
        case .keycap: .keycap
        case .magnetic: .magnetic
        case .neon: .neon
        case .arcade: .arcade
        }
    }

    public var body: some View {
        let button = LumenButtonRepresentable(configuration: .init(
            variant: viewVariant,
            title: title,
            phase: phase,
            isLatching: false,
            cornerRadius: cornerRadius,
            action: action))
        if variant == .keycap || variant == .arcade {
            button.aspectRatio(1, contentMode: .fit)
        } else {
            button
        }
    }
}

/// Press-and-hold button for destructive or important actions.
///
///     LumenHoldButton("Hold to delete", confirmedTitle: "Deleted") { deleteItem() }
///         .frame(width: 200, height: 48)
public struct LumenHoldButton: View {
    private let title: String
    private let confirmedTitle: String
    private let holdDuration: Double
    private let cornerRadius: CGFloat?
    private let action: () -> Void

    public init(_ title: String,
                confirmedTitle: String = "Done",
                holdDuration: Double = 1.2,
                cornerRadius: CGFloat? = nil,
                action: @escaping () -> Void) {
        self.title = title
        self.confirmedTitle = confirmedTitle
        self.holdDuration = holdDuration
        self.cornerRadius = cornerRadius
        self.action = action
    }

    public var body: some View {
        LumenButtonRepresentable(configuration: .init(
            variant: .holdToConfirm,
            title: title,
            confirmedTitle: confirmedTitle,
            holdDuration: holdDuration,
            cornerRadius: cornerRadius,
            action: action))
    }
}

/// Button that can't be used again for a while after a tap: light traces its
/// border while it waits, and the title counts down.
///
///     LumenCooldownButton("Resend code", duration: 30,
///                         countdown: { "Resend in \($0) s" }) { sendCode() }
///         .frame(width: 200, height: 48)
public struct LumenCooldownButton: View {
    private let title: String
    private let duration: Double
    private let countdown: (Int) -> String
    private let cornerRadius: CGFloat?
    private let action: () -> Void

    public init(_ title: String,
                duration: Double = 30,
                countdown: @escaping (Int) -> String = { "Wait \($0) s" },
                cornerRadius: CGFloat? = nil,
                action: @escaping () -> Void) {
        self.title = title
        self.duration = duration
        self.countdown = countdown
        self.cornerRadius = cornerRadius
        self.action = action
    }

    public var body: some View {
        LumenButtonRepresentable(configuration: .init(
            variant: .cooldown,
            title: title,
            cornerRadius: cornerRadius,
            cooldownDuration: duration,
            cooldownTitle: countdown,
            action: action))
    }
}

/// Destructive button that breaks into particles when tapped. It comes back
/// after `restoresAfter` seconds, or stays gone when that is nil.
///
///     LumenDissolveButton("Delete") { deleteItem() }
///         .frame(width: 160, height: 48)
public struct LumenDissolveButton: View {
    private let title: String
    private let restoresAfter: Double?
    private let cornerRadius: CGFloat?
    private let action: () -> Void

    public init(_ title: String,
                restoresAfter: Double? = 2,
                cornerRadius: CGFloat? = nil,
                action: @escaping () -> Void) {
        self.title = title
        self.restoresAfter = restoresAfter
        self.cornerRadius = cornerRadius
        self.action = action
    }

    public var body: some View {
        LumenButtonRepresentable(configuration: .init(
            variant: .dissolve,
            title: title,
            cornerRadius: cornerRadius,
            dissolveRestoresAfter: restoresAfter,
            action: action))
    }
}

/// Icon toggle (heart or star) that pops and bursts when turned on.
///
///     LumenIconToggle("Favorite", icon: .heart, isOn: $liked)
///         .frame(width: 64)
public struct LumenIconToggle: View {
    public typealias Icon = LumenButtonView.Icon

    private let label: String
    private let icon: Icon
    private let isOn: Binding<Bool>

    public init(_ label: String, icon: Icon = .heart, isOn: Binding<Bool>) {
        self.label = label
        self.icon = icon
        self.isOn = isOn
    }

    public var body: some View {
        LumenButtonRepresentable(configuration: .init(
            variant: .burst,
            title: label,
            isOn: isOn,
            icon: icon))
            .aspectRatio(1, contentMode: .fit)
    }
}

/// Latching keycap with an LED.
///
///     LumenKeycap("REC", isOn: $recording)
///         .frame(width: 72)
public struct LumenKeycap: View {
    private let title: String
    private let isOn: Binding<Bool>

    public init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        self.isOn = isOn
    }

    public var body: some View {
        LumenButtonRepresentable(configuration: .init(
            variant: .keycap,
            title: title,
            isOn: isOn,
            isLatching: true))
            .aspectRatio(1, contentMode: .fit)
    }
}

// MARK: - Shared representable

@MainActor
struct LumenButtonRepresentable {
    struct Configuration {
        var variant: LumenButtonView.Variant
        var title: String
        var confirmedTitle: String = "Done"
        var phase: Binding<LumenButtonView.Phase>? = nil
        var isOn: Binding<Bool>? = nil
        var isLatching = true
        var icon: LumenButtonView.Icon = .heart
        var holdDuration: Double = 1.2
        var cornerRadius: CGFloat? = nil
        var cooldownDuration: Double = 30
        var cooldownTitle: (Int) -> String = { "Wait \($0) s" }
        var dissolveRestoresAfter: Double? = 2
        var action: () -> Void = {}
    }

    let configuration: Configuration

    @Environment(\.lumenStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var configuration: Configuration

        init(configuration: Configuration) {
            self.configuration = configuration
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(configuration: configuration)
    }

    private func makeButton(coordinator: Coordinator) -> LumenButtonView {
        let view = LumenButtonView(frame: .zero)
        view.action = { coordinator.configuration.action() }
        view.onToggle = { coordinator.configuration.isOn?.wrappedValue = $0 }
        view.onPhaseChange = { coordinator.configuration.phase?.wrappedValue = $0 }
        updateButton(view, coordinator: coordinator)
        return view
    }

    private func updateButton(_ view: LumenButtonView, coordinator: Coordinator) {
        coordinator.configuration = configuration
        let c = configuration

        view.variant = c.variant
        view.title = c.variant == .burst ? "" : c.title
        view.accessibilityTitle = c.title
        view.confirmedTitle = c.confirmedTitle
        view.icon = c.icon
        view.isLatching = c.isLatching
        view.holdDuration = c.holdDuration
        view.cornerRadius = c.cornerRadius
        view.cooldownDuration = c.cooldownDuration
        view.cooldownTitle = c.cooldownTitle
        view.dissolveRestoresAfter = c.dissolveRestoresAfter
        view.style = style
        view.isEnabled = isEnabled
        view.reduceMotion = reduceMotion

        if let phase = c.phase, view.phase != phase.wrappedValue {
            view.phase = phase.wrappedValue
        }
        if let isOn = c.isOn, !view.isTracking, view.isOn != isOn.wrappedValue {
            view.isOn = isOn.wrappedValue
        }
    }
}

#if canImport(UIKit)
extension LumenButtonRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> LumenButtonView {
        makeButton(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: LumenButtonView, context: Context) {
        updateButton(uiView, coordinator: context.coordinator)
    }
}
#elseif canImport(AppKit)
extension LumenButtonRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> LumenButtonView {
        makeButton(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: LumenButtonView, context: Context) {
        updateButton(nsView, coordinator: context.coordinator)
    }
}
#endif
