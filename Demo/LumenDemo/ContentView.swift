import SwiftUI
import LumenUI

struct ContentView: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #else
    private let isCompact = false
    #endif

    @State private var selection: DemoPage? = .welcome
    @State private var showsCode = false
    @State private var showsDisplaySettings = false

    @State private var size: Double = 96
    @State private var enabled = true
    @State private var lightMode = false

    @State private var email = ""
    @State private var password = ""
    @State private var passwordFocused = false
    @State private var nickname = "Night owl"
    @State private var search = ""
    @State private var submitted = "—"

    @State private var quantity = 1.0

    @State private var menuAction = "—"
    @State private var toast: LumenToast?

    @State private var airplane = false

    @State private var pianoNote = "Play the keys"
    @State private var eqBands = [
        LumenEQBand(.lowCut, frequency: 40, q: 0.7),
        LumenEQBand(frequency: 250, gain: -4, q: 1.2),
        LumenEQBand(frequency: 2500, gain: 5, q: 0.8),
        LumenEQBand(.highShelf, frequency: 10_000, gain: 3, q: 0.7),
    ]
    @State private var beatPattern = ContentView.seedPattern
    @State private var sequencerPlaying = true
    @State private var fretNote = "Tap or strum the strings"
    @State private var strum: Set<Int> = []
    @State private var stereo = DemoStereo()
    @State private var tunerRunning = true
    @State private var padNote = "Tap the pads"
    @State private var padsDemo = true
    @State private var waveSelection: ClosedRange<Int>? = 36_000...84_000
    @State private var waveLooping = true
    @State private var waveSeek: (sample: Int, time: Double)?
    @State private var presetRow = 1
    @State private var listMessage = "Tap a row"
    @State private var inbox = ContentView.inboxSeed
    @State private var sortIndex = 0
    @State private var presetIndex = 2
    @State private var channelIndex = 0
    @State private var tempo = 120.0
    @State private var voices = 8.0
    @State private var isEditing = false

    @State private var gain = 0.5
    @State private var drive = 0.7
    @State private var mix = 0.3

    @State private var mode = 1.0
    @State private var octave = 0.0
    @State private var level = 5.0

    @State private var volume = 0.8
    @State private var bands = 3.0
    @State private var faders = [0.75, 0.5, 0.9]

    @State private var bypass = false
    @State private var sync = true
    @State private var loop = false
    @State private var driveOn = true
    @State private var chorusOn = false
    @State private var tapHeld = false

    @State private var cutoff = 0.6
    @State private var resonance = 0.35
    @State private var joyX = 0.0
    @State private var joyY = 0.0

    @State private var pitchBend = 0.0
    @State private var modulation = 0.25

    @State private var ampEnvelope = LumenEnvelope()
    @State private var filterEnvelope = LumenEnvelope(attack: 0.4, decay: 1.0, sustain: 0.3, release: 1.5)
    @State private var playNote = true

    @State private var signal = DemoSignal()
    @State private var scopeRunning = true
    @State private var metersRunning = true
    @State private var sendLevel = 0.5
    @State private var progressRunning = true
    @State private var manualProgress = 0.35

    @State private var uploadPhase: LumenButton.Phase = .idle
    @State private var moreAction = "Try the buttons"
    @State private var shapeLevel = 0.6
    @State private var curveEasing = LumenEasing.ease
    @State private var curveSpline = [CGPoint(x: 0.05, y: 0.3), CGPoint(x: 0.3, y: 0.8), CGPoint(x: 0.55, y: 0.35),
                                      CGPoint(x: 0.8, y: 0.7), CGPoint(x: 0.95, y: 0.5)]
    @State private var curveTones = LumenToneCurves(rgb: [CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.22),
                                                         CGPoint(x: 0.7, y: 0.8), CGPoint(x: 1, y: 1)])
    @State private var curveLane = [LumenAutomationPoint(time: 0, value: 0.2), LumenAutomationPoint(time: 0.25, value: 0.8, bend: 0.6),
                                    LumenAutomationPoint(time: 0.5, value: 0.45, bend: -0.5), LumenAutomationPoint(time: 0.75, value: 0.9),
                                    LumenAutomationPoint(time: 1, value: 0.3)]
    @State private var curveDrive = 2.5
    @State private var curveBend = 0.3
    @State private var curveStiffness = 180.0
    @State private var curveDamping = 0.35
    @State private var curveAnchors: [LumenPenAnchor] = []
    @State private var curveClosed = false
    @State private var shapeTension = 0.4
    @State private var shapeAngle = 12.5
    @State private var shapeQuality = 2
    @State private var shapePosition = 75.0
    @State private var shapeHue = 0.58
    @State private var shapeSpeed = 120.0
    @State private var shapePan = 0.0
    @State private var shapeVolume = 0.7
    @State private var transportPlaying = false
    @State private var transportRecording = false
    @State private var lastAction = "Tap a button"
    @State private var liked = false
    @State private var starred = true
    @State private var recording = false
    @State private var muted = false
    @State private var soloed = true

    @State private var timeRange = 1
    @State private var mediaKind = 0
    @State private var appearance = 1

    @State private var priceLow = 120.0
    @State private var priceHigh = 380.0
    @State private var hoursFrom = 9.0
    @State private var hoursTo = 17.0
    @State private var bandLow = 0.3
    @State private var bandHigh = 0.3

    @State private var pickedColor = LumenHSB(hue: 0.08, saturation: 0.78, brightness: 1)
    @State private var previewKnob = 0.6
    @State private var previewSlider = 0.4
    @State private var previewToggle = true

    @State private var tankLevel = 0.62
    @State private var orbLevel = 0.35
    @State private var tiltOn = false

    @State private var radialPick = "Press and hold a button, slide to a petal, release"

    @State private var appTab = 0
    @State private var modeTab = 1
    @State private var gridTab = 0

    private let appTabs: [LumenTabItem] = [
        .init("Home", systemImage: "house.fill"),
        .init("Music", systemImage: "music.note"),
        .init("Search", systemImage: "magnifyingglass"),
        .init("Library", systemImage: "books.vertical.fill"),
        .init("Profile", systemImage: "person.fill")
    ]

    private let modeTabs: [LumenTabItem] = [
        .init("Day", systemImage: "sun.max.fill"),
        .init("Night", systemImage: "moon.fill"),
        .init("Auto", systemImage: "circle.lefthalf.filled")
    ]

    private let radialItems: [LumenRadialItem] = [
        .init("Edit", systemImage: "pencil"),
        .init("Copy", systemImage: "doc.on.doc"),
        .init("Favorite", systemImage: "star.fill"),
        .init("Share", systemImage: "square.and.arrow.up"),
        .init("Delete", systemImage: "trash")
    ]

    private let fanItems: [LumenRadialItem] = [
        .init("Camera", systemImage: "camera.fill"),
        .init("Photo", systemImage: "photo"),
        .init("Voice", systemImage: "mic.fill"),
        .init("Location", systemImage: "location.fill")
    ]

    @State private var gridValues = Array(repeating: 0.5, count: 24)
    @State private var gridFaders = (0..<12).map { Double($0) / 11 }
    @State private var gridSliders = [0.2, 0.4, 0.6, 0.8]
    @State private var gridToggles = (0..<12).map { $0.isMultiple(of: 2) }
    @State private var gridStomps = (0..<6).map { $0.isMultiple(of: 3) }
    @State private var gridPadX = [0.3, 0.7]
    @State private var gridPadY = [0.7, 0.3]
    @State private var gridWheels = [0.0, 0.5, -0.5, 0.25]
    @State private var gridKeys = [false, true]
    @State private var gridIcons = [true, false]
    @State private var gridSegments = [0, 2]
    @State private var gridRangeLow = [0.2, 0.4]
    @State private var gridRangeHigh = [0.6, 0.9]
    @State private var gridColor = LumenHSB(hue: 0.5, saturation: 0.7, brightness: 1)
    @State private var gridEnvelopes = [LumenEnvelope(attack: 0.05, decay: 0.4, sustain: 0.6, release: 0.6),
                                        LumenEnvelope(attack: 0.6, decay: 0.8, sustain: 0.35, release: 1.2)]

    @State private var animateStress = false
    @State private var frameMeter = FrameRateMeter()
    @State private var renderStats: LumenRenderStatistics?

    private let gridStyles: [LumenStyle] = [.default, .ember, .neon]

    private var scale: CGFloat { size / 96 }

    private var pageBackground: Color { Color(white: lightMode ? 0.94 : 0.08) }

    /// Violet bubble on a plum bar.
    private static let violetTabs = LumenStyle(
        accent: SIMD4<Float>(0.72, 0.56, 1.00, 1),
        track: SIMD4<Float>(1, 1, 1, 0.10),
        body: SIMD4<Float>(0.22, 0.18, 0.32, 1)
    )

    /// Coral bubble on a warm brown bar.
    private static let coralTabs = LumenStyle(
        accent: SIMD4<Float>(1.00, 0.44, 0.38, 1),
        track: SIMD4<Float>(1, 1, 1, 0.10),
        body: SIMD4<Float>(0.30, 0.20, 0.17, 1)
    )

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(DemoGroup.allCases) { group in
                    Section(group.title) {
                        ForEach(group.pages) { page in
                            NavigationLink(value: page) {
                                DemoSidebarRow(page: page)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Lumen")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            #endif
        } detail: {
            // The geometry reader takes the size the window gives it and never
            // asks for more, so a page's content can't make the window grow.
            GeometryReader { proxy in
                detail(for: selection ?? .welcome)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsDisplaySettings.toggle()
                    } label: {
                        Label("Display", systemImage: "slider.horizontal.below.rectangle")
                    }
                    .help("Size, enabled state and light mode")
                    .popover(isPresented: $showsDisplaySettings) {
                        displaySettings
                            .presentationCompactAdaptation(.popover)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 480)
        #endif
        .preferredColorScheme(lightMode ? .light : .dark)
        .onChange(of: selection) { showsCode = false }
    }

    // MARK: Pages

    @ViewBuilder
    private func detail(for page: DemoPage) -> some View {
        Group {
            if page == .welcome {
                welcomePage
            } else {
                VStack(spacing: 0) {
                    DemoPageHeader(page: page, showsCode: $showsCode)
                    Divider().opacity(0.5)
                    if page.managesOwnLayout {
                        content(for: page)
                    } else {
                        ScrollView {
                            content(for: page)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(pageBackground)
        .navigationTitle(page.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private func content(for page: DemoPage) -> some View {
        switch page {
        case .welcome: welcomePage
        case .knobs: self.page { knobsTab }
        case .sliders: self.page { slidersTab }
        case .sliderShapes: self.page { sliderShapesTab }
        case .switches: self.page { switchesTab }
        case .xyPad: self.page { xyPadTab }
        case .wheels: self.page { wheelsTab }
        case .envelope: self.page { envelopeTab }
        case .scope: self.page { scopeTab }
        case .meters: self.page { metersTab }
        case .instruments: self.page { instrumentsTab }
        case .analysis: self.page { analysisTab }
        case .curves: self.page { curvesTab }
        case .buttons: self.page { buttonsTab }
        case .moreButtons: self.page { moreButtonsTab }
        case .segmented: self.page { segmentedTab }
        case .range: self.page { rangeTab }
        case .stepper: self.page { stepperTab }
        case .textField: self.page { textFieldTab }
        case .color: self.page { colorTab }
        case .tabBar: self.page { tabBarTab }
        case .radial: self.page { radialTab }
        case .menus: self.page { menusTab }
        case .list: self.page { listTab }
        case .progress: self.page { progressTab }
        case .liquid: self.page { liquidTab }
        case .feedback: self.page { feedbackTab }
        case .stress: self.page { stressTab }
        }
    }

    // MARK: Welcome

    private var welcomePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Lumen")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                    Text("Controls drawn entirely by Metal shaders, for SwiftUI, UIKit and AppKit.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // A few live controls, bound to the same values as their pages.
                DemoFlow(spacing: 28) {
                    VStack(spacing: 8) {
                        LumenKnob("Gain", value: $gain, defaultValue: 0.5)
                            .frame(width: 88, height: 88)
                            .lumenStyle(.neon)
                        caption("Gain", String(format: "%.2f", gain))
                    }
                    VStack(spacing: 8) {
                        LumenToggle("Bypass", isOn: $bypass)
                            .frame(width: 64, height: 36)
                        caption("Bypass", bypass ? "On" : "Off")
                    }
                    VStack(spacing: 8) {
                        LumenSegmentedPicker("Range", selection: $timeRange, titles: ["Day", "Week", "Month"])
                            .frame(width: 240, height: 38)
                        caption("Range", ["Day", "Week", "Month"][timeRange])
                    }
                }
                .padding(isCompact ? 16 : 24)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 20).fill(Color.primary.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.primary.opacity(0.08)))

                VStack(alignment: .leading, spacing: 14) {
                    DemoFeature(icon: "cpu", title: "Drawn on the GPU",
                                text: "Shapes, glows, text and animation come from fragment shaders, not layers or images.")
                    DemoFeature(icon: "arrow.up.left.and.arrow.down.right", title: "Sharp at any size",
                                text: "Everything is a signed distance field. Try the Display button in the toolbar.")
                    DemoFeature(icon: "swift", title: "Drop-in SwiftUI views",
                                text: "Each page shows the code for its control. Tap \"Show code\" at the top.")
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text("Explore")
                        .font(.title2.bold())
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 14)], spacing: 14) {
                        ForEach(DemoGroup.allCases.filter { $0 != .start }) { group in
                            DemoGroupCard(group: group) { selection = $0 }
                        }
                    }
                }
            }
            .frame(maxWidth: 860, alignment: .leading)
            .padding(isCompact ? 16 : 32)
            .frame(maxWidth: .infinity)
        }
        .disabled(!enabled)
    }

    // MARK: Display settings

    private var displaySettings: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Display")
                .font(.headline)
            Toggle("Enabled", isOn: $enabled)
            Toggle("Light mode", isOn: $lightMode)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Size")
                    Spacer()
                    Text("\(Int(size)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $size, in: 40...200)
            }
            Text(isEditing ? "A control is being edited" : "Controls idle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 280)
    }

    /// Type-erased, so that `content(for:)` doesn't hold every page on the stack
    /// at once: the main thread of an iPhone has only 1 MB.
    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> AnyView {
        AnyView(
            VStack(spacing: 28) {
                content()
            }
            .disabled(!enabled)
            .padding(isCompact ? 16 : 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(pageBackground)
        )
    }

    // MARK: Knobs

    private var knobsTab: some View {
        Group {
            DemoFlow(spacing: isCompact ? 16 : 28) {
                knob("Gain", value: $gain, style: .default)
                knob("Drive", value: $drive, style: .ember)
                knob("Mix", value: $mix, style: .neon)
            }

            DemoFlow(spacing: 12) {
                labeledKnob("Mode", value: $mode, in: 0...3, steps: 4,
                            labels: .custom(["Off", "Low", "Mid", "High"]), style: .neon)
                labeledKnob("Octave", value: $octave, in: -2...2, steps: 5,
                            labels: .values(format: "%+.0f"), style: .ember)
                labeledKnob("Level", value: $level, in: 0...10, steps: nil,
                            labels: .values(count: 6, format: "%.0f"), style: .default)
            }
        }
    }

    private func knob(_ title: String, value: Binding<Double>, style: LumenStyle) -> some View {
        VStack(spacing: 10) {
            LumenKnob(title, value: value, defaultValue: 0.5) { isEditing = $0 }
                .frame(width: size, height: size)
                .lumenStyle(style)
            caption(title, String(format: "%.2f", value.wrappedValue))
        }
    }

    private func labeledKnob(_ title: String,
                             value: Binding<Double>,
                             in range: ClosedRange<Double>,
                             steps: Int?,
                             labels: LumenKnobLabels,
                             style: LumenStyle) -> some View {
        VStack(spacing: 6) {
            LumenKnob(title, value: value, in: range,
                      defaultValue: range.lowerBound, steps: steps, labels: labels) { isEditing = $0 }
                .frame(width: 100 * scale, height: 100 * scale)
                .lumenStyle(style)
            caption(title, String(format: "%.2f", value.wrappedValue))
        }
    }

    // MARK: Sliders

    private var slidersTab: some View {
        HStack(alignment: .center, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                caption("Volume", String(format: "%.2f", volume))
                LumenSlider("Volume", value: $volume, defaultValue: 0.8,
                            thickness: 32 * scale) { isEditing = $0 }

                caption("Bands", "\(Int(bands))")
                LumenSlider("Bands", value: $bands, in: 1...5, defaultValue: 3, steps: 5,
                            thickness: 32 * scale) { isEditing = $0 }
                    .lumenStyle(.ember)
            }
            .frame(maxWidth: 260 * scale)

            HStack(spacing: 10) {
                ForEach(faders.indices, id: \.self) { index in
                    LumenSlider("Fader \(index + 1)", value: $faders[index], defaultValue: 0.75,
                                axis: .vertical, thickness: 28 * scale) { isEditing = $0 }
                        .frame(height: 120 * scale)
                        .lumenStyle(gridStyles[index % gridStyles.count])
                }
            }
        }
    }

    // MARK: Switches

    private var switchesTab: some View {
        Group {
            DemoFlow(spacing: 32) {
                toggle("Bypass", isOn: $bypass, style: .default)
                toggle("Sync", isOn: $sync, style: .ember)
                toggle("Loop", isOn: $loop, style: .neon)
            }

            DemoFlow(spacing: 32) {
                stomp("Drive", isOn: $driveOn, momentary: false, style: .ember)
                stomp("Chorus", isOn: $chorusOn, momentary: false, style: .neon)
                stomp("Tap", isOn: $tapHeld, momentary: true, style: .default)
            }
        }
    }

    private func toggle(_ title: String, isOn: Binding<Bool>, style: LumenStyle) -> some View {
        VStack(spacing: 10) {
            LumenToggle(title, isOn: isOn)
                .frame(width: 64 * scale)
                .lumenStyle(style)
            caption(title, isOn.wrappedValue ? "On" : "Off")
        }
    }

    private func stomp(_ title: String, isOn: Binding<Bool>, momentary: Bool, style: LumenStyle) -> some View {
        VStack(spacing: 10) {
            LumenStompButton(title, isOn: isOn, momentary: momentary)
                .frame(width: 80 * scale)
                .lumenStyle(style)
            caption(title, momentary ? (isOn.wrappedValue ? "Held" : "Momentary")
                                     : (isOn.wrappedValue ? "On" : "Off"))
        }
    }

    // MARK: XY pad

    private var xyPadTab: some View {
        DemoFlow(alignment: .top, spacing: 32) {
            VStack(spacing: 10) {
                LumenXYPad("Filter", x: $cutoff, y: $resonance,
                           defaultX: 0.6, defaultY: 0.35) { isEditing = $0 }
                    .fitted(width: 200 * scale, height: 200 * scale)
                caption("Filter", "cutoff \(Int(cutoff * 100))  ·  res \(Int(resonance * 100))")
            }

            VStack(spacing: 10) {
                LumenXYPad("Joystick", x: $joyX, y: $joyY, in: -1...1, -1...1,
                           defaultX: 0, defaultY: 0, springsBack: true, gridDivisions: 2) { isEditing = $0 }
                    .frame(width: 140 * scale, height: 140 * scale)
                    .lumenStyle(.neon)
                caption("Joystick", String(format: "%+.2f  ·  %+.2f", joyX, joyY))
            }
        }
    }

    // MARK: Wheels

    private var wheelsTab: some View {
        HStack(spacing: 40) {
            VStack(spacing: 10) {
                LumenWheel("Pitch", value: $pitchBend, mode: .pitchBend) { isEditing = $0 }
                    .frame(height: 180 * scale)
                    .lumenStyle(.ember)
                caption("Pitch", String(format: "%+.2f", pitchBend))
            }

            VStack(spacing: 10) {
                LumenWheel("Mod", value: $modulation, defaultValue: 0) { isEditing = $0 }
                    .frame(height: 180 * scale)
                    .lumenStyle(.neon)
                caption("Mod", "\(Int(modulation * 127))")
            }
        }
    }

    // MARK: Envelope

    private var envelopeTab: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !playNote)) { context in
            let t = context.date.timeIntervalSinceReferenceDate

            VStack(spacing: 22) {
                Toggle("Play note", isOn: $playNote)
                    .fixedSize()

                VStack(spacing: 8) {
                    LumenEnvelopeEditor("Amp", envelope: $ampEnvelope,
                                        defaultEnvelope: LumenEnvelope(),
                                        playhead: playNote ? notePlayhead(ampEnvelope, time: t) : nil) { isEditing = $0 }
                        .fitted(width: 320 * scale, height: 160 * scale)
                    caption("Amp", envelopeText(ampEnvelope))
                }

                VStack(spacing: 8) {
                    LumenEnvelopeEditor("Filter", envelope: $filterEnvelope,
                                        curvature: 0.2,
                                        defaultEnvelope: LumenEnvelope(attack: 0.4, decay: 1.0, sustain: 0.3, release: 1.5),
                                        playhead: playNote ? notePlayhead(filterEnvelope, time: t) : nil) { isEditing = $0 }
                        .fitted(width: 240 * scale, height: 110 * scale)
                        .lumenStyle(.ember)
                    caption("Filter", envelopeText(filterEnvelope))
                }
            }
        }
    }

    /// Simulates a note: attack, decay, 0.8 s of sustain, release, then 0.5 s of silence.
    private func notePlayhead(_ e: LumenEnvelope, time: Double) -> LumenEnvelope.Playhead? {
        let hold = 0.8
        let gap = 0.5
        let cycle = e.attack + e.decay + hold + e.release + gap
        var t = time.truncatingRemainder(dividingBy: cycle)
        if t < e.attack { return .init(stage: .attack, progress: t / e.attack) }
        t -= e.attack
        if t < e.decay { return .init(stage: .decay, progress: t / e.decay) }
        t -= e.decay
        if t < hold { return .init(stage: .sustain, progress: t / hold) }
        t -= hold
        if t < e.release { return .init(stage: .release, progress: t / e.release) }
        return nil
    }

    private func envelopeText(_ e: LumenEnvelope) -> String {
        func ms(_ s: Double) -> String { s < 1 ? "\(Int((s * 1000).rounded())) ms" : String(format: "%.2f s", s) }
        return "A \(ms(e.attack)) · D \(ms(e.decay)) · S \(Int((e.sustain * 100).rounded()))% · R \(ms(e.release))"
    }

    // MARK: Scope

    private var scopeTab: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !scopeRunning)) { context in
            let _ = scopeRunning ? signal.update(time: context.date.timeIntervalSinceReferenceDate) : ()

            VStack(spacing: 18) {
                Toggle("Running", isOn: $scopeRunning)
                    .fixedSize()

                VStack(spacing: 8) {
                    LumenScope("Spectrum bars", source: signal.spectrum, isLive: scopeRunning)
                        .fitted(width: 360 * scale, height: 130 * scale)
                    caption("Bars", "48 log bands · peak hold")
                }

                VStack(spacing: 8) {
                    LumenScope("Spectrum line", source: signal.spectrum, mode: .line,
                               bandCount: 96, isLive: scopeRunning)
                        .fitted(width: 360 * scale, height: 110 * scale)
                        .lumenStyle(.neon)
                    caption("Line", "96 bands, smoothed")
                }

                VStack(spacing: 8) {
                    LumenScope("Oscilloscope", source: signal.waveform, mode: .waveform, isLive: scopeRunning)
                        .fitted(width: 360 * scale, height: 90 * scale)
                        .lumenStyle(.ember)
                    caption("Waveform", "triggered on rising zero crossing")
                }
            }
        }
    }

    // MARK: Meters

    private var metersTab: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !metersRunning)) { context in
            let _ = metersRunning ? signal.update(time: context.date.timeIntervalSinceReferenceDate) : ()

            VStack(spacing: 22) {
                HStack(spacing: 16) {
                    Toggle("Running", isOn: $metersRunning)
                        .fixedSize()
                    Text("Tap a meter to clear its clip light")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                DemoFlow(alignment: .bottom, spacing: 28) {
                    VStack(spacing: 8) {
                        LumenMeter("Master", source: signal.stereoMeters, isLive: metersRunning)
                            .frame(width: 44 * scale, height: 220 * scale)
                        caption("Master", "24 segments")
                    }

                    VStack(spacing: 8) {
                        LumenMeter("Master smooth", source: signal.stereoMeters, segments: 0, isLive: metersRunning)
                            .frame(width: 30 * scale, height: 220 * scale)
                            .lumenStyle(.neon)
                        caption("Smooth", "RMS + peak")
                    }

                    VStack(spacing: 8) {
                        LumenMeter("Bus", source: signal.busMeters, segments: 16, isLive: metersRunning)
                            .frame(width: 120 * scale, height: 160 * scale)
                            .lumenStyle(.ember)
                        caption("8-channel bus", "16 segments")
                    }
                }

                VStack(spacing: 8) {
                    LumenMeter("Send", levels: [sendLevel], segments: 0, orientation: .horizontal)
                        .fitted(width: 260 * scale, height: 18 * scale)
                    LumenSlider("Send level", value: $sendLevel, in: 0...1.2, defaultValue: 0.5,
                                thickness: 24 * scale) { isEditing = $0 }
                        .fitted(width: 260 * scale)
                    caption("Driven by SwiftUI state", String(format: "%.1f dB", 20 * log10(max(sendLevel, 1e-6))))
                }
            }
        }
    }

    // MARK: Progress

    private var progressTab: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !progressRunning)) { context in
            let t = context.date.timeIntervalSinceReferenceDate

            VStack(spacing: 26) {
                Toggle("Running", isOn: $progressRunning)
                    .fixedSize()

                DemoFlow(alignment: .top, spacing: 32) {
                    VStack(spacing: 10) {
                        LumenProgressRing("Download", value: downloadProgress(t))
                            .frame(width: 120 * scale)
                        caption("Download", "simulated, with stalls")
                    }
                    VStack(spacing: 10) {
                        LumenProgressRing("Manual", value: manualProgress)
                            .frame(width: 120 * scale)
                            .lumenStyle(.ember)
                        caption("Manual", "glides to new values")
                    }
                    VStack(spacing: 10) {
                        LumenProgressRing("Loading")
                            .frame(width: 120 * scale)
                            .lumenStyle(.neon)
                        caption("Indeterminate", "comet")
                    }
                }

                DemoFlow(spacing: 12) {
                    LumenSlider("Manual progress", value: $manualProgress, thickness: 24 * scale) { isEditing = $0 }
                        .fitted(width: 200 * scale)
                    Button("0%") { manualProgress = 0 }
                    Button("50%") { manualProgress = 0.5 }
                    Button("100%") { manualProgress = 1 }
                }

                DemoFlow(spacing: 18) {
                    ForEach(0..<3, id: \.self) { index in
                        LumenProgressRing("Small \(index + 1)",
                                          value: downloadProgress(t + Double(index) * 1.7),
                                          showsPercentage: false)
                            .frame(width: 32 * scale)
                            .lumenStyle(gridStyles[index])
                    }
                    ForEach(0..<3, id: \.self) { index in
                        LumenProgressRing("Spinner \(index + 1)")
                            .frame(width: 32 * scale)
                            .lumenStyle(gridStyles[index])
                    }
                }
            }
        }
    }

    /// 6 s of uneven progress, then 1 s at 100%.
    private func downloadProgress(_ time: Double) -> Double {
        let phase = time.truncatingRemainder(dividingBy: 7)
        let f = min(phase / 6, 1)
        let stalls = 0.05 * sin(f * 19) * (1 - f)
        return min(max(f + stalls, 0), 1)
    }

    // MARK: Buttons

    private var buttonsTab: some View {
        VStack(spacing: 22) {
            Text(lastAction)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            DemoFlow(spacing: 18) {
                LumenButton("Upload", phase: $uploadPhase) {
                    lastAction = "Upload started"
                    uploadPhase = .loading
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                        uploadPhase = .done
                        lastAction = "Upload finished"
                    }
                }
                .frame(width: 160 * scale, height: 48 * scale)

                LumenButton("Get started", variant: .aurora) { lastAction = "Get started" }
                    .frame(width: 180 * scale, height: 60 * scale)
                    .lumenStyle(.neon)
            }

            DemoFlow(spacing: 18) {
                LumenButton("Press me", variant: .jelly) { lastAction = "Jelly pressed" }
                    .frame(width: 150 * scale, height: 52 * scale)
                    .lumenStyle(.neon)

                LumenHoldButton("Hold to delete", confirmedTitle: "Deleted") { lastAction = "Deleted" }
                    .frame(width: 190 * scale, height: 48 * scale)
            }

            DemoFlow(spacing: 24) {
                LumenIconToggle("Like", icon: .heart, isOn: $liked)
                    .frame(width: 64 * scale)
                    .lumenStyle(.ember)
                LumenIconToggle("Favorite", icon: .star, isOn: $starred)
                    .frame(width: 64 * scale)

                LumenKeycap("REC", isOn: $recording)
                    .frame(width: 72 * scale)
                    .lumenStyle(.ember)
                LumenKeycap("MUTE", isOn: $muted)
                    .frame(width: 72 * scale)
                LumenKeycap("SOLO", isOn: $soloed)
                    .frame(width: 72 * scale)
                    .lumenStyle(.neon)
            }

            caption("Toggles", "like \(liked ? "on" : "off") · star \(starred ? "on" : "off") · "
                    + "rec \(recording ? "on" : "off") · mute \(muted ? "on" : "off") · solo \(soloed ? "on" : "off")")
        }
    }

    // MARK: Curves

    private static let toneHistogram: [Float] = (0..<64).map { (i: Int) -> Float in
        let x = Double(i)
        let shadows: Double = exp(-pow((x - 22) / 10, 2)) * 0.8
        let highlights: Double = exp(-pow((x - 45) / 7, 2)) * 0.55
        return Float(shadows + highlights + 0.05)
    }

    private var curvesTab: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let beat = Int(t * 2.5)
            let velocity = 30 + (beat * 37) % 97
            let w = isCompact ? min(300 * scale, 320) : 300 * scale
            let h = 190 * scale
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: w + 10), spacing: 18)], spacing: 22) {
                    VStack(spacing: 6) {
                        LumenEasingEditor(easing: $curveEasing).fitted(width: w, height: h)
                        caption("Easing", String(format: "%.2f, %.2f, %.2f, %.2f",
                                                 curveEasing.x1, curveEasing.y1, curveEasing.x2, curveEasing.y2))
                    }
                    VStack(spacing: 6) {
                        LumenSplineEditor(points: $curveSpline).fitted(width: w, height: h)
                        caption("Spline", "\(curveSpline.count) points")
                    }
                    VStack(spacing: 6) {
                        LumenToneCurveEditor(curves: $curveTones, histogram: Self.toneHistogram).fitted(width: w, height: h)
                        caption("Tone curve", "Click R, G or B for a channel")
                    }
                    VStack(spacing: 6) {
                        LumenAutomationLane(points: $curveLane, playhead: (t / 4).truncatingRemainder(dividingBy: 1))
                            .fitted(width: w, height: h)
                        caption("Automation", "Drag a segment to bend it")
                    }
                    VStack(spacing: 6) {
                        LumenWaveshaper(drive: $curveDrive).fitted(width: w, height: h)
                        caption("Waveshaper", String(format: "Drive %.1f", curveDrive))
                    }
                    VStack(spacing: 6) {
                        LumenVelocityCurve(bend: $curveBend, hit: LumenVelocityHit(velocity: velocity, id: beat))
                            .fitted(width: w, height: h)
                        caption("Velocity", String(format: "Bend %+.2f", curveBend))
                    }
                    VStack(spacing: 6) {
                        LumenSpringEditor(stiffness: $curveStiffness, damping: $curveDamping).fitted(width: w, height: h)
                        caption("Spring", String(format: "Stiffness %.0f, damping %.2f", curveStiffness, curveDamping))
                    }
                    VStack(spacing: 6) {
                        LumenPenPath(anchors: $curveAnchors, isClosed: $curveClosed).fitted(width: w, height: h)
                        caption("Pen", curveClosed ? "Closed path" : "\(curveAnchors.count) anchors")
                    }
                }
            }
        }
    }

    // MARK: Slider shapes

    private static let scrubLevels: [Float] = (0..<400).map { i in
        let t = Double(i) / 400
        return Float(abs(sin(Double(i) * 0.37) * sin(Double(i) * 0.11 + 1)) * (0.55 + 0.45 * sin(t * 9)) * 0.9 + 0.08)
    }

    private static func clock(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }

    private var sliderShapesTab: some View {
        let w = 260 * scale
        return VStack(spacing: 20) {
            DemoFlow(spacing: 24) {
                VStack(spacing: 6) {
                    LumenLiquidSlider("Level", value: $shapeLevel)
                        .fitted(width: w, height: 48 * scale)
                    caption("Liquid", "\(Int(shapeLevel * 100)) %")
                }
                VStack(spacing: 6) {
                    LumenStringSlider("Tension", value: $shapeTension)
                        .fitted(width: w, height: 64 * scale)
                    caption("String", "\(Int(shapeTension * 100)) %")
                }
            }
            DemoFlow(spacing: 24) {
                VStack(spacing: 6) {
                    LumenRulerSlider("Rotation", value: $shapeAngle, in: -45...45, step: 0.5, defaultValue: 0,
                                     format: { String(format: "%+.1f°", $0) })
                        .fitted(width: w, height: 64 * scale)
                    caption("Ruler", "Drag or flick")
                }
                VStack(spacing: 6) {
                    LumenSteppedSlider("Quality", selection: $shapeQuality, stops: ["Off", "Low", "Mid", "High", "Max"])
                        .fitted(width: w, height: 64 * scale)
                    caption("Stepped", "Stop \(shapeQuality)")
                }
            }
            DemoFlow(spacing: 24) {
                VStack(spacing: 6) {
                    LumenScrubber("Position", value: $shapePosition, in: 0...214, waveform: Self.scrubLevels,
                                  format: { Self.clock($0) })
                        .fitted(width: w, height: 56 * scale)
                    caption("Scrubber", Self.clock(shapePosition))
                }
                VStack(spacing: 6) {
                    LumenGradientSlider("Hue", value: $shapeHue)
                        .fitted(width: w, height: 64 * scale)
                    caption("Gradient", "Hue \(Int(shapeHue * 360))°")
                }
            }
            DemoFlow(alignment: .bottom, spacing: 24) {
                VStack(spacing: 6) {
                    LumenArcSlider("Speed", value: $shapeSpeed, in: 0...200, unit: "km/h")
                        .fitted(width: 220 * scale, height: 170 * scale)
                    caption("Arc", "\(Int(shapeSpeed)) km/h")
                }
                VStack(spacing: 20) {
                    VStack(spacing: 6) {
                        LumenBipolarSlider("Pan", value: $shapePan, format: { value in
                            value == 0 ? "C" : String(format: value < 0 ? "L %.0f" : "R %.0f", abs(value) * 100)
                        })
                        .fitted(width: w, height: 64 * scale)
                        caption("Bipolar", "Catches at the centre")
                    }
                    VStack(spacing: 6) {
                        LumenBarsSlider("Volume", value: $shapeVolume)
                            .fitted(width: w, height: 64 * scale)
                        caption("Bars", "\(Int(shapeVolume * 100)) %")
                    }
                }
            }
        }
    }

    // MARK: More buttons

    private static let exportItems2 = [
        LumenMenuItem("PDF", systemImage: "doc.richtext"),
        LumenMenuItem("PNG", systemImage: "photo"),
        LumenMenuItem("Stems", systemImage: "square.stack.3d.up")
    ]

    private static let createItems: [LumenRadialItem] = [
        .init("Camera", systemImage: "camera.fill"),
        .init("Photo", systemImage: "photo"),
        .init("Voice", systemImage: "mic.fill"),
        .init("Note", systemImage: "note.text")
    ]

    private var moreButtonsTab: some View {
        VStack(spacing: 26) {
            Text(moreAction)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            DemoFlow(spacing: isCompact ? 14 : 22) {
                VStack(spacing: 8) {
                    LumenButton("Continue", variant: .magnetic) { moreAction = "Magnetic pressed" }
                        .frame(width: 170 * scale, height: 56 * scale)
                    caption("Magnetic", "Move the pointer over it")
                }
                VStack(spacing: 8) {
                    LumenButton("PLAY", variant: .neon) { moreAction = "Neon pressed" }
                        .frame(width: 170 * scale, height: 60 * scale)
                        .lumenStyle(Self.neonPink)
                    caption("Neon", "Flickers on, flares on press")
                }
                VStack(spacing: 8) {
                    LumenButton("FIRE", variant: .arcade) { moreAction = "Arcade pressed" }
                        .frame(width: 90 * scale)
                        .lumenStyle(.ember)
                    caption("Arcade", "Press and hold")
                }
            }

            DemoFlow(spacing: isCompact ? 14 : 22) {
                VStack(spacing: 8) {
                    LumenSlideToConfirm("Slide to delete", confirmedTitle: "Deleted") { moreAction = "Slid to delete" }
                        .fitted(width: 280 * scale, height: 52 * scale)
                    caption("Slide to confirm", "Let go early and it springs back")
                }
                VStack(spacing: 8) {
                    LumenSplitButton("Export", items: Self.exportItems2, style: .unfold,
                                     action: { moreAction = "Exported (default)" }) { index in
                        moreAction = "Exported as \(Self.exportItems2[index].title)"
                    }
                    .frame(height: 40 * scale)
                    caption("Split button", "Main action, or the arrow for options")
                }
            }

            DemoFlow(spacing: isCompact ? 14 : 22) {
                VStack(spacing: 8) {
                    LumenCooldownButton("Resend code", duration: 10,
                                        countdown: { "Resend in \($0) s" }) { moreAction = "Code sent" }
                        .fitted(width: 200 * scale, height: 48 * scale)
                    caption("Cooldown", "Waits 10 s after a tap")
                }
                VStack(spacing: 8) {
                    LumenDissolveButton("Delete") { moreAction = "Deleted (it comes back)" }
                        .frame(width: 160 * scale, height: 48 * scale)
                    caption("Dissolve", "Breaks into particles")
                }
            }

            DemoFlow(alignment: .bottom, spacing: isCompact ? 14 : 22) {
                VStack(spacing: 8) {
                    LumenActionButton("New", items: Self.createItems, anchor: .bottom) { index in
                        moreAction = "New \(Self.createItems[index].title.lowercased())"
                    }
                    .fitted(width: 260 * scale, height: 210 * scale)
                    caption("Action button", "Tap to open; hover for the label")
                }
                VStack(spacing: 8) {
                    LumenTransport(isPlaying: $transportPlaying, isRecording: $transportRecording,
                                   buttons: [.rewind, .play, .stop, .record, .forward]) { kind in
                        moreAction = "\(kind)"
                    }
                    .fitted(width: 260 * scale, height: 60 * scale)
                    caption("Transport", "\(transportPlaying ? "Playing" : "Stopped")\(transportRecording ? " · recording" : "")")
                }
            }
        }
    }

    /// Hot pink for the neon tube.
    private static let neonPink = LumenStyle(
        accent: SIMD4<Float>(1.00, 0.35, 0.80, 1),
        track: SIMD4<Float>(1, 1, 1, 0.10),
        body: SIMD4<Float>(0.10, 0.08, 0.12, 1)
    )

    // MARK: Segmented

    private var segmentedTab: some View {
        let ranges = ["Day", "Week", "Month"]
        let kinds = ["All", "Music", "Podcasts", "Books"]
        let modes = ["Light", "Dark"]

        return VStack(spacing: 26) {
            VStack(spacing: 10) {
                LumenSegmentedPicker("Range", selection: $timeRange, titles: ranges)
                    .fitted(width: 280 * scale, height: 40 * scale)
                HStack(spacing: 10) {
                    Button("Previous") { timeRange = (timeRange + ranges.count - 1) % ranges.count }
                    Button("Next") { timeRange = (timeRange + 1) % ranges.count }
                }
                caption("Range", ranges[timeRange])
            }

            VStack(spacing: 10) {
                LumenSegmentedPicker("Library", selection: $mediaKind, titles: kinds)
                    .fitted(width: 360 * scale, height: 44 * scale)
                    .lumenStyle(.neon)
                caption("Library", "slide across to scrub · " + kinds[mediaKind])
            }

            VStack(spacing: 10) {
                LumenSegmentedPicker("Appearance", selection: $appearance, titles: modes)
                    .frame(width: 180 * scale, height: 36 * scale)
                    .lumenStyle(.ember)
                caption("Appearance", modes[appearance])
            }
        }
    }

    // MARK: Range

    private var rangeTab: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                LumenRangeSlider("Price", lower: $priceLow, upper: $priceHigh, in: 0...500,
                                 minimumDistance: 20, defaultLower: 120, defaultUpper: 380,
                                 format: { "€\(Int($0))" }) { isEditing = $0 }
                    .fitted(width: 320 * scale, height: 56 * scale)
                caption("Price", "€\(Int(priceLow)) – €\(Int(priceHigh)) · drag the fill to move both")
            }

            VStack(spacing: 8) {
                LumenRangeSlider("Opening hours", lower: $hoursFrom, upper: $hoursTo, in: 0...24, steps: 25,
                                 minimumDistance: 1, format: { String(format: "%02d:00", Int($0)) }) { isEditing = $0 }
                    .fitted(width: 320 * scale, height: 56 * scale)
                    .lumenStyle(.ember)
                caption("Opening hours", "hourly steps, at least 1 h apart")
            }

            VStack(spacing: 8) {
                LumenRangeSlider("Band", lower: $bandLow, upper: $bandHigh, showsValueLabels: false,
                                 onEditingChanged: { isEditing = $0 })
                    .fitted(width: 320 * scale, height: 32 * scale)
                    .lumenStyle(.neon)
                caption("Band", String(format: "%.2f – %.2f · thumbs start stacked: drag left or right to split", bandLow, bandHigh))
            }
        }
    }

    // MARK: Color

    private var pickedStyle: LumenStyle {
        let c = pickedColor.rgba
        return LumenStyle(accent: c, track: SIMD4<Float>(c.x, c.y, c.z, 0.14), body: LumenStyle.default.body)
    }

    private var pickedHex: String {
        let c = pickedColor.rgb
        return String(format: "#%02X%02X%02X", Int((c.x * 255).rounded()), Int((c.y * 255).rounded()), Int((c.z * 255).rounded()))
    }

    private var colorTab: some View {
        DemoFlow(alignment: .center, spacing: 36) {
            VStack(spacing: 10) {
                LumenColorWheel("Accent", selection: $pickedColor,
                                defaultSelection: LumenHSB(hue: 0.08, saturation: 0.78, brightness: 1)) { isEditing = $0 }
                    .fitted(width: 240 * scale)
                caption("Accent", pickedHex + String(format: " · H %.0f° S %.0f%% B %.0f%%",
                                                       pickedColor.hue * 360,
                                                       pickedColor.saturation * 100,
                                                       pickedColor.brightness * 100))
            }

            VStack(spacing: 18) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(pickedColor.color)
                    .frame(width: 120 * scale, height: 44 * scale)
                LumenKnob("Preview knob", value: $previewKnob)
                    .frame(width: 80 * scale, height: 80 * scale)
                LumenSlider("Preview slider", value: $previewSlider, thickness: 28 * scale)
                    .frame(width: 160 * scale)
                HStack(spacing: 16) {
                    LumenToggle("Preview toggle", isOn: $previewToggle)
                        .frame(width: 56 * scale)
                    LumenProgressRing("Preview ring", value: previewSlider, showsPercentage: false)
                        .frame(width: 40 * scale)
                }
                caption("Live preview", "controls restyled with the picked accent")
            }
            .lumenStyle(pickedStyle)
        }
    }

    // MARK: Liquid

    private var liquidTab: some View {
        let cells = [0.2, 0.55, 0.9]

        return VStack(spacing: 24) {
            DemoFlow(alignment: .bottom, spacing: 36) {
                VStack(spacing: 8) {
                    LumenLiquidGauge("Tank", value: tankLevel, respondsToTilt: tiltOn)
                        .frame(width: 90 * scale, height: 190 * scale)
                    caption("Tank", "capsule · slider below")
                }
                VStack(spacing: 8) {
                    LumenLiquidGauge("Orb", value: orbLevel, shape: .circle, respondsToTilt: tiltOn)
                        .frame(width: 170 * scale, height: 170 * scale)
                        .lumenStyle(.neon)
                    caption("Orb", "circle · buttons below")
                }
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        ForEach(cells.indices, id: \.self) { index in
                            LumenLiquidGauge("Cell \(index + 1)", value: cells[index], showsPercentage: false)
                                .frame(width: 30 * scale, height: 80 * scale)
                                .lumenStyle(gridStyles[index])
                        }
                    }
                    caption("Cells", "no text")
                }
            }

            LumenSlider("Tank level", value: $tankLevel, thickness: 26 * scale) { isEditing = $0 }
                .fitted(width: 260 * scale)

            DemoFlow(spacing: 12) {
                Button("10%") { orbLevel = 0.1 }
                Button("50%") { orbLevel = 0.5 }
                Button("90%") { orbLevel = 0.9 }
                Toggle("Tilt with device", isOn: $tiltOn)
                    .fixedSize()
            }
        }
    }

    // MARK: Radial

    private var radialTab: some View {
        VStack(spacing: 18) {
            Text(radialPick)
                .font(.caption)
                .foregroundStyle(.secondary)

            DemoFlow(spacing: 30) {
                VStack(spacing: 6) {
                    LumenRadialMenu("Actions", items: radialItems) { index in
                        radialPick = "Picked \(radialItems[index].title)"
                    }
                    .fitted(width: 260 * scale, height: 260 * scale)
                    caption("Full circle", "hold and slide, or tap then tap")
                }

                VStack(spacing: 6) {
                    LumenRadialMenu("Attach", items: fanItems, startAngle: .pi, sweep: -.pi) { index in
                        radialPick = "Attached \(fanItems[index].title)"
                    }
                    .fitted(width: 220 * scale, height: 220 * scale)
                    .lumenStyle(.neon)
                    caption("Fan", "half circle above the button")
                }
            }
        }
    }

    // MARK: Tab bar

    private var tabBarTab: some View {
        DemoFlow(alignment: .center, spacing: 32) {
            VStack(spacing: 0) {
                Spacer()
                Image(systemName: appTabs[appTab].systemImage)
                    .font(.system(size: 44 * scale))
                    .foregroundStyle(.secondary)
                Text(appTabs[appTab].title)
                    .font(.title3.weight(.semibold))
                    .padding(.top, 8)
                Spacer()
                LumenTabBar(selection: $appTab, items: appTabs)
                    .frame(height: 96 * scale)
                    .lumenStyle(Self.violetTabs)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
            }
            .fitted(width: 320 * scale, height: 420 * scale)
            .background(RoundedRectangle(cornerRadius: 28).fill(Color(white: lightMode ? 0.99 : 0.11)))

            VStack(spacing: 12) {
                LumenTabBar("Mode", selection: $modeTab, items: modeTabs, showsTitles: false)
                    .fitted(width: 200 * scale, height: 72 * scale)
                    .lumenStyle(Self.coralTabs)
                caption("Icons only", modeTabs[modeTab].title)
                HStack(spacing: 10) {
                    Button("Previous") { modeTab = (modeTab + modeTabs.count - 1) % modeTabs.count }
                    Button("Next") { modeTab = (modeTab + 1) % modeTabs.count }
                }
            }
        }
    }

    // MARK: Text field

    private var emailIsInvalid: Bool { !email.isEmpty && !email.contains("@") }

    private var textFieldTab: some View {
        VStack(spacing: 16) {
            LumenTextField("Email", text: $email, isInvalid: emailIsInvalid) {
                passwordFocused = true
            }
            .fitted(width: 320 * scale, height: max(60 * scale, 40))

            LumenTextField("Password", text: $password, isSecure: true, isFocused: $passwordFocused) {
                submitted = emailIsInvalid || email.isEmpty ? "Check the email" : "Signed in as \(email)"
            }
            .fitted(width: 320 * scale, height: max(60 * scale, 40))

            LumenTextField("Nickname", text: $nickname)
                .fitted(width: 320 * scale, height: max(60 * scale, 40))
                .lumenStyle(Self.violetTabs)

            LumenTextField("Search", text: $search)
                .fitted(width: 320 * scale, height: 44)

            caption("Return in password", submitted)
        }
    }

    // MARK: Stepper

    private var stepperTab: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                LumenStepper("Quantity", value: $quantity, in: 1...99)
                    .frame(width: 128 * scale, height: 40 * scale)
                caption("Quantity, 1 to 99", "\(Int(quantity))")
            }

            VStack(spacing: 8) {
                LumenStepper("Tempo", value: $tempo, in: 40...240, step: 0.5,
                             format: { String(format: "%.1f", $0) })
                .frame(width: 150 * scale, height: 40 * scale)
                .lumenStyle(.neon)
                caption("Tempo, hold to run", String(format: "%.1f BPM", tempo))
            }

            VStack(spacing: 8) {
                LumenStepper("Voices", value: $voices, in: 1...8)
                    .frame(width: 128 * scale, height: 40 * scale)
                    .lumenStyle(.ember)
                caption("Starts at the maximum", "\(Int(voices)) voices")
            }
        }
    }

    // MARK: Menus

    private static let actionItems = [
        LumenMenuItem("Duplicate", systemImage: "plus.square.on.square"),
        LumenMenuItem("Rename", systemImage: "pencil"),
        LumenMenuItem("Move to…", systemImage: "folder"),
        LumenMenuItem("Share", systemImage: "square.and.arrow.up"),
        LumenMenuItem("Delete", systemImage: "trash", isDestructive: true),
    ]
    private static let sortItems = ["Name", "Date added", "Size", "Kind", "Rating"].map { LumenMenuItem($0) }
    private static let presetItems = ["Clean", "Crunch", "Lead", "Ambient", "Bass"].map { LumenMenuItem($0) }
    private static let exportItems = [
        LumenMenuItem("PNG image", systemImage: "photo"),
        LumenMenuItem("PDF document", systemImage: "doc.richtext"),
        LumenMenuItem("SVG drawing", systemImage: "scribble"),
        LumenMenuItem("Copy link", systemImage: "link"),
        LumenMenuItem("Print…", systemImage: "printer", isEnabled: false),
    ]
    private static let channelItems = (1...16).map { LumenMenuItem("MIDI channel \($0)") }

    private var menusTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                LumenMenu("Options", items: Self.actionItems, style: .liquid) {
                    menuAction = Self.actionItems[$0].title
                }
                .frame(height: 34)
                caption("Liquid drop", menuAction)
            }
            HStack(spacing: 14) {
                LumenPicker("Sort by", selection: $sortIndex, items: Self.sortItems, style: .spotlight)
                    .frame(height: 34)
                caption("Spotlight", Self.sortItems[sortIndex].title)
            }
            HStack(spacing: 14) {
                LumenPicker("Preset", selection: $presetIndex, items: Self.presetItems, style: .fan)
                    .frame(height: 34)
                    .lumenStyle(Self.coralTabs)
                caption("Fan of cards", Self.presetItems[presetIndex].title)
            }
            HStack(spacing: 14) {
                LumenMenu("Export", items: Self.exportItems, style: .unfold) {
                    menuAction = Self.exportItems[$0].title
                }
                .frame(height: 34)
                caption("Paper unfold", menuAction)
            }
            HStack(spacing: 14) {
                LumenPicker("Channel", selection: $channelIndex, items: Self.channelItems, style: .drum)
                    .frame(height: 34)
                    .lumenStyle(.neon)
                caption("Drum picker", Self.channelItems[channelIndex].title)
            }
        }
        .frame(maxWidth: 420, alignment: .leading)
    }

    // MARK: Tooltips and toasts

    private var feedbackTab: some View {
        VStack(spacing: 30) {
            VStack(spacing: 10) {
                DemoFlow(spacing: 28) {
                    LumenKnob("Drive", value: $drive, defaultValue: 0.5)
                        .frame(width: 72 * scale, height: 72 * scale)
                        .lumenTooltip("Drive adds harmonics")
                    LumenStompButton("Bypass", isOn: $bypass)
                        .frame(width: 64 * scale)
                        .lumenTooltip("Bypass the whole chain")
                    LumenButton("Export", variant: .ripple) {}
                        .frame(width: 120 * scale, height: 44 * scale)
                        .lumenTooltip("Export the preset as a file")
                }
                Text("Rest the pointer on a control, or long-press it")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                DemoFlow(spacing: 12) {
                    LumenButton("Info", variant: .ripple) {
                        toast = LumenToast("Syncing presets in the background")
                    }
                    .frame(width: 110 * scale, height: 44 * scale)
                    LumenButton("Success", variant: .ripple) {
                        toast = LumenToast("Preset saved", kind: .success)
                    }
                    .frame(width: 110 * scale, height: 44 * scale)
                    .lumenStyle(Self.successButton)
                }
                DemoFlow(spacing: 12) {
                    LumenButton("Warning", variant: .ripple) {
                        toast = LumenToast("Input is clipping", kind: .warning)
                    }
                    .frame(width: 110 * scale, height: 44 * scale)
                    .lumenStyle(.ember)
                    LumenButton("Error", variant: .ripple) {
                        toast = LumenToast("Could not open the file", kind: .error, duration: 0)
                    }
                    .frame(width: 110 * scale, height: 44 * scale)
                    .lumenStyle(Self.errorButton)
                }
                Text("The error toast stays until you tap it; hovering pauses the others")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .lumenToast($toast)
    }

    private static let successButton = LumenStyle.default.accent(Color(red: 0.3, green: 0.85, blue: 0.52))
    private static let errorButton = LumenStyle.default.accent(Color(red: 1, green: 0.27, blue: 0.23))

    // MARK: List rows

    private struct Message: Identifiable, Equatable {
        let id = UUID()
        let title: String
        let detail: String
    }

    private static let inboxSeed = [
        Message(title: "Mix notes", detail: "Bass a little louder in the chorus"),
        Message(title: "Session invite", detail: "Tomorrow, 10:00"),
        Message(title: "Plugin update", detail: "Version 2.3 is ready"),
        Message(title: "Feedback", detail: "The new reverb sounds great"),
    ]

    private func listSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 16)
            content()
        }
    }

    private var listTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                caption("Last action", listMessage)
                    .frame(maxWidth: .infinity)

                listSection("Settings") {
                    VStack(spacing: 0) {
                        LumenListRow("Airplane mode", systemImage: "airplane", iconColor: .orange,
                                     accessory: .toggle($airplane), position: .first,
                                         height: 48 * scale)
                        LumenListRow("Wi-Fi", systemImage: "wifi", accessory: .value(airplane ? "Off" : "Home"),
                                     position: .middle,
                                         height: 48 * scale) { listMessage = "Wi-Fi" }
                        LumenListRow("Bluetooth", systemImage: "dot.radiowaves.left.and.right",
                                     accessory: .value("On"), position: .middle,
                                         height: 48 * scale) { listMessage = "Bluetooth" }
                        LumenListRow("Notifications", systemImage: "bell.badge.fill", iconColor: .red,
                                     accessory: .badge(3), position: .last,
                                         height: 48 * scale) { listMessage = "Notifications" }
                    }
                }

                listSection("Preset") {
                    VStack(spacing: 0) {
                        ForEach(Self.presetItems.indices, id: \.self) { index in
                            LumenListRow(Self.presetItems[index].title,
                                         accessory: .checkmark(presetRow == index),
                                         position: .of(index: index, count: Self.presetItems.count),
                                         isSelected: presetRow == index,
                                         height: 48 * scale) {
                                presetRow = index
                                listMessage = "Preset: \(Self.presetItems[index].title)"
                            }
                        }
                    }
                }

                listSection("Inbox, swipe left") {
                    VStack(spacing: 0) {
                        ForEach(inbox) { message in
                            LumenListRow(message.title, subtitle: message.detail, systemImage: "envelope.fill",
                                         iconColor: .indigo, accessory: .chevron, actions: [
                                LumenRowAction("Delete", systemImage: "trash", isDestructive: true) {
                                    withAnimation { inbox.removeAll { $0 == message } }
                                    listMessage = "Deleted \(message.title)"
                                },
                                LumenRowAction("Archive", systemImage: "archivebox", color: .purple) {
                                    listMessage = "Archived \(message.title)"
                                },
                            ],
                                         height: 60 * scale) { listMessage = "Opened \(message.title)" }
                        }
                    }
                    if inbox.count < Self.inboxSeed.count {
                        Button("Refill inbox") { withAnimation { inbox = Self.inboxSeed } }
                            .padding(.leading, 16)
                    }
                }
            }
            .frame(maxWidth: 440 * max(scale, 1))
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Instruments

    private static let seedPattern: [[LumenStep]] = [
        "1000100010001010", "0000100000001000", "1010101010111010", "0010000100100001",
    ].map { row in row.enumerated().map { index, c in LumenStep(c == "1", velocity: index % 4 == 0 ? 1 : 0.6) } }

    private static func noteName(_ note: Int) -> String {
        let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
        return names[note % 12] + "\(note / 12 - 1)"
    }

    private var instrumentsTab: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let _ = signal.update(time: t)
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 6) {
                        LumenPiano(lowestNote: 48, keyCount: 25, scale: [0, 2, 4, 5, 7, 9, 11], root: 0,
                                   onNoteOn: { note, velocity in
                                       pianoNote = "\(Self.noteName(note)), velocity \(Int(velocity * 127))"
                                   })
                            .fitted(width: 420 * scale, height: 130 * scale)
                        caption("Piano, C major marked", pianoNote)
                    }

                    VStack(spacing: 6) {
                        LumenEQ(bands: $eqBands, source: signal.spectrum)
                            .fitted(width: 420 * scale, height: 190 * scale)
                        caption("Parametric EQ", "Drag nodes · scroll or pinch for Q · double-tap resets gain")
                    }

                    VStack(spacing: 6) {
                        Toggle("Play", isOn: $sequencerPlaying)
                            .fixedSize()
                        LumenSequencer(pattern: $beatPattern, rows: ["Kick", "Snare", "Hat", "Perc"],
                                       playhead: sequencerPlaying ? (t * 8).truncatingRemainder(dividingBy: 16) : nil)
                            .fitted(width: 420 * scale, height: 150 * scale)
                        caption("Step sequencer, 120 BPM", "Tap · drag to paint · drag up or down on a step for velocity")
                    }

                    VStack(spacing: 6) {
                        LumenFretboard(scale: [9, 0, 2, 4, 7], root: 9, playing: strum) { string, fret, note in
                            fretNote = "\(Self.noteName(note)), string \(string + 1), fret \(fret)"
                        }
                        .fitted(width: 460 * scale, height: 140 * scale)
                        HStack(spacing: 12) {
                            Button("Strum Am") {
                                strum = [45, 52, 57, 60, 64]
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { strum = [] }
                            }
                            caption("Fretboard, A minor pentatonic", fretNote)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Analysis

    private static let padTitles = ["Kick", "Snare", "Clap", "Hat", "Tom 1", "Tom 2", "Rim", "Open",
                                    "Bass", "Chord", "Stab", "", "Vox", "FX", "Loop A", "Loop B"]

    /// Decaying plucks, 3 s at 48 kHz.
    private static let waveSamples: [Float] = {
        let rate = 48_000.0
        let notes: [(start: Double, freq: Double)] = [(0, 110), (0.5, 146.8), (0.75, 164.8), (1.0, 220),
                                                      (1.5, 196), (2.0, 130.8), (2.5, 98)]
        return (0..<144_000).map { i in
            let t = Double(i) / rate
            var s = 0.0
            for note in notes where t >= note.start {
                let age = t - note.start
                s += (sin(2 * .pi * note.freq * age) + 0.35 * sin(4 * .pi * note.freq * age)) * exp(-age * 5)
            }
            return Float(s * 0.45)
        }
    }()

    /// A string being tuned: each one starts up to 30 cents off and settles,
    /// then the signal drops for a moment before the next string.
    private func tunerFrequency(_ t: Double) -> Double? {
        guard tunerRunning else { return nil }
        let segment = 4.0
        let index = Int(t / segment) % LumenTuner.guitar.count
        let local = t.truncatingRemainder(dividingBy: segment)
        guard local < 3.4 else { return nil }
        let start = [28.0, -22, 17, -30, 12, -18][index]
        let cents = start * exp(-local * 1.4) + sin(t * 9) * 0.6
        let midi = Double(LumenTuner.guitar[index]) + cents / 100
        return 440 * pow(2, (midi - 69) / 12)
    }

    private func wavePlayhead(_ t: Double) -> Int {
        let rate = 48_000.0
        let origin = waveSeek ?? (0, 0)
        var position = Double(origin.sample) + (t - origin.time) * rate
        if waveLooping, let loop = waveSelection, loop.count > 1, position >= Double(loop.lowerBound) {
            position = Double(loop.lowerBound) + (position - Double(loop.lowerBound)).truncatingRemainder(dividingBy: Double(loop.count))
        } else {
            position = position.truncatingRemainder(dividingBy: Double(Self.waveSamples.count))
        }
        return Int(position)
    }

    private var analysisTab: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let _ = stereo.update(time: t)
            let step = Int(t * 8)
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 6) {
                        Toggle("Signal", isOn: $tunerRunning)
                            .fixedSize()
                        LumenTuner(frequency: tunerFrequency(t), targets: LumenTuner.guitar)
                            .fitted(width: 360 * scale, height: 160 * scale)
                        caption("Strobe tuner, guitar strings", "Stripes drift left when flat, right when sharp, and stop in tune")
                    }

                    VStack(spacing: 6) {
                        Toggle("Pattern", isOn: $padsDemo)
                            .fixedSize()
                        LumenPadGrid(columns: 4, rows: 4, titles: Self.padTitles, empty: [11], playing: [14],
                                     flash: padsDemo ? LumenPadFlash(pad: [0, 3, 1, 3, 0, 3, 1, 7][step % 8],
                                                                     velocity: step % 2 == 0 ? 1 : 0.6, id: step) : nil,
                                     onPadDown: { pad, velocity in
                                         padNote = "\(Self.padTitles[pad].isEmpty ? "Empty" : Self.padTitles[pad]), velocity \(Int(velocity * 127))"
                                     })
                            .fitted(width: 280 * scale, height: 280 * scale)
                        caption("Pad grid", padNote)
                    }

                    VStack(spacing: 6) {
                        Toggle("Loop selection", isOn: $waveLooping)
                            .fixedSize()
                        LumenWaveformEditor(samples: Self.waveSamples, selection: $waveSelection, isLooping: waveLooping,
                                            playhead: wavePlayhead(t)) { sample in
                            waveSeek = (sample, t)
                        }
                        .fitted(width: 460 * scale, height: 150 * scale)
                        caption("Waveform editor", "Drag to select · drag the handles · click to seek · pinch or wheel to zoom")
                    }

                    VStack(spacing: 6) {
                        LumenVectorscope(source: stereo.source)
                            .fitted(width: 240 * scale, height: 260 * scale)
                        caption("Vectorscope", "Width breathes; every 12 s the right channel flips phase")
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Stress

    private var renderStatsText: String {
        guard let s = renderStats, s.framesPerSecond > 0 else { return "Render stats: waiting for frames" }
        return String(format: "Lumen %.0f frames/s · %.0f views/frame · CPU %.2f ms · GPU %.2f ms (max %.2f)%@",
                      s.framesPerSecond, s.viewsPerFrame, s.cpuMilliseconds,
                      s.gpuMilliseconds, s.maxGPUMilliseconds,
                      s.missedDrawables > 0 ? " · \(s.missedDrawables) missed" : "")
    }

    private func startRenderStats() {
        let stats = $renderStats
        LumenDiagnostics.onStatistics = { stats.wrappedValue = $0 }
        LumenDiagnostics.isEnabled = true
    }

    private func stopRenderStats() {
        LumenDiagnostics.isEnabled = false
        LumenDiagnostics.onStatistics = nil
        renderStats = nil
    }

    private var stressTab: some View {
        stressContent
            .onAppear { startRenderStats() }
            .onDisappear { stopRenderStats() }
    }

    private var stressContent: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !animateStress)) { context in
            let t: Double? = animateStress ? context.date.timeIntervalSinceReferenceDate : nil
            let rate = animateStress ? frameMeter.tick(context.date) : 0
            let _ = t.map { signal.update(time: $0) }

            VStack(spacing: 14) {
                HStack(spacing: 16) {
                    Toggle("Animate all", isOn: $animateStress)
                        .fixedSize()
                    Text(animateStress ? "\(Int(rate.rounded())) fps" : "Paused")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 60, alignment: .leading)
                }
                .frame(width: 314, alignment: .leading)

                Text(renderStatsText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 314, alignment: .leading)

                LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 10), count: 6),
                          spacing: 10) {
                    ForEach(gridValues.indices, id: \.self) { index in
                        LumenKnob("Knob \(index + 1)",
                                  value: animated($gridValues[index], wave(t, index, speed: 1.3)),
                                  defaultValue: 0.5)
                            .frame(width: 44, height: 44)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }

                HStack(spacing: 4) {
                    ForEach(gridFaders.indices, id: \.self) { index in
                        LumenSlider("Grid fader \(index + 1)",
                                    value: animated($gridFaders[index], wave(t, index, speed: 2.1)),
                                    defaultValue: 0.5, axis: .vertical, thickness: 22)
                            .frame(height: 90)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }

                VStack(spacing: 4) {
                    ForEach(gridSliders.indices, id: \.self) { index in
                        LumenSlider("Grid slider \(index + 1)",
                                    value: animated($gridSliders[index], wave(t, index * 3, speed: 0.9)),
                                    defaultValue: 0.5,
                                    steps: index.isMultiple(of: 2) ? nil : 9, thickness: 24)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }
                .frame(width: 314)

                LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 10), count: 6),
                          spacing: 8) {
                    ForEach(gridToggles.indices, id: \.self) { index in
                        LumenToggle("Grid toggle \(index + 1)",
                                    isOn: animated($gridToggles[index], wave(t, index, speed: 1.7)))
                            .frame(width: 44)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                    ForEach(gridStomps.indices, id: \.self) { index in
                        LumenStompButton("Grid stomp \(index + 1)",
                                         isOn: animated($gridStomps[index], wave(t, index * 2, speed: 2.5)))
                            .frame(width: 44)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }

                DemoFlow(spacing: 12) {
                    ForEach(gridPadX.indices, id: \.self) { index in
                        LumenXYPad("Grid pad \(index + 1)",
                                   x: animated($gridPadX[index], wave(t, index * 5, speed: 1.1)),
                                   y: animated($gridPadY[index], wave(t, index * 5 + 7, speed: 1.6)),
                                   gridDivisions: 3)
                            .frame(width: 80, height: 80)
                            .lumenStyle(gridStyles[(index + 1) % gridStyles.count])
                    }
                    ForEach(gridWheels.indices, id: \.self) { index in
                        LumenWheel("Grid wheel \(index + 1)",
                                   value: animated($gridWheels[index], wave(t, index * 4, speed: 1.9).map { $0 * 2 - 1 }),
                                   mode: .pitchBend)
                            .frame(height: 80)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }

                DemoFlow(spacing: 14) {
                    ForEach(gridEnvelopes.indices, id: \.self) { index in
                        LumenEnvelopeEditor("Grid envelope \(index + 1)", envelope: $gridEnvelopes[index],
                                            playhead: t.flatMap { notePlayhead(gridEnvelopes[index], time: $0 + Double(index) * 0.7) })
                            .frame(width: 150, height: 64)
                            .lumenStyle(gridStyles[(index + 2) % gridStyles.count])
                    }
                }

                DemoFlow(spacing: 14) {
                    LumenScope("Grid spectrum", source: signal.spectrum, bandCount: 32, isLive: animateStress)
                        .frame(width: 120, height: 60)
                        .lumenStyle(.neon)
                    LumenScope("Grid scope", source: signal.waveform, mode: .waveform, isLive: animateStress)
                        .frame(width: 120, height: 60)
                        .lumenStyle(.ember)
                    LumenMeter("Grid meter", source: signal.stereoMeters, segments: 12, isLive: animateStress)
                        .frame(width: 20, height: 60)
                    LumenMeter("Grid bus", source: signal.busMeters, segments: 0, isLive: animateStress)
                        .frame(width: 40, height: 60)
                        .lumenStyle(.neon)
                }

                DemoFlow(spacing: 12) {
                    ForEach(0..<2, id: \.self) { index in
                        LumenProgressRing("Grid ring \(index + 1)",
                                          value: wave(t, index * 6, speed: 0.8) ?? 0.4 + 0.3 * Double(index))
                            .frame(width: 40)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                    ForEach(gridKeys.indices, id: \.self) { index in
                        LumenKeycap("K\(index + 1)", isOn: animated($gridKeys[index], wave(t, index * 9, speed: 0.6)))
                            .frame(width: 44)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                    ForEach(gridIcons.indices, id: \.self) { index in
                        LumenIconToggle("Grid icon \(index + 1)", icon: index == 0 ? .heart : .star,
                                        isOn: animated($gridIcons[index], wave(t, index * 11, speed: 0.7)))
                            .frame(width: 44)
                            .lumenStyle(gridStyles[(index + 1) % gridStyles.count])
                    }
                    LumenButton("Go", variant: .aurora) {}
                        .frame(width: 70, height: 44)
                    ForEach(0..<2, id: \.self) { index in
                        LumenProgressRing("Grid spinner \(index + 1)")
                            .frame(width: 40)
                            .lumenStyle(gridStyles[(index + 1) % gridStyles.count])
                    }
                }

                DemoFlow(spacing: 12) {
                    ForEach(gridSegments.indices, id: \.self) { index in
                        LumenSegmentedPicker("Grid picker \(index + 1)",
                                             selection: animatedIndex($gridSegments[index], wave(t, index * 13, speed: 0.5), count: 3),
                                             titles: ["A", "B", "C"])
                            .frame(width: 150, height: 30)
                            .lumenStyle(gridStyles[(index + 2) % gridStyles.count])
                    }
                }

                DemoFlow(spacing: 12) {
                    ForEach(gridRangeLow.indices, id: \.self) { index in
                        LumenRangeSlider("Grid range \(index + 1)",
                                         lower: animated($gridRangeLow[index], wave(t, index * 7, speed: 0.9).map { $0 * 0.45 }),
                                         upper: animated($gridRangeHigh[index], wave(t, index * 7 + 5, speed: 0.7).map { 0.55 + $0 * 0.45 }),
                                         showsValueLabels: false)
                            .frame(width: 150, height: 26)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }

                LumenColorWheel("Grid color",
                                selection: t.map { time in
                                    Binding.constant(LumenHSB(hue: wave(time, 0, speed: 0.2) ?? 0,
                                                              saturation: 0.75, brightness: 1))
                                } ?? $gridColor)
                    .frame(width: 90)

                DemoFlow(spacing: 12) {
                    ForEach(0..<2, id: \.self) { index in
                        LumenLiquidGauge("Grid gauge \(index + 1)",
                                         value: wave(t, index * 8, speed: 0.6) ?? 0.5,
                                         shape: index == 0 ? .capsule : .circle,
                                         showsPercentage: false)
                            .frame(width: index == 0 ? 34 : 64, height: 64)
                            .lumenStyle(gridStyles[(index + 1) % gridStyles.count])
                    }
                }

                LumenTabBar("Grid tabs",
                            selection: animatedIndex($gridTab, wave(t, 3, speed: 0.4), count: 4),
                            items: Array(appTabs.prefix(4)), showsTitles: false)
                    .frame(width: 220, height: 64)
                    .lumenStyle(.ember)

                Text("24 knobs · 16 sliders · 12 toggles · 6 stomps · 2 pads · 4 wheels · 2 envelopes · 2 scopes · 2 meters · 4 rings · 5 buttons · 2 pickers · 2 ranges · 1 color wheel · 2 gauges · 1 tab bar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: animateStress) { _, _ in frameMeter.reset() }
    }

    /// 0...1 wave for control `index` at time `t`, or nil when not animating.
    private func wave(_ t: Double?, _ index: Int, speed: Double) -> Double? {
        guard let t else { return nil }
        return 0.5 + 0.5 * sin(t * speed * 2 + Double(index) * 0.45)
    }

    private func animated(_ binding: Binding<Double>, _ value: Double?) -> Binding<Double> {
        guard let value else { return binding }
        return .constant(value)
    }

    private func animatedIndex(_ binding: Binding<Int>, _ value: Double?, count: Int) -> Binding<Int> {
        guard let value else { return binding }
        return .constant(min(Int(value * Double(count)), count - 1))
    }

    private func animated(_ binding: Binding<Bool>, _ value: Double?) -> Binding<Bool> {
        guard let value else { return binding }
        return .constant(value > 0.5)
    }

    // MARK: Helpers

    private func caption(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospacedDigit())
                .multilineTextAlignment(.center)
        }
    }
}

/// Smoothed rate of SwiftUI timeline updates while the stress test animates.
final class FrameRateMeter {
    private var last: Date?
    private var smoothed: Double = 0

    func tick(_ date: Date) -> Double {
        defer { last = date }
        guard let last else { return smoothed }
        let dt = date.timeIntervalSince(last)
        guard dt > 0 else { return smoothed }
        smoothed = smoothed == 0 ? 1 / dt : smoothed * 0.9 + (1 / dt) * 0.1
        return smoothed
    }

    func reset() {
        last = nil
        smoothed = 0
    }
}

#Preview {
    ContentView()
}
