# Buttons and switches

Buttons with something to say, and switches that latch.

## Overview

### Buttons

``LumenButton`` comes in several variants. All of them run `action` on release:

```swift
LumenButton("Continue") { submit() }                        // .ripple
LumenButton("Get started", variant: .aurora) { start() }
LumenButton("Continue", variant: .magnetic) { next() }      // leans toward the pointer
LumenButton("PLAY", variant: .neon) { play() }
LumenButton("FIRE", variant: .arcade) { fire() }
```

Pass a `phase` binding to show progress on the button itself. Set it to `.loading` while work runs, then `.done`:

```swift
@State private var phase: LumenButton.Phase = .idle

LumenButton("Upload", phase: $phase) {
    phase = .loading
    upload { phase = .done }
}
```

### Confirming

Three buttons make the user mean it:

```swift
LumenHoldButton("Hold to delete", confirmedTitle: "Deleted") { deleteItem() }
LumenSlideToConfirm("Slide to delete", confirmedTitle: "Deleted") { deleteItem() }
LumenDissolveButton("Delete") { deleteItem() }
```

``LumenCooldownButton`` can't be pressed again until `duration` seconds have passed, and shows a countdown:

```swift
LumenCooldownButton("Resend code", duration: 30, countdown: { "Resend in \($0) s" }) {
    resendCode()
}
```

### Buttons with menus

``LumenSplitButton`` has a main action and an arrow that opens a Lumen menu. ``LumenActionButton`` is a floating button that fans out into actions:

```swift
LumenSplitButton("Export", items: [LumenMenuItem("PNG"), LumenMenuItem("PDF")],
                 style: .unfold,
                 action: { export(.png) },
                 onSelect: { index in export(at: index) })
    .frame(width: 160, height: 44)

LumenActionButton("New", items: [
    LumenRadialItem("Note", systemImage: "note.text"),
    LumenRadialItem("Photo", systemImage: "photo"),
], anchor: .bottomTrailing) { index in create(index) }
    .frame(width: 240, height: 240)
```

### Transport

``LumenTransport`` is a row of transport buttons. Play morphs into pause while `isPlaying` is true; record pulses while `isRecording` is true:

```swift
LumenTransport(isPlaying: $playing, isRecording: $recording,
               buttons: [.rewind, .play, .stop, .record, .forward]) { kind in
    if kind == .rewind { rewind() }
}
.frame(width: 300, height: 56)
```

### Toggles

```swift
LumenToggle("Bypass", isOn: $bypass)
LumenStompButton("Drive", isOn: $drive)
LumenStompButton("Tap", isOn: $held, momentary: true)
LumenIconToggle("Favorite", icon: .heart, isOn: $liked)
LumenKeycap("REC", isOn: $recording)
```
