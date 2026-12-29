import LumenUI
import UIKit

/// Four channel strips whose meters are fed from a background queue: the
/// signal generator scales each block by the fader gain and pushes it, and
/// stops when the screen goes away.
@MainActor
final class MixerViewController: UIViewController {
    private let gains = Gains()
    private let audios = (0..<4).map { _ in StripAudio() }
    private var strips: [ChannelStrip] = []
    private var generator: SignalGenerator?
    private var reduceMotion: ReduceMotionFollower?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Mixer"
        view.backgroundColor = .systemBackground

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 20
        stack.alignment = .top
        stack.translatesAutoresizingMaskIntoConstraints = false
        for index in 0..<4 {
            let strip = ChannelStrip(index: index, gains: gains, audio: audios[index])
            strips.append(strip)
            stack.addArrangedSubview(strip)
        }
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
        ])

        reduceMotion = ReduceMotionFollower(root: view)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if generator == nil {
            let audios = self.audios
            let gains = self.gains
            generator = SignalGenerator { left, right in
                for (index, audio) in audios.enumerated() {
                    audio.render(channel: index % 2 == 0 ? left : right, gain: gains.effectiveGain(index))
                }
            }
        }
        generator?.start()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        generator?.stop()
    }
}

/// Fader and mute state of the four strips, safe to read from any thread.
final class Gains: @unchecked Sendable {
    private let lock = NSLock()
    private var faders: [Float] = [0.8, 0.8, 0.8, 0.8]
    private var muted: [Bool] = [false, false, false, false]

    func setFader(_ index: Int, _ value: Float) {
        lock.lock()
        faders[index] = value
        lock.unlock()
    }

    func setMuted(_ index: Int, _ isMuted: Bool) {
        lock.lock()
        muted[index] = isMuted
        lock.unlock()
    }

    func effectiveGain(_ index: Int) -> Float {
        lock.lock()
        defer { lock.unlock() }
        return muted[index] ? 0 : faders[index]
    }
}

/// One channel: a vertical slider, a meter and a mute switch.
private final class ChannelStrip: UIView {
    init(index: Int, gains: Gains, audio: StripAudio) {
        super.init(frame: .zero)

        let slider = LumenSliderView()
        slider.axis = .vertical
        slider.range = 0...1
        slider.value = 0.8
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 44).isActive = true
        slider.heightAnchor.constraint(equalToConstant: 220).isActive = true
        slider.onValueChange = { value in
            gains.setFader(index, Float(value))
        }

        let meter = LumenMeterView()
        meter.source = audio.source
        meter.translatesAutoresizingMaskIntoConstraints = false
        meter.widthAnchor.constraint(equalToConstant: 24).isActive = true
        meter.heightAnchor.constraint(equalToConstant: 220).isActive = true

        let mute = LumenSwitchView()
        mute.label = "Mute"
        mute.isOn = false
        mute.translatesAutoresizingMaskIntoConstraints = false
        mute.widthAnchor.constraint(equalToConstant: 56).isActive = true
        mute.heightAnchor.constraint(equalToConstant: 32).isActive = true
        mute.onChange = { isOn in
            gains.setMuted(index, isOn)
        }

        let top = UIStackView(arrangedSubviews: [slider, meter])
        top.axis = .horizontal
        top.spacing = 8
        top.alignment = .top
        top.translatesAutoresizingMaskIntoConstraints = false

        let column = UIStackView(arrangedSubviews: [top, mute])
        column.axis = .vertical
        column.spacing = 12
        column.alignment = .center
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// The part of a strip the signal queue touches: its meter source and the
/// buffer it scales each block into. Allocated once, freed with the strip.
private final class StripAudio: @unchecked Sendable {
    let source = LumenMeterSource()
    private let buffer = UnsafeMutablePointer<Float>.allocate(capacity: 512)
    private let channels = UnsafeMutablePointer<UnsafeMutablePointer<Float>>.allocate(capacity: 1)

    init() {
        buffer.initialize(repeating: 0, count: 512)
        channels[0] = buffer
    }

    deinit {
        channels.deallocate()
        buffer.deallocate()
    }

    /// Runs on the generator's queue: no views, only the buffer and the source.
    func render(channel: UnsafeBufferPointer<Float>, gain: Float) {
        let count = min(512, channel.count)
        for i in 0..<count {
            buffer[i] = channel[i] * gain
        }
        _ = source.push(channelData: channels, channelCount: 1, frameCount: count)
    }
}