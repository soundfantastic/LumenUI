# UIKit and AppKit

Use the platform views directly, without SwiftUI.

## Overview

Every SwiftUI control wraps a platform view: ``LumenKnob`` wraps ``LumenKnobView``, ``LumenSlider`` wraps ``LumenSliderView``, and so on. They subclass ``LumenControlView``, which is a `UIView` on iOS and iPadOS and an `NSView` on macOS, so you add them like any other view.

```swift
let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 96, height: 96))
knob.label = "Gain"
knob.range = 0...1
knob.value = 0.5
knob.defaultValue = 0.5
knob.style = .ember
knob.onValueChange = { value in print(value) }
knob.onEditingChanged = { editing in print(editing ? "began" : "ended") }
view.addSubview(knob)
```

### Common properties

Every ``LumenControlView`` has:

- `style`: a ``LumenStyle``. Until you set it, the control follows the light or dark appearance of its window (`usesAutomaticStyle`). Platform views don't read `.lumenStyle(_:)` from the SwiftUI environment, so set `style` on each view that needs a different look.
- `isEnabled`: dims the control and ignores input.
- `reduceMotion`: turns off decorative motion, and stays manual — a platform view does not read the system setting itself. Read `UIAccessibility.isReduceMotionEnabled` (or `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` on macOS) and pass it on, now and when it changes:

```swift
@MainActor func applyReduceMotion(to view: UIView, _ reduceMotion: Bool) {
    if let control = view as? LumenControlView { control.reduceMotion = reduceMotion }
    for child in view.subviews { applyReduceMotion(to: child, reduceMotion) }
}

let token = NotificationCenter.default.addObserver(
    forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main
) { _ in
    MainActor.assumeIsolated {
        applyReduceMotion(to: view, UIAccessibility.isReduceMotionEnabled)
    }
}
```

Pass `token` to `NotificationCenter.default.removeObserver(_:)` when the view controller goes away.

Value controls expose the value and its range as properties, and report changes through closures such as `onValueChange`, `onChange` or `onSelectionChange`.

### Values and closures

Setting `value` in code moves the control but does **not** call `onValueChange`; that closure is for the user's input. Read the property back after you set it.

Closures stored on a control are kept by the control, so capture `[weak self]` when they reach into your view controller:

```swift
knob.onValueChange = { [weak self] value in self?.status.text = String(format: "Gain %.2f", value) }
```

Without `weak`, the control keeps the closure and the closure keeps `self`, and neither is ever released.

### Layout

Platform views work with frames and Auto Layout. Some report an intrinsic content size (the stepper, text field and instruments, for example); give the others a size with constraints or a frame. A view renders again when its bounds or the screen's scale change.

A knob or a slider has no intrinsic size of its own, so pin it and give it a constant width and height:

```swift
final class KnobAndSliderViewController: UIViewController {
    private let knob = LumenKnobView()
    private let slider = LumenSliderView()
    private let status = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        knob.label = "Gain"
        knob.range = 0...1
        knob.value = 0.5
        knob.defaultValue = 0.5
        knob.onValueChange = { [weak self] value in
            self?.status.text = String(format: "Gain %.2f", value)
        }

        slider.label = "Volume"
        slider.range = 0...1
        slider.value = 0.8
        slider.defaultValue = 0.8
        slider.onValueChange = { [weak self] value in
            self?.status.text = String(format: "Volume %.2f", value)
        }

        for control in [knob, slider, status] {
            control.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(control)
        }

        NSLayoutConstraint.activate([
            knob.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            knob.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 32),
            knob.widthAnchor.constraint(equalToConstant: 96),
            knob.heightAnchor.constraint(equalToConstant: 96),

            slider.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            slider.topAnchor.constraint(equalTo: knob.bottomAnchor, constant: 24),
            slider.widthAnchor.constraint(equalToConstant: 240),
            slider.heightAnchor.constraint(equalToConstant: 32),

            status.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            status.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 16),
        ])
    }
}
```

No `style` is set here, so both controls follow light and dark mode on their own.

### Table and collection view cells

Put one ``LumenListRowView`` in the cell's `contentView` and pin it to the cell's edges. A cell is reused, so reset every property you set in `prepareForReuse`, or the next row shows what the previous one had:

```swift
private final class DocumentationRowCell: UITableViewCell {
    let row = LumenListRowView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: "DocumentationRowCell")
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, systemImage: String?, accessory: LumenRowAccessory,
                   position: LumenRowPosition) {
        row.title = title
        row.systemImage = systemImage
        row.accessory = accessory
        row.position = position
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        row.title = ""
        row.subtitle = nil
        row.systemImage = nil
        row.iconColor = nil
        row.accessory = .none
        row.position = .plain
        row.isSelected = false
        row.actions = []
        row.onTap = nil
        row.onToggle = nil
    }
}
```

### Interface Builder

Set the custom class of a view to for example `LumenKnobView` and its module to `LumenUI`, then give it constraints like any other view. There are no inspectable properties: a Lumen control configures itself in code, so set `label`, `range`, `value`, `style` and the closures in `viewDidLoad` of the view controller that owns it.

### 120 Hz

The controls draw with a display link. iPhones with ProMotion limit apps to 60 frames per second unless `Info.plist` sets `CADisableMinimumFrameDurationOnPhone` to `YES`.

### Example app

`Demo/LumenUIKitDemo` is a UIKit app with one example per page, listed in `ExampleListViewController`:

- `knobs`: knobs, closures and reset.
- `mixer`: four channel strips with live meters.
- `settings`: grouped rows with toggles and swipe.
- `form`: name, email, plan and seats.
- `scope`: waveform scope and vectorscope.
- `styles`: automatic, neon, ember and pink styles.
- `menus`: liquid menu, drum picker and tooltip.
- `performance`: many controls with live render statistics.

Pass the launch argument `--page ID` to open one example directly, pushed onto the list.

### Tooltips and toasts

``LumenTooltip`` and ``LumenToastCenter`` show the same overlays as the SwiftUI modifiers:

```swift
LumenTooltip.show("Input drive", from: knob)
LumenTooltip.hide(from: knob)

LumenToastCenter.show(LumenToast("Preset saved", kind: .success), from: view)
```

### Writing your own control

``LumenMetalView`` and ``LumenControlView`` are `open`. A subclass overrides:

- `fragmentFunctionName`: the fragment function to draw with.
- `encodeUniforms(_:time:)`: call `super` to bind `LUControlUniforms` at `buffer(0)`, then bind your own data.
- `advanceAnimations(time:)`: step animations and return `true` while another frame is needed. Call `super` so that pressed and hover keep animating.

Call `setNeedsRender()` when state changes. See <doc:CustomShaders> for what the fragment function receives.
