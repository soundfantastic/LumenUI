import SwiftUI
import LumenUI

/// Sections of the demo, shown as groups in the sidebar.
enum DemoGroup: String, CaseIterable, Identifiable {
    case start, audio, displays, instruments, curves, input, navigation, status, performance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: "Start"
        case .audio: "Audio controls"
        case .displays: "Audio displays"
        case .instruments: "Instruments & analysis"
        case .curves: "Curves"
        case .input: "Buttons & input"
        case .navigation: "Navigation & menus"
        case .status: "Status & feedback"
        case .performance: "Performance"
        }
    }

    var blurb: String {
        switch self {
        case .start: "What Lumen is and how to use this app."
        case .audio: "Knobs, faders, switches and pads for plug-ins and instruments."
        case .displays: "Spectrum, waveform and level meters fed from your audio code."
        case .instruments: "Piano, EQ, step sequencer, fretboard, tuner, pads, waveform editor, vectorscope."
        case .curves: "Easing, spline, tone curve, automation, waveshaper, velocity, spring and pen editors."
        case .input: "Buttons, pickers, range slider, stepper, text field, colour wheel."
        case .navigation: "Tab bar, radial menu, popup menus and list rows."
        case .status: "Progress rings, liquid gauges, tooltips and toasts."
        case .performance: "Hundreds of animated controls with live frame statistics."
        }
    }

    var icon: String {
        switch self {
        case .start: "sparkles"
        case .audio: "dial.medium"
        case .displays: "waveform"
        case .instruments: "pianokeys"
        case .curves: "point.topleft.down.to.point.bottomright.curvepath"
        case .input: "hand.tap"
        case .navigation: "filemenu.and.selection"
        case .status: "circle.dashed"
        case .performance: "speedometer"
        }
    }

    var pages: [DemoPage] { DemoPage.allCases.filter { $0.group == self } }
}

/// One page of the demo.
enum DemoPage: String, CaseIterable, Identifiable, Hashable {
    case welcome
    case knobs, sliders, sliderShapes, switches, xyPad, wheels, envelope
    case scope, meters
    case instruments, analysis
    case curves
    case buttons, moreButtons, segmented, range, stepper, textField, color
    case tabBar, radial, menus, list
    case progress, liquid, feedback
    case stress

    var id: String { rawValue }

    var group: DemoGroup {
        switch self {
        case .welcome: .start
        case .knobs, .sliders, .sliderShapes, .switches, .xyPad, .wheels, .envelope: .audio
        case .scope, .meters: .displays
        case .instruments, .analysis: .instruments
        case .curves: .curves
        case .buttons, .moreButtons, .segmented, .range, .stepper, .textField, .color: .input
        case .tabBar, .radial, .menus, .list: .navigation
        case .progress, .liquid, .feedback: .status
        case .stress: .performance
        }
    }

    var title: String {
        switch self {
        case .welcome: "Welcome"
        case .knobs: "Knobs"
        case .sliders: "Sliders"
        case .sliderShapes: "Slider shapes"
        case .switches: "Switches"
        case .xyPad: "XY pad"
        case .wheels: "Wheels"
        case .envelope: "Envelope"
        case .scope: "Scope"
        case .meters: "Meters"
        case .instruments: "Instruments"
        case .analysis: "Analysis"
        case .curves: "Curve editors"
        case .buttons: "Buttons"
        case .moreButtons: "More buttons"
        case .segmented: "Segmented picker"
        case .range: "Range slider"
        case .stepper: "Stepper"
        case .textField: "Text field"
        case .color: "Colour wheel"
        case .tabBar: "Tab bar"
        case .radial: "Radial menu"
        case .menus: "Menus"
        case .list: "List rows"
        case .progress: "Progress"
        case .liquid: "Liquid gauge"
        case .feedback: "Tooltips & toasts"
        case .stress: "Stress test"
        }
    }

    var subtitle: String {
        switch self {
        case .welcome: "Metal-rendered controls for SwiftUI, UIKit and AppKit."
        case .knobs: "Drag up and down to turn, double-click to reset. Stepped knobs snap and show their labels around the dial."
        case .sliders: "Horizontal and vertical faders with a glowing fill. Double-click resets to the default."
        case .sliderShapes: "Liquid, string, ruler, stepped, waveform scrubber, gradient, arc, bipolar and bars. Double-click resets."
        case .switches: "A pill toggle and a stomp switch with an LED, latching or momentary."
        case .xyPad: "Two values at once. The joystick springs back to the centre when you let go."
        case .wheels: "Pitch-bend wheel that springs to zero, and a modulation wheel that stays where you leave it."
        case .envelope: "Drag the four handles to shape an ADSR envelope; the playhead follows a held note."
        case .scope: "Spectrum and waveform views drawn from samples you push in from your audio code."
        case .meters: "Segmented level meters with peak hold and clip lights."
        case .instruments: "Play the piano and the fretboard, drag EQ nodes, paint steps in the sequencer."
        case .analysis: "Strobe tuner, pad grid, waveform editor with loop selection, and a phosphor vectorscope."
        case .curves: "Drag the handles and points. Double-click adds or removes points on the spline, tone curve and automation lane, and resets the others."
        case .buttons: "Ripple, aurora, jelly and keycap buttons, hold to confirm, and icon toggles."
        case .moreButtons: "Magnetic, neon and arcade buttons, slide to confirm, a split button, cooldown, dissolve, a floating action button and transport controls."
        case .segmented: "A liquid pill that stretches between segments as the selection changes."
        case .range: "Two thumbs and a draggable range, with value labels and a minimum distance."
        case .stepper: "−/+ with a rolling value. Hold a button to repeat faster and faster."
        case .textField: "Floating label, focus bloom, a light that follows the caret, and an error shake."
        case .color: "Hue ring plus a saturation and brightness disc, with a loupe while you drag."
        case .tabBar: "A gooey bubble flows between tabs and lifts the selected icon."
        case .radial: "Press and hold, slide to a petal, release to choose."
        case .menus: "Five popup menu looks: liquid, spotlight, fan, unfold and drum."
        case .list: "Rows with icons, accessories, selection, grouped corners and swipe actions."
        case .progress: "Determinate rings with a percentage, and indeterminate spinners."
        case .liquid: "Capsules and circles filled with liquid. On iPhone the liquid can follow the device tilt."
        case .feedback: "Tooltips grow out of their arrow; toasts drop in with squash and stretch."
        case .stress: "A grid of animated controls sharing one display link, with frame statistics."
        }
    }

    var icon: String {
        switch self {
        case .welcome: "sparkles"
        case .knobs: "dial.medium"
        case .sliders: "slider.horizontal.3"
        case .sliderShapes: "ruler"
        case .switches: "switch.2"
        case .xyPad: "arrow.up.and.down.and.arrow.left.and.right"
        case .wheels: "slider.vertical.3"
        case .envelope: "chart.xyaxis.line"
        case .scope: "waveform"
        case .meters: "speaker.wave.3"
        case .instruments: "pianokeys"
        case .analysis: "waveform.path.ecg"
        case .curves: "point.topleft.down.to.point.bottomright.curvepath"
        case .buttons: "hand.tap"
        case .moreButtons: "button.programmable"
        case .segmented: "rectangle.split.3x1"
        case .range: "arrow.left.and.right"
        case .stepper: "plusminus"
        case .textField: "character.cursor.ibeam"
        case .color: "paintpalette"
        case .tabBar: "dock.rectangle"
        case .radial: "circle.hexagongrid"
        case .menus: "filemenu.and.selection"
        case .list: "list.bullet.rectangle"
        case .progress: "circle.dashed"
        case .liquid: "drop"
        case .feedback: "bubble.left.and.text.bubble.right"
        case .stress: "square.grid.3x3"
        }
    }

    /// Pages that already scroll inside; every other page is wrapped in a
    /// scroll view so the window can be made as small as you like.
    var managesOwnLayout: Bool {
        switch self {
        case .list, .instruments, .analysis, .curves: true
        default: false
        }
    }

    /// A short, copyable example of the page's main control.
    var code: String {
        switch self {
        case .welcome:
            return #"""
            import LumenUI

            @State private var gain = 0.5

            LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                .frame(width: 96, height: 96)
                .lumenStyle(.neon)
            """#
        case .knobs:
            return #"""
            LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                .frame(width: 96, height: 96)
                .lumenStyle(.neon)

            LumenKnob("Mode", value: $mode, in: 0...3, steps: 4,
                      labels: .custom(["Off", "Low", "Mid", "High"]))
            """#
        case .sliders:
            return #"""
            LumenSlider("Volume", value: $volume)
                .lumenStyle(.neon)

            LumenSlider("Fader", value: $fader, axis: .vertical)
                .frame(height: 200)
            """#
        case .sliderShapes:
            return #"""
            LumenLiquidSlider("Level", value: $level)
            LumenStringSlider("Tension", value: $tension)
            LumenRulerSlider("Rotation", value: $angle, in: -45...45, step: 0.5)
            LumenSteppedSlider("Quality", selection: $quality, stops: ["Off", "Low", "Mid", "High", "Max"])
            LumenScrubber("Position", value: $position, in: 0...214, waveform: levels)
            LumenGradientSlider("Hue", value: $hue)
            LumenArcSlider("Speed", value: $speed, in: 0...200, unit: "km/h")
            LumenBipolarSlider("Pan", value: $pan)
            LumenBarsSlider("Volume", value: $volume, bars: 14)
            """#
        case .switches:
            return #"""
            LumenToggle("Bypass", isOn: $bypass)
                .frame(width: 64)

            LumenStompButton("Drive", isOn: $drive)
                .frame(width: 80)
            LumenStompButton("Tap", isOn: $held, momentary: true)
            """#
        case .xyPad:
            return #"""
            LumenXYPad("Filter", x: $cutoff, y: $resonance)
                .frame(width: 240, height: 240)

            LumenXYPad("Joystick", x: $jx, y: $jy, in: -1...1, -1...1,
                       defaultX: 0, defaultY: 0, springsBack: true)
            """#
        case .wheels:
            return #"""
            LumenWheel("Pitch", value: $bend, mode: .pitchBend)   // -1...1, springs to 0
                .frame(height: 160)
            LumenWheel("Mod", value: $mod)                        // 0...1, stays put
                .frame(height: 160)
            """#
        case .envelope:
            return #"""
            @State var amp = LumenEnvelope(attack: 0.02, decay: 0.3, sustain: 0.65, release: 0.8)

            LumenEnvelopeEditor("Amp", envelope: $amp, playhead: notePosition)
                .frame(width: 320, height: 160)
            """#
        case .scope:
            return #"""
            let source = LumenScopeSource()      // feed it from your audio code

            LumenScope("Spectrum", source: source)
                .frame(height: 140)
            LumenScope("Scope", source: source, mode: .waveform)
                .lumenStyle(.ember)
            """#
        case .meters:
            return #"""
            let meters = LumenMeterSource()       // feed it from your audio code

            LumenMeter("Master", source: meters)
                .frame(width: 44, height: 220)
            LumenMeter("Send", levels: [0.5, 0.4], segments: 0, orientation: .horizontal)
                .frame(width: 240, height: 28)
            """#
        case .instruments:
            return #"""
            LumenPiano(lowestNote: 48, keyCount: 25, scale: [0, 2, 4, 5, 7, 9, 11], root: 0,
                       playing: midiNotes) { note, velocity in synth.noteOn(note, velocity) }
                       onNoteOff: { synth.noteOff($0) }

            LumenEQ(bands: $bands, source: analyzer)
            LumenSequencer(pattern: $pattern, rows: ["Kick", "Snare", "Hat"], playhead: step)
            LumenFretboard(scale: [9, 0, 2, 4, 7], root: 9) { string, fret, note in play(note) }
            """#
        case .analysis:
            return #"""
            LumenTuner(frequency: detector.pitch, targets: LumenTuner.guitar)

            LumenPadGrid(columns: 4, rows: 4, titles: names) { pad, velocity in
                sampler.play(pad, velocity)
            }

            LumenWaveformEditor(samples: buffer, selection: $region, isLooping: true,
                                playhead: position) { player.seek(to: $0) }

            LumenVectorscope(source: stereoTap)
            """#
        case .curves:
            return #"""
            @State var easing = LumenEasing.ease
            LumenEasingEditor(easing: $easing)
            LumenSplineEditor(points: $lfoShape)
            LumenToneCurveEditor(curves: $curves, histogram: histogram)
            LumenAutomationLane(points: $lane, playhead: position)
            LumenWaveshaper(drive: $drive)
            LumenVelocityCurve(bend: $bend, hit: lastHit)
            LumenSpringEditor(stiffness: $stiffness, damping: $damping)
            LumenPenPath(anchors: $anchors, isClosed: $closed)

            let eased = easing.value(at: 0.3)
            let shaped = LumenCurveMath.waveshape(sample, drive: drive)
            """#
        case .buttons:
            return #"""
            LumenButton("Continue") { submit() }
                .frame(width: 180, height: 48)

            LumenButton("Get started", variant: .aurora) { start() }
            LumenHoldButton("Hold to delete", confirmedTitle: "Deleted") { deleteItem() }
            LumenIconToggle("Favorite", icon: .heart, isOn: $liked)
            LumenKeycap("REC", isOn: $recording)
            """#
        case .moreButtons:
            return #"""
            LumenButton("Continue", variant: .magnetic) { next() }
            LumenButton("PLAY", variant: .neon) { play() }
            LumenButton("FIRE", variant: .arcade) { fire() }

            LumenSlideToConfirm("Slide to delete", confirmedTitle: "Deleted") { deleteItem() }
            LumenSplitButton("Export", items: formats, style: .unfold,
                             action: { exportDefault() }) { index in export(index) }
            LumenCooldownButton("Resend code", duration: 30,
                                countdown: { "Resend in \($0) s" }) { sendCode() }
            LumenDissolveButton("Delete") { deleteItem() }

            LumenActionButton("New", items: actions, anchor: .bottomTrailing) { index in create(index) }
            LumenTransport(isPlaying: $playing, isRecording: $recording)
            """#
        case .segmented:
            return #"""
            @State var range = 1

            LumenSegmentedPicker("Range", selection: $range, titles: ["Day", "Week", "Month"])
                .frame(width: 280, height: 40)
            """#
        case .range:
            return #"""
            LumenRangeSlider("Price", lower: $low, upper: $high, in: 0...500,
                             minimumDistance: 20, format: { "€\(Int($0))" })
                .frame(width: 300, height: 56)
            """#
        case .stepper:
            return #"""
            LumenStepper("Quantity", value: $quantity, in: 1...99)
                .frame(width: 128, height: 40)

            LumenStepper("Tempo", value: $bpm, in: 40...240, step: 0.5,
                         format: { String(format: "%.1f BPM", $0) })
            """#
        case .textField:
            return #"""
            LumenTextField("Email", text: $email,
                           isInvalid: !email.isEmpty && !email.contains("@"),
                           onSubmit: signIn)

            LumenTextField("Password", text: $password, isSecure: true, isFocused: $passwordFocused)
            """#
        case .color:
            return #"""
            @State var accent = LumenHSB(hue: 0.58, saturation: 0.7, brightness: 1)

            LumenColorWheel("Accent", selection: $accent)
                .frame(width: 240)

            Circle().fill(accent.color)    // use it as a SwiftUI Color
            """#
        case .tabBar:
            return #"""
            LumenTabBar(selection: $tab, items: [
                .init("Home", systemImage: "house.fill"),
                .init("Music", systemImage: "music.note"),
                .init("Search", systemImage: "magnifyingglass"),
                .init("Profile", systemImage: "person.fill")
            ])
            .frame(height: 96)    // the bubble rises above the bar
            """#
        case .radial:
            return #"""
            LumenRadialMenu("Actions", items: [
                .init("Edit", systemImage: "pencil"),
                .init("Copy", systemImage: "doc.on.doc"),
                .init("Share", systemImage: "square.and.arrow.up"),
                .init("Delete", systemImage: "trash")
            ]) { index in perform(index) }
            .frame(width: 240, height: 240)
            """#
        case .menus:
            return #"""
            LumenMenu("Options", items: [
                LumenMenuItem("Duplicate", systemImage: "plus.square.on.square"),
                LumenMenuItem("Delete", systemImage: "trash", isDestructive: true)
            ], style: .liquid) { index in perform(index) }

            LumenPicker("Channel", selection: $channel,
                        items: (1...16).map { LumenMenuItem("Channel \($0)") }, style: .drum)
            """#
        case .list:
            return #"""
            VStack(spacing: 0) {
                LumenListRow("Wi-Fi", systemImage: "wifi", accessory: .value("Home"), position: .first) { … }
                LumenListRow("Airplane mode", systemImage: "airplane", iconColor: .orange,
                             accessory: .toggle($airplane), position: .last)
            }
            """#
        case .progress:
            return #"""
            LumenProgressRing("Upload", value: progress)    // determinate, 0...1
                .frame(width: 120)

            LumenProgressRing("Loading")                     // indeterminate
                .frame(width: 44)
            """#
        case .liquid:
            return #"""
            LumenLiquidGauge("Storage", value: used)
                .frame(width: 90, height: 180)

            LumenLiquidGauge("Battery", value: charge, shape: .circle, respondsToTilt: true)
                .frame(width: 160, height: 160)
            """#
        case .feedback:
            return #"""
            Image(systemName: "info.circle")
                .lumenTooltip("Drive amount")

            @State var toast: LumenToast?

            content
                .lumenToast($toast)
            toast = LumenToast("Preset saved", kind: .success)
            """#
        case .stress:
            return #"""
            LumenDiagnostics.isEnabled = true
            LumenDiagnostics.onStatistics = { stats in
                print(stats)    // frames per second, views per frame, CPU and GPU time
            }
            """#
        }
    }
}

// MARK: - Shell views

struct DemoSidebarRow: View {
    let page: DemoPage

    var body: some View {
        Label {
            Text(page.title)
        } icon: {
            Image(systemName: page.icon)
                .foregroundStyle(Color.accentColor)
        }
    }
}

/// Title, description and an optional code example at the top of each page.
struct DemoPageHeader: View {
    let page: DemoPage
    @Binding var showsCode: Bool

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #else
    private let isCompact = false
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // On a phone the button gets a shorter title to leave room for the page's.
            ViewThatFits(in: .horizontal) {
                titleRow { codeButton(showsCode ? "Hide code" : "Show code", width: 104) }
                titleRow { codeButton(showsCode ? "Hide" : "Code", width: 60) }
            }
            Text(page.subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if showsCode {
                DemoCodeBlock(code: page.code)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: 820, alignment: .leading)
        .padding(.horizontal, isCompact ? 16 : 28)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
    }

    private func titleRow<Trailing: View>(@ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: page.icon)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.accentColor.opacity(0.15)))
            Text(page.title)
                .font(.title.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 12)
            trailing()
        }
    }

    private func codeButton(_ title: String, width: CGFloat) -> some View {
        DemoButton(title, width: width) {
            withAnimation(.snappy) { showsCode.toggle() }
        }
    }
}

struct DemoCodeBlock: View {
    let code: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Card on the welcome page that opens a section.
struct DemoGroupCard: View {
    let group: DemoGroup
    let open: (DemoPage) -> Void

    var body: some View {
        Button {
            if let first = group.pages.first { open(first) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: group.icon)
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    Text("\(group.pages.count)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                Text(group.title)
                    .font(.headline)
                Text(group.blurb)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct DemoFeature: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A Lumen switch with its name next to it, for the settings of a page.
struct DemoToggle: View {
    private let title: String
    @Binding private var isOn: Bool
    private let fillsWidth: Bool

    init(_ title: String, isOn: Binding<Bool>, fillsWidth: Bool = false) {
        self.title = title
        self._isOn = isOn
        self.fillsWidth = fillsWidth
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .fixedSize()
                .accessibilityHidden(true)
            if fillsWidth { Spacer(minLength: 0) }
            LumenToggle(title, isOn: $isOn)
                .frame(width: 54, height: 30)
        }
    }
}

/// A small grey Lumen button, for the settings of a page.
struct DemoButton: View {
    private let title: String
    private let width: CGFloat
    private let action: () -> Void

    private static let style = LumenStyle.default.accent(Color(red: 0.30, green: 0.33, blue: 0.40))

    init(_ title: String, width: CGFloat = 88, action: @escaping () -> Void) {
        self.title = title
        self.width = width
        self.action = action
    }

    var body: some View {
        LumenButton(title, action: action)
            .frame(width: width, height: 36)
            .lumenStyle(Self.style)
    }
}

/// A row that continues on the next line when the screen is too narrow for it.
struct DemoFlow: Layout {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 16
    var lineSpacing: CGFloat = 20

    private struct Line {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func lines(width: CGFloat, subviews: Subviews) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            if !line.indices.isEmpty, line.width + spacing + size.width > width + 0.5 {
                lines.append(line)
                line = Line()
            }
            line.width += (line.indices.isEmpty ? 0 : spacing) + size.width
            line.height = max(line.height, size.height)
            line.indices.append(index)
            line.sizes.append(size)
        }
        if !line.indices.isEmpty { lines.append(line) }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = lines(width: proposal.width ?? .infinity, subviews: subviews)
        let gaps = lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = proposal.width ?? .infinity
        var top = bounds.minY
        for line in lines(width: width, subviews: subviews) {
            var x = bounds.midX - line.width / 2
            for (index, size) in zip(line.indices, line.sizes) {
                let space = line.height - size.height
                let offset: CGFloat = alignment == .top ? 0 : alignment == .bottom ? space : space / 2
                subviews[index].place(at: CGPoint(x: x, y: top + offset),
                                      proposal: ProposedViewSize(width: width, height: nil))
                x += size.width + spacing
            }
            top += line.height + lineSpacing
        }
    }
}

extension View {
    /// At most `width` wide, and narrower when the screen is.
    func fitted(width: CGFloat, height: CGFloat? = nil) -> some View {
        frame(maxWidth: width).frame(height: height)
    }
}
