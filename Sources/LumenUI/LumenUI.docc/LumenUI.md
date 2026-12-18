# ``LumenUI``

Metal-rendered controls for SwiftUI, UIKit and AppKit on iOS 17+ and macOS 14+.

## Overview

Every LumenUI control is drawn by a fragment shader using signed distance fields. Shapes, glows, bevels and text come from the GPU, so controls stay sharp at any size and animate smoothly without Core Animation layers. SF Symbols are the exception: the system draws each symbol once into an icon atlas, which the shaders then sample.

Each control comes as a SwiftUI view (``LumenKnob``) and a platform view (``LumenKnobView``) that you can use directly from UIKit or AppKit. All of them share one renderer that draws only when something changes, and encodes every view that needs a frame into a single command buffer.

```swift
import SwiftUI
import LumenUI

struct GainControl: View {
    @State private var gain = 0.5

    var body: some View {
        LumenKnob("Gain", value: $gain, defaultValue: 0.5)
            .frame(width: 96, height: 96)
            .lumenStyle(.neon)
    }
}
```

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:Styling>
- ``LumenStyle``

### Sliders and knobs

- <doc:SlidersAndKnobs>
- ``LumenKnob``
- ``LumenSlider``
- ``LumenRangeSlider``
- ``LumenLiquidSlider``
- ``LumenStringSlider``
- ``LumenRulerSlider``
- ``LumenSteppedSlider``
- ``LumenScrubber``
- ``LumenGradientSlider``
- ``LumenArcSlider``
- ``LumenBipolarSlider``
- ``LumenBarsSlider``
- ``LumenXYPad``
- ``LumenWheel``
- ``LumenStepper``

### Audio and analysis

- <doc:AudioAndAnalysis>
- ``LumenScope``
- ``LumenMeter``
- ``LumenEnvelopeEditor``
- ``LumenEQ``
- ``LumenTuner``
- ``LumenWaveformEditor``
- ``LumenVectorscope``
- ``LumenScopeSource``
- ``LumenMeterSource``
- ``LumenStereoSource``
- ``LumenEnvelope``
- ``LumenEQBand``

### Instruments

- <doc:Instruments>
- ``LumenPiano``
- ``LumenSequencer``
- ``LumenFretboard``
- ``LumenPadGrid``
- ``LumenStep``
- ``LumenPadFlash``

### Buttons and switches

- <doc:ButtonsAndSwitches>
- ``LumenButton``
- ``LumenHoldButton``
- ``LumenSlideToConfirm``
- ``LumenCooldownButton``
- ``LumenDissolveButton``
- ``LumenSplitButton``
- ``LumenActionButton``
- ``LumenTransport``
- ``LumenIconToggle``
- ``LumenKeycap``
- ``LumenToggle``
- ``LumenStompButton``

### Curve editors

- <doc:CurveEditors>
- ``LumenEasingEditor``
- ``LumenSplineEditor``
- ``LumenToneCurveEditor``
- ``LumenAutomationLane``
- ``LumenWaveshaper``
- ``LumenVelocityCurve``
- ``LumenSpringEditor``
- ``LumenPenPath``
- ``LumenEasing``
- ``LumenToneCurves``
- ``LumenAutomationPoint``
- ``LumenPenAnchor``
- ``LumenVelocityHit``
- ``LumenCurveMath``

### Navigation, input and feedback

- <doc:NavigationAndFeedback>
- ``LumenSegmentedPicker``
- ``LumenTabBar``
- ``LumenRadialMenu``
- ``LumenMenu``
- ``LumenPicker``
- ``LumenListRow``
- ``LumenTextField``
- ``LumenColorWheel``
- ``LumenProgressRing``
- ``LumenLiquidGauge``
- ``LumenToast``
- ``LumenMenuItem``
- ``LumenMenuStyle``
- ``LumenRadialItem``
- ``LumenRowAction``
- ``LumenRowPosition``
- ``LumenHSB``

### UIKit and AppKit

- <doc:UIKitAndAppKit>
- ``LumenControlView``
- ``LumenMetalView``
- ``LumenToastCenter``
- ``LumenTooltip``

### Advanced

- <doc:CustomShaders>
- <doc:Performance>
- ``LumenRenderer``
- ``LumenDiagnostics``
- ``LumenRenderStatistics``
