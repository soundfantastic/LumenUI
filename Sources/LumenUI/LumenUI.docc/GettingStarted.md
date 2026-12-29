# Getting started

Add LumenUI to your app and put your first controls on screen.

## Overview

LumenUI is a Swift package. It needs iOS 17 or macOS 14, and Xcode 16 or later to build.

### Add the package

In Xcode, choose File > Add Package Dependencies…, enter the repository URL and choose "Up to Next Major Version" from `0.2.0`:

```
https://github.com/soundfantastic/LumenUI.git
```

Or add it to a `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/soundfantastic/LumenUI.git", from: "0.2.0")
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "LumenUI", package: "LumenUI")
    ])
]
```

Build with Xcode or `xcodebuild`. They compile the package's `.metal` files into its resource bundle; `swift build` doesn't.

### Show a control

Controls are ordinary SwiftUI views that bind to your state:

```swift
import SwiftUI
import LumenUI

struct MixerStrip: View {
    @State private var gain = 0.5
    @State private var bypass = false

    var body: some View {
        HStack(spacing: 24) {
            LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                .frame(width: 96, height: 96)
            LumenToggle("Bypass", isOn: $bypass)
                .frame(width: 64, height: 36)
        }
    }
}
```

A control fills the frame you give it, so set a frame on each one. The first argument is the label: some controls draw it, and all of them use it for accessibility.

### Respond to edits

Controls with a continuous value take an `onEditingChanged` closure, called with `true` when a drag starts and `false` when it ends. Use it to group an edit into one undo step:

```swift
LumenSlider("Volume", value: $volume, onEditingChanged: { editing in
    if !editing { commitUndoStep() }
})
```

Double-tapping or double-clicking a knob or slider resets it to `defaultValue`, when you give one.

### Environment

Every control reads these environment values:

- `\.lumenStyle`: colours and shaders. See <doc:Styling>.
- `\.isEnabled`: a disabled control is dimmed and ignores input, so `.disabled(true)` works as usual.
- `\.accessibilityReduceMotion`: decorative motion is turned off.

### Next steps

- Browse the controls by group: <doc:SlidersAndKnobs>, <doc:AudioAndAnalysis>, <doc:Instruments>, <doc:ButtonsAndSwitches>, <doc:CurveEditors>, <doc:NavigationAndFeedback>.
- Use the controls without SwiftUI: <doc:UIKitAndAppKit>.
- Run the demo app in `Demo/LumenDemo.xcodeproj` in the repository to try every control.
