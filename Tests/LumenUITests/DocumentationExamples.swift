import XCTest
import SwiftUI
import Metal
import AVFAudio
import LumenUI   // not @testable: the examples may only use the public API

// The code shown in README.md and in Sources/LumenUI/LumenUI.docc, kept here so
// that it compiles. When you change an example in the documentation, change it
// here too; when an API change breaks a build here, fix the documentation.
//
// Placeholders (save(), play(_:), …) stand in for app code.

// MARK: - README: quick start / GettingStarted

private struct QuickStartExample: View {
    @State private var gain = 0.5
    @State private var bypass = false
    @State private var tab = 0
    @State private var volume = 0.8

    var body: some View {
        VStack(spacing: 20) {
            LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                .frame(width: 96, height: 96)

            LumenToggle("Bypass", isOn: $bypass)
                .frame(width: 64, height: 36)

            LumenButton("Save", variant: .aurora) { save() }
                .frame(width: 160, height: 48)

            LumenTabBar(selection: $tab, items: [
                LumenTabItem("Home", systemImage: "house.fill"),
                LumenTabItem("Search", systemImage: "magnifyingglass"),
            ])
            .frame(height: 96)

            LumenSlider("Volume", value: $volume, onEditingChanged: { editing in
                if !editing { commitUndoStep() }
            })
        }
        .lumenStyle(.neon)
    }

    func save() {}
    func commitUndoStep() {}
}

// MARK: - Styling

private struct StylingExample: View {
    var body: some View {
        VStack {
            Color.clear.lumenStyle(.ember)
            Color.clear.lumenStyle(.neon.accent(.pink))
            Color.clear.lumenStyle(LumenStyle(accent: .purple, track: .white.opacity(0.1), body: .black))
            Color.clear.lumenStyle(customStyle())
        }
    }

    func customStyle() -> LumenStyle {
        var style = LumenStyle.default
        style.labelColor = SIMD4<Float>(1, 1, 1, 1)
        return style
    }
}

// MARK: - Sliders and knobs

private struct SlidersExample: View {
    @State private var gain = 0.5
    @State private var mode = 0.0
    @State private var volume = 0.8
    @State private var fader = 0.75
    @State private var low = 50.0
    @State private var high = 300.0
    @State private var level = 0.5
    @State private var tension = 0.5
    @State private var angle = 0.0
    @State private var quality = 2
    @State private var position = 0.0
    @State private var hue = 0.5
    @State private var speed = 80.0
    @State private var pan = 0.0
    @State private var cutoff = 0.5
    @State private var resonance = 0.3
    @State private var jx = 0.0
    @State private var jy = 0.0
    @State private var bend = 0.0
    @State private var bpm = 120.0
    let levels: [Float] = [0.2, 0.6, 0.4, 0.9]

    var body: some View {
        VStack {
            knobs
            shapes
            pads
        }
    }

    var knobs: some View {
        VStack {
            LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                .frame(width: 96, height: 96)
            LumenKnob("Mode", value: $mode, in: 0...3, steps: 4,
                      labels: .custom(["Off", "Low", "Mid", "High"]))
                .frame(width: 120, height: 120)
            LumenSlider("Volume", value: $volume, defaultValue: 0.8)
                .frame(width: 240, height: 32)
            LumenSlider("Fader", value: $fader, axis: .vertical)
                .frame(width: 40, height: 200)
            LumenRangeSlider("Price", lower: $low, upper: $high, in: 0...500,
                             format: { "$\(Int($0))" })
                .frame(width: 280, height: 56)
        }
    }

    var shapes: some View {
        VStack {
            LumenLiquidSlider("Level", value: $level)
            LumenStringSlider("Tension", value: $tension)
            LumenRulerSlider("Rotation", value: $angle, in: -45...45, step: 0.5)
            LumenSteppedSlider("Quality", selection: $quality, stops: ["Off", "Low", "Mid", "High", "Max"])
            LumenScrubber("Position", value: $position, in: 0...214, waveform: levels)
            LumenGradientSlider("Hue", value: $hue)
            LumenArcSlider("Speed", value: $speed, in: 0...200, unit: "km/h")
            LumenBipolarSlider("Pan", value: $pan)
            LumenBarsSlider("Volume", value: $volume, bars: 14)
        }
    }

    var pads: some View {
        VStack {
            LumenXYPad("Filter", x: $cutoff, y: $resonance)
                .frame(width: 200, height: 200)
            LumenXYPad("Joystick", x: $jx, y: $jy, in: -1...1, -1...1, springsBack: true)
                .frame(width: 160, height: 160)
            LumenWheel("Pitch", value: $bend, mode: .pitchBend)
                .frame(width: 48, height: 160)
            LumenStepper("Tempo", value: $bpm, in: 40...240, step: 0.5,
                         format: { String(format: "%.1f BPM", $0) })
                .frame(width: 200, height: 44)
        }
    }
}

// MARK: - Audio data / Audio and analysis

private final class AudioExampleEngine {
    let spectrum = LumenScopeSource()
    let meters = LumenMeterSource()
    let stereo = LumenStereoSource()

    func audioThread(magnitudes: [Float], left: Float, right: Float,
                     leftSamples: [Float], rightSamples: [Float]) {
        spectrum.pushSpectrum(magnitudes, sampleRate: 48_000)
        meters.push(peaks: [left, right])
        stereo.push(left: leftSamples, right: rightSamples)
    }
}

private func installMeterTap(on engine: AVAudioEngine, meters: LumenMeterSource) {
    engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
        guard let channels = buffer.floatChannelData else { return }
        meters.push(channelData: channels,
                    channelCount: Int(buffer.format.channelCount),
                    frameCount: Int(buffer.frameLength))
    }
}

private struct AudioExample: View {
    let engine: AudioExampleEngine
    @State private var amp = LumenEnvelope(attack: 0.02, decay: 0.3, sustain: 0.65, release: 0.8)
    @State private var bands = [
        LumenEQBand(.lowCut, frequency: 40),
        LumenEQBand(.lowShelf, frequency: 120, gain: 3),
        LumenEQBand(.peak, frequency: 1_000, gain: -4, q: 1.2),
        LumenEQBand(.highShelf, frequency: 8_000, gain: 2),
    ]
    @State private var region: ClosedRange<Int>? = nil
    let detectedPitch: Double? = 110.4
    let buffer: [Float] = Array(repeating: 0, count: 1_024)
    let playPosition: Int? = 128

    var body: some View {
        VStack {
            displays
            editors
        }
    }

    var displays: some View {
        VStack {
            LumenScope("Spectrum", source: engine.spectrum, mode: .bars)
                .frame(height: 160)
            LumenScope("Scope", source: engine.spectrum, mode: .waveform)
                .frame(height: 120)
            LumenMeter("Master", source: engine.meters)
                .frame(width: 40, height: 220)
            LumenMeter("Send", levels: [0.5, 0.4], segments: 0, orientation: .horizontal)
                .frame(width: 220, height: 24)
            LumenVectorscope(source: engine.stereo)
            LumenVectorscope(source: engine.stereo, persistence: 0.2)
                .frame(width: 240, height: 280)
        }
    }

    var editors: some View {
        VStack {
            LumenEnvelopeEditor("Amp", envelope: $amp,
                                playhead: LumenEnvelope.Playhead(stage: .decay, progress: 0.4))
                .frame(width: 320, height: 160)
            LumenEQ(bands: $bands, source: engine.spectrum)
                .frame(height: 220)
            LumenTuner(frequency: detectedPitch, targets: LumenTuner.guitar)
                .frame(width: 320, height: 160)
            LumenWaveformEditor(samples: buffer, selection: $region, isLooping: true,
                                playhead: playPosition, onSeek: { sample in seek(to: sample) })
                .frame(height: 180)
        }
    }

    func seek(to sample: Int) {}
}

// MARK: - Instruments

private struct InstrumentsExample: View {
    @State private var pattern = Array(repeating: Array(repeating: LumenStep(), count: 16), count: 3)
    let heldNotes: Set<Int> = [60]
    let currentStep: Double? = 3.5
    let names = ["Kick", "Snare"]
    let loopingPads: Set<Int> = [2]
    let lastFlash: LumenPadFlash? = LumenPadFlash(pad: 1, id: 1)

    var body: some View {
        VStack {
            LumenPiano(lowestNote: 48, keyCount: 25, scale: [0, 2, 4, 5, 7, 9, 11], root: 0,
                       playing: heldNotes,
                       onNoteOn: { note, velocity in noteOn(note, velocity) },
                       onNoteOff: { note in noteOff(note) })
                .frame(height: 140)

            LumenSequencer(pattern: $pattern, rows: ["Kick", "Snare", "Hat"], playhead: currentStep)
                .frame(height: 140)

            LumenFretboard(scale: [9, 0, 2, 4, 7], root: 9) { string, fret, note in
                play(note)
            }
            .frame(height: 160)

            LumenPadGrid(columns: 4, rows: 4, titles: names, playing: loopingPads,
                         flash: lastFlash,
                         onPadDown: { pad, velocity in trigger(pad, velocity) },
                         onPadUp: { pad in release(pad) })
                .frame(width: 320, height: 320)
        }
    }

    func noteOn(_ note: Int, _ velocity: Float) {}
    func noteOff(_ note: Int) {}
    func play(_ note: Int) {}
    func trigger(_ pad: Int, _ velocity: Float) {}
    func release(_ pad: Int) {}
}

// MARK: - Buttons and switches

private struct ButtonsExample: View {
    @State private var phase: LumenButton.Phase = .idle
    @State private var playing = false
    @State private var recording = false
    @State private var bypass = false
    @State private var drive = false
    @State private var held = false
    @State private var liked = false

    var body: some View {
        VStack {
            plain
            confirming
            menus
            toggles
        }
    }

    var plain: some View {
        VStack {
            LumenButton("Continue") { submit() }
            LumenButton("Get started", variant: .aurora) { start() }
            LumenButton("Continue", variant: .magnetic) { next() }
            LumenButton("PLAY", variant: .neon) { play() }
            LumenButton("FIRE", variant: .arcade) { fire() }
            LumenButton("Upload", phase: $phase) {
                phase = .loading
                upload { phase = .done }
            }
        }
    }

    var confirming: some View {
        VStack {
            LumenHoldButton("Hold to delete", confirmedTitle: "Deleted") { deleteItem() }
            LumenSlideToConfirm("Slide to delete", confirmedTitle: "Deleted") { deleteItem() }
            LumenDissolveButton("Delete") { deleteItem() }
            LumenCooldownButton("Resend code", duration: 30, countdown: { "Resend in \($0) s" }) {
                resendCode()
            }
        }
    }

    var menus: some View {
        VStack {
            LumenSplitButton("Export", items: [LumenMenuItem("PNG"), LumenMenuItem("PDF")],
                             style: .unfold,
                             action: { export(at: 0) },
                             onSelect: { index in export(at: index) })
                .frame(width: 160, height: 44)

            LumenActionButton("New", items: [
                LumenRadialItem("Note", systemImage: "note.text"),
                LumenRadialItem("Photo", systemImage: "photo"),
            ], anchor: .bottomTrailing) { index in create(index) }
                .frame(width: 240, height: 240)

            LumenTransport(isPlaying: $playing, isRecording: $recording,
                           buttons: [.rewind, .play, .stop, .record, .forward]) { kind in
                if kind == .rewind { rewind() }
            }
            .frame(width: 300, height: 56)
        }
    }

    var toggles: some View {
        VStack {
            LumenToggle("Bypass", isOn: $bypass)
            LumenStompButton("Drive", isOn: $drive)
            LumenStompButton("Tap", isOn: $held, momentary: true)
            LumenIconToggle("Favorite", icon: .heart, isOn: $liked)
            LumenKeycap("REC", isOn: $recording)
        }
    }

    func submit() {}
    func start() {}
    func next() {}
    func play() {}
    func fire() {}
    func upload(_ done: @escaping () -> Void) {}
    func deleteItem() {}
    func resendCode() {}
    func export(at index: Int) {}
    func create(_ index: Int) {}
    func rewind() {}
}

// MARK: - Curve editors

private struct CurvesExample: View {
    @State private var easing = LumenEasing.easeInOut
    @State private var shape = [CGPoint(x: 0, y: 0.2), CGPoint(x: 0.5, y: 0.9), CGPoint(x: 1, y: 0.4)]
    @State private var curves = LumenToneCurves()
    @State private var channel = LumenToneCurves.Channel.rgb
    @State private var lane = [
        LumenAutomationPoint(time: 0, value: 0.2),
        LumenAutomationPoint(time: 0.5, value: 0.8, bend: 0.4),
        LumenAutomationPoint(time: 1, value: 0.3),
    ]
    @State private var drive = 0.5
    @State private var bend = 0.0
    @State private var stiffness = 170.0
    @State private var damping = 26.0
    @State private var anchors: [LumenPenAnchor] = []
    @State private var closed = false
    let histogram: [Float] = [0.1, 0.4, 0.8, 0.3]
    let position: Double? = 0.25
    let lastHit: LumenVelocityHit? = LumenVelocityHit(velocity: 96, id: 1)

    var body: some View {
        VStack {
            LumenEasingEditor(easing: $easing)
                .frame(width: 280, height: 320)
            LumenSplineEditor(points: $shape)
                .frame(width: 280, height: 200)
            LumenToneCurveEditor(curves: $curves, channel: $channel, histogram: histogram)
                .frame(width: 280, height: 280)
            LumenAutomationLane(points: $lane, playhead: position)
                .frame(height: 140)
            LumenWaveshaper(drive: $drive)
                .frame(width: 240, height: 240)
            LumenVelocityCurve(bend: $bend, hit: lastHit)
                .frame(width: 240, height: 240)
            LumenSpringEditor(stiffness: $stiffness, damping: $damping)
                .frame(width: 280, height: 240)
            LumenPenPath(anchors: $anchors, isClosed: $closed)
                .frame(width: 320, height: 240)
        }
    }

    func maths() -> [Double] {
        [
            easing.value(at: 0.5),
            curves.value(0.5, channel: .rgb),
            LumenCurveMath.automationValue(lane, at: 0.25),
            LumenCurveMath.waveshape(0.5, drive: drive),
            LumenCurveMath.velocity(0.5, bend: bend),
            LumenCurveMath.springResponse(0.1, stiffness: stiffness, damping: damping),
        ]
    }
}

// MARK: - Navigation and feedback

private struct NavigationExample: View {
    @State private var range = 0
    @State private var tab = 0
    @State private var channel = 0
    @State private var airplane = false
    @State private var email = ""
    @State private var password = ""
    @State private var passwordFocused = false
    @State private var accent = LumenHSB(hue: 0.58, saturation: 0.7, brightness: 1)
    @State private var drive = 0.5
    @State private var toast: LumenToast?
    let progress = 0.4
    let used = 0.6
    let charge = 0.8

    var body: some View {
        VStack {
            pickers
            menus
            rows
            input
            status
        }
        .lumenToast($toast)
    }

    var pickers: some View {
        VStack {
            LumenSegmentedPicker("Range", selection: $range, titles: ["Day", "Week", "Month"])
                .frame(width: 280, height: 40)
            LumenTabBar(selection: $tab, items: [
                LumenTabItem("Home", systemImage: "house.fill"),
                LumenTabItem("Search", systemImage: "magnifyingglass"),
                LumenTabItem("Profile", systemImage: "person.fill"),
            ])
            .frame(height: 96)
        }
    }

    var menus: some View {
        VStack {
            LumenMenu("Options", items: [
                LumenMenuItem("Duplicate", systemImage: "plus.square.on.square"),
                LumenMenuItem("Delete", systemImage: "trash", isDestructive: true),
            ]) { index in handle(index) }
                .frame(width: 160, height: 40)

            LumenPicker("Channel", selection: $channel,
                        items: (1...16).map { LumenMenuItem("Channel \($0)") }, style: .drum)
                .frame(width: 160, height: 40)

            LumenRadialMenu("Actions", items: [
                LumenRadialItem("Copy", systemImage: "doc.on.doc"),
                LumenRadialItem("Share", systemImage: "square.and.arrow.up"),
                LumenRadialItem("Delete", systemImage: "trash"),
            ]) { index in handle(index) }
                .frame(width: 240, height: 240)
        }
    }

    var rows: some View {
        VStack {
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

            ForEach(0..<3, id: \.self) { index in
                LumenListRow("Row \(index)", position: LumenRowPosition.of(index: index, count: 3))
            }
        }
    }

    var input: some View {
        VStack {
            LumenTextField("Email", text: $email, isInvalid: !email.isEmpty && !email.contains("@"))
                .frame(width: 300, height: 56)
            LumenTextField("Password", text: $password, isSecure: true, isFocused: $passwordFocused)
                .frame(width: 300, height: 56)
            LumenColorWheel("Accent", selection: $accent)
                .frame(width: 240, height: 240)
            Rectangle().fill(accent.color)
        }
    }

    var status: some View {
        VStack {
            LumenProgressRing("Upload", value: progress)
            LumenProgressRing("Loading")
            LumenLiquidGauge("Storage", value: used)
            LumenLiquidGauge("Battery", value: charge, shape: .circle, respondsToTilt: true)
            LumenKnob("Drive", value: $drive)
                .lumenTooltip("Input drive")
            Button("Save") { toast = LumenToast("Preset saved", kind: .success) }
        }
    }

    func handle(_ index: Int) {}
    func openWiFi() {}
    func deleteDraft() {}
}

// MARK: - UIKit and AppKit

@MainActor
private func platformViewExample(in view: LumenPlatformView) {
    let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 96, height: 96))
    knob.label = "Gain"
    knob.range = 0...1
    knob.value = 0.5
    knob.defaultValue = 0.5
    knob.style = .ember
    knob.onValueChange = { value in print(value) }
    knob.onEditingChanged = { editing in print(editing ? "began" : "ended") }
    view.addSubview(knob)

    LumenTooltip.show("Input drive", from: knob)
    LumenTooltip.hide(from: knob)
    LumenToastCenter.show(LumenToast("Preset saved", kind: .success), from: view)
}

#if canImport(UIKit)
import UIKit

// MARK: - UIKit and AppKit (UIKit only)

/// Auto Layout with a knob and a slider, as in UIKitAndAppKit.md.
@MainActor
private final class KnobAndSliderViewController: UIViewController {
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

/// A cell with one `LumenListRowView`, as in UIKitAndAppKit.md.
@MainActor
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

/// Sets `reduceMotion` on a view and on every control below it.
@MainActor
private func applyReduceMotion(to view: UIView, _ reduceMotion: Bool) {
    if let control = view as? LumenControlView { control.reduceMotion = reduceMotion }
    for child in view.subviews { applyReduceMotion(to: child, reduceMotion) }
}

/// Passes the Reduce Motion setting on to every control, now and when it changes.
/// Returns the observer token; cancel it when the view controller goes away.
@MainActor
private func followReduceMotion(from root: UIView) -> NSObjectProtocol? {
    applyReduceMotion(to: root, UIAccessibility.isReduceMotionEnabled)
    return NotificationCenter.default.addObserver(
        forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main
    ) { _ in
        MainActor.assumeIsolated {
            applyReduceMotion(to: root, UIAccessibility.isReduceMotionEnabled)
        }
    }
}
#endif

// MARK: - Custom shaders

/// The runtime-compiled shader from CustomShaders.md.
private let documentationKnobShader = """
#include <metal_stdlib>
using namespace metal;

struct LUVertexOut { float4 position [[position]]; };

typedef struct {
    float4 accentColor; float4 trackColor; float4 bodyColor; float4 labelColor;
    float2 size; float scale; float time; float value;
    float pressed; float hover; float enabled; float radius; float ticks;
} LUControlUniforms;

fragment float4 flat_knob_fragment(LUVertexOut in [[stage_in]],
                                   constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    float d = length(p) - u.radius * 0.8;
    float a = 1.0 - smoothstep(-0.5, 0.5, d * u.scale);
    float4 c = mix(u.bodyColor, u.accentColor, u.value);
    return float4(c.rgb * a, a) * mix(0.4, 1.0, u.enabled);
}
"""

@MainActor
private func customShaderExample() throws -> LumenStyle {
    if let library = LumenRenderer.shared.device.makeDefaultLibrary() {
        LumenRenderer.shared.register(library: library)
    }
    try LumenRenderer.shared.registerLibrary(source: documentationKnobShader)

    var style = LumenStyle.default
    style.knobFragment = "flat_knob_fragment"
    return style
}

// MARK: - Performance

@MainActor
private func diagnosticsExample() {
    LumenDiagnostics.isEnabled = true
    LumenDiagnostics.onStatistics = { stats in
        print(String(format: "%.0f fps, %.1f views, CPU %.2f ms, GPU %.2f ms",
                     stats.framesPerSecond, stats.viewsPerFrame,
                     stats.cpuMilliseconds, stats.gpuMilliseconds))
    }
}

// MARK: - Tests

@MainActor
final class DocumentationExampleTests: XCTestCase {

    /// Most of the value of this file is that it compiles. This test also
    /// makes sure the example views can be created.
    func testExampleViewsCanBeCreated() {
        let engine = AudioExampleEngine()
        let views: [any View] = [
            QuickStartExample(), StylingExample(), SlidersExample(),
            AudioExample(engine: engine), InstrumentsExample(), ButtonsExample(),
            CurvesExample(), NavigationExample(),
        ]
        XCTAssertEqual(views.count, 8)
        XCTAssertEqual(StylingExample().customStyle().labelColor, SIMD4<Float>(1, 1, 1, 1))
    }

    #if canImport(UIKit)
    /// The UIKit examples of UIKitAndAppKit.md can be created and reused.
    func testUIKitExamplesCanBeCreated() {
        let controller = KnobAndSliderViewController()
        _ = controller.view
        let token = followReduceMotion(from: controller.view)
        if let token { NotificationCenter.default.removeObserver(token) }

        let cell = DocumentationRowCell(style: .default, reuseIdentifier: "DocumentationRowCell")
        cell.configure(title: "Wi-Fi", systemImage: "wifi", accessory: .chevron, position: .first)
        cell.prepareForReuse()
        XCTAssertEqual(cell.row.title, "")
    }
    #endif

    /// The shader printed in CustomShaders.md must compile and contain its function.
    func testCustomShaderExampleCompiles() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("Metal is not available")
        }
        let library = try device.makeLibrary(source: documentationKnobShader, options: nil)
        XCTAssertNotNil(library.makeFunction(name: "flat_knob_fragment"))
    }
}
