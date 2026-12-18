# Instruments

Piano, step sequencer, fretboard and drum pads.

## Overview

Instrument views report what the player does through closures, and show what is playing through sets of MIDI notes or indices that you pass in. They don't make sound themselves.

### Piano

``LumenPiano`` shows `keyCount` keys from `lowestNote` (a MIDI note number). Keys dip and glow with velocity; several can be held at once on touch screens. `scale` marks pitch classes (0 = C) and `playing` lights notes that come from elsewhere, such as a MIDI input:

```swift
LumenPiano(lowestNote: 48, keyCount: 25, scale: [0, 2, 4, 5, 7, 9, 11], root: 0,
           playing: heldNotes,
           onNoteOn: { note, velocity in synth.noteOn(note, velocity) },
           onNoteOff: { note in synth.noteOff(note) })
    .frame(height: 140)
```

### Sequencer

``LumenSequencer`` edits a pattern of ``LumenStep`` values, one array per row. Drag across steps to paint them, or drag up and down on a step to change its velocity:

```swift
@State private var pattern = Array(repeating: Array(repeating: LumenStep(), count: 16), count: 3)

LumenSequencer(pattern: $pattern, rows: ["Kick", "Snare", "Hat"], playhead: currentStep)
    .frame(height: 140)
```

`playhead` is a step position, and can be fractional for a smooth sweep.

### Fretboard

``LumenFretboard`` uses real fret spacing. Tap a string to pluck it, or drag across strings to strum. `tuning` lists the open strings as MIDI notes, lowest first:

```swift
LumenFretboard(scale: [9, 0, 2, 4, 7], root: 9) { string, fret, note in
    play(note)
}
.frame(height: 160)
```

### Pad grid

``LumenPadGrid`` shows up to 64 pads. Pads in `empty` are dimmed, pads in `playing` pulse, and a ``LumenPadFlash`` lights a pad from outside, for example a MIDI pad controller. Give each flash a new `id` so the same pad can flash twice:

```swift
LumenPadGrid(columns: 4, rows: 4, titles: names, playing: loopingPads,
             flash: lastFlash,
             onPadDown: { pad, velocity in trigger(pad, velocity) },
             onPadUp: { pad in release(pad) })
    .frame(width: 320, height: 320)
```
