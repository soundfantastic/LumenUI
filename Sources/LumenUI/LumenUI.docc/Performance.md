# Performance

How LumenUI renders, and how to measure it in your app.

## Overview

### How rendering works

- A view renders only when its state changes or an animation is running. When nothing moves, the shared display link pauses and LumenUI uses no GPU time.
- All views that need a frame are encoded into one command buffer, once per display refresh.
- Each control is drawn with one full-screen-triangle draw. The cost is mostly the fragment shader, so it grows with the view's size in pixels.
- Labels come from a shared glyph atlas, filled once per glyph and size by a compute kernel. Changing a label's text is cheap; resizing a view rebuilds its label mask.

### Measure in your app

Turn on ``LumenDiagnostics`` to receive ``LumenRenderStatistics`` about once a second:

```swift
LumenDiagnostics.isEnabled = true
LumenDiagnostics.onStatistics = { stats in
    print(String(format: "%.0f fps, %.1f views, CPU %.2f ms, GPU %.2f ms",
                 stats.framesPerSecond, stats.viewsPerFrame,
                 stats.cpuMilliseconds, stats.gpuMilliseconds))
}
```

Leave it off when you don't need it: while it is on, each frame's command buffer gets a completion handler that collects GPU timings.

### Instruments

LumenUI emits "Frame" and "View" signpost intervals in the subsystem `LumenUI`, category `Rendering`. Record them with the os_signpost template, or with Metal System Trace to see them next to the GPU work.

### Tips

- Keep scopes and meters out of the view hierarchy, or set `isLive: false`, when no audio is playing; otherwise they render every frame.
- Many small controls cost less than a few very large ones. A full-screen control on a high-resolution display shades millions of pixels each frame it animates.
- Reduce Motion stops decorative animation, which also saves frames.
