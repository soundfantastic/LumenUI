# Audio and analysis

Spectrum, level, envelope, EQ, tuner, waveform and stereo displays.

## Overview

Displays that show live audio read from a thread-safe source object. You push data to the source from any thread, for example an audio tap, and the view picks up the latest data when it draws its next frame. Pushing copies the data under a short lock and nothing is queued, so a slow frame never makes the audio thread wait for long.

### Sources

| Source | Feeds | Push |
|---|---|---|
| ``LumenScopeSource`` | ``LumenScope``, ``LumenEQ`` | `pushSpectrum(_:sampleRate:)`, `pushWaveform(_:)`, `pushLevels(_:)` |
| ``LumenMeterSource`` | ``LumenMeter`` | `push(peaks:rms:)`, `push(channels:)` |
| ``LumenStereoSource`` | ``LumenVectorscope`` | `push(left:right:)` |

Each push method also takes `UnsafeBufferPointer<Float>`, so you can pass audio buffers without copying.

```swift
let spectrum = LumenScopeSource()
let meters = LumenMeterSource()

// On an analysis queue or the main thread
spectrum.pushSpectrum(magnitudes, sampleRate: 48_000)
meters.push(peaks: [left, right])
```

Keep the source alive for as long as the view shows it, for example as a property of your audio engine.

### Audio thread

The array versions wait for the lock and allocate, so they are for analysis queues and the main thread. The pointer versions never wait and never allocate, and they return `Bool`: `false` when a block was skipped because the view was reading at that moment. On an audio tap, pass the buffer's channels:

```swift
let meters = LumenMeterSource()

engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
    guard let channels = buffer.floatChannelData else { return }
    meters.push(channelData: channels,
                channelCount: Int(buffer.format.channelCount),
                frameCount: Int(buffer.frameLength))
}
```

A `LumenScopeSource` for blocks above 8192 samples or bins is made with `LumenScopeSource(capacity:)`.

### Scope and meter

```swift
LumenScope("Spectrum", source: spectrum, mode: .bars)
    .frame(height: 160)

LumenScope("Scope", source: spectrum, mode: .waveform)
    .frame(height: 120)

LumenMeter("Master", source: meters)
    .frame(width: 40, height: 220)
```

A meter shows the highest peak it has seen since its last frame, even when several meters share one ``LumenMeterSource``.

``LumenMeter`` can also show fixed levels, from 0 to 1, without a source:

```swift
LumenMeter("Send", levels: [0.5, 0.4], segments: 0, orientation: .horizontal)
    .frame(width: 220, height: 24)
```

Set `isLive: false` to stop a scope or meter from asking for frames, for example when audio stops.

### Envelope editor

``LumenEnvelopeEditor`` edits a ``LumenEnvelope`` (attack, decay, sustain, release). Pass a ``LumenEnvelope/Playhead`` to show where a note is:

```swift
@State private var amp = LumenEnvelope(attack: 0.02, decay: 0.3, sustain: 0.65, release: 0.8)

LumenEnvelopeEditor("Amp", envelope: $amp,
                    playhead: LumenEnvelope.Playhead(stage: .decay, progress: 0.4))
    .frame(width: 320, height: 160)
```

### Parametric EQ

``LumenEQ`` edits an array of ``LumenEQBand``. The curve is the exact response of the bands' biquad filters, computed per pixel; ``LumenEQBand/response(at:sampleRate:)`` and ``LumenEQBand/coefficients(sampleRate:)`` give you the same numbers for your DSP:

```swift
@State private var bands = [
    LumenEQBand(.lowCut, frequency: 40),
    LumenEQBand(.lowShelf, frequency: 120, gain: 3),
    LumenEQBand(.peak, frequency: 1_000, gain: -4, q: 1.2),
    LumenEQBand(.highShelf, frequency: 8_000, gain: 2),
]

LumenEQ(bands: $bands, source: spectrum)
    .frame(height: 220)
```

### Tuner

``LumenTuner`` is a strobe tuner. Pass the detected frequency, or `nil` when there is no pitch. With `targets` (MIDI notes), it shows the nearest string; without, it is chromatic:

```swift
LumenTuner(frequency: detectedPitch, targets: LumenTuner.guitar)
    .frame(width: 320, height: 160)
```

### Waveform editor

``LumenWaveformEditor`` shows a whole buffer and zooms down to single samples. It binds the selection, in samples:

```swift
@State private var region: ClosedRange<Int>? = nil

LumenWaveformEditor(samples: buffer, selection: $region, isLooping: true,
                    playhead: playPosition, onSeek: { sample in seek(to: sample) })
    .frame(height: 180)
```

### Vectorscope

``LumenVectorscope`` draws left against right as a phosphor trace, with a phase-correlation meter:

```swift
let stereo = LumenStereoSource()

LumenVectorscope(source: stereo, persistence: 0.2)
    .frame(width: 240, height: 280)
```
