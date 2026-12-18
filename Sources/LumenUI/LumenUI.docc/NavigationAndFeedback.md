# Navigation and feedback

Pickers, tab bars, menus, list rows, text input, colour, progress, tooltips and toasts.

## Overview

### Pickers and tab bars

``LumenSegmentedPicker`` and ``LumenTabBar`` bind the selected index:

```swift
LumenSegmentedPicker("Range", selection: $range, titles: ["Day", "Week", "Month"])
    .frame(width: 280, height: 40)

LumenTabBar(selection: $tab, items: [
    LumenTabItem("Home", systemImage: "house.fill"),
    LumenTabItem("Search", systemImage: "magnifyingglass"),
    LumenTabItem("Profile", systemImage: "person.fill"),
])
.frame(height: 96)
```

### Menus

``LumenMenu`` runs an action; ``LumenPicker`` binds a selection. Both open a menu drawn in one of five looks, chosen by ``LumenMenuStyle``: `.liquid`, `.spotlight`, `.fan`, `.unfold` or `.drum`. Menus open in an overlay above the window, so they aren't clipped by the view that opened them.

```swift
LumenMenu("Options", items: [
    LumenMenuItem("Duplicate", systemImage: "plus.square.on.square"),
    LumenMenuItem("Delete", systemImage: "trash", isDestructive: true),
]) { index in handle(index) }
    .frame(width: 160, height: 40)

LumenPicker("Channel", selection: $channel,
            items: (1...16).map { LumenMenuItem("Channel \($0)") }, style: .drum)
    .frame(width: 160, height: 40)
```

``LumenRadialMenu`` pops petals out around a centre button. Hold and slide to a petal, or tap to open and tap again to choose:

```swift
LumenRadialMenu("Actions", items: [
    LumenRadialItem("Copy", systemImage: "doc.on.doc"),
    LumenRadialItem("Share", systemImage: "square.and.arrow.up"),
    LumenRadialItem("Delete", systemImage: "trash"),
]) { index in handle(index) }
    .frame(width: 240, height: 240)
```

### List rows

``LumenListRow`` is a settings-style row. Use ``LumenRowPosition`` to round the corners of a group, and ``LumenRowAction`` for swipe actions:

```swift
VStack(spacing: 0) {
    LumenListRow("Wi-Fi", systemImage: "wifi", accessory: .value("Home"),
                 position: .first) { openWiFi() }
    LumenListRow("Airplane mode", systemImage: "airplane", iconColor: .orange,
                 accessory: .toggle($airplane), position: .last)
}
.frame(width: 340)

LumenListRow("Draft", subtitle: "Edited today", accessory: .chevron, actions: [
    LumenRowAction("Delete", systemImage: "trash", isDestructive: true) { deleteDraft() }
])
```

`LumenRowPosition.of(index:count:)` picks the position for a row in a `ForEach`.

### Text field

``LumenTextField`` has a floating label, a focus bloom and an error shake when `isInvalid` turns true:

```swift
LumenTextField("Email", text: $email, isInvalid: !email.isEmpty && !email.contains("@"))
    .frame(width: 300, height: 56)

LumenTextField("Password", text: $password, isSecure: true, isFocused: $passwordFocused)
    .frame(width: 300, height: 56)
```

The text itself is edited by a transparent system text field on top of the shader, so the keyboard, input methods, selection, autocorrect and VoiceOver behave as usual.

### Colour wheel

``LumenColorWheel`` binds a ``LumenHSB``; its `color` property gives a SwiftUI `Color`:

```swift
@State private var accent = LumenHSB(hue: 0.58, saturation: 0.7, brightness: 1)

LumenColorWheel("Accent", selection: $accent)
    .frame(width: 240, height: 240)
```

### Progress and gauges

```swift
LumenProgressRing("Upload", value: progress)     // 0...1
LumenProgressRing("Loading")                     // indeterminate
LumenLiquidGauge("Storage", value: used)
LumenLiquidGauge("Battery", value: charge, shape: .circle, respondsToTilt: true)
```

With `respondsToTilt`, the liquid follows the device's tilt on iOS.

### Tooltips and toasts

`.lumenTooltip(_:)` shows a tooltip after the pointer rests on a view for half a second, or after a long press:

```swift
LumenKnob("Drive", value: $drive)
    .lumenTooltip("Input drive")
```

`.lumenToast(_:)` shows a ``LumenToast`` at the top of the window whenever the binding is set, and sets it back to `nil` when the toast has left:

```swift
@State private var toast: LumenToast?

ContentView()
    .lumenToast($toast)

// later
toast = LumenToast("Preset saved", kind: .success)
```
