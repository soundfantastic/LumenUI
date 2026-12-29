import LumenUI
import UIKit

/// Three knobs whose `onValueChange` closures report the last change. Setting
/// `value` in code (Reset) does not call those closures.
@MainActor
final class KnobsViewController: UIViewController {
    private let gain = LumenKnobView()
    private let pan = LumenKnobView()
    private let filter = LumenKnobView()
    private let status = UILabel()
    private var reduceMotion: ReduceMotionFollower?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Knobs"
        view.backgroundColor = .systemBackground

        gain.range = 0...1
        gain.value = 0.5
        gain.defaultValue = 0.5
        gain.label = "Gain"
        gain.onValueChange = { [weak self] value in
            self?.status.text = "Gain: \(String(format: "%g", value))"
        }

        pan.range = -1...1
        pan.value = 0
        pan.defaultValue = 0
        pan.steps = 11
        pan.label = "Pan"
        pan.onValueChange = { [weak self] value in
            self?.status.text = "Pan: \(String(format: "%g", value))"
        }

        filter.range = 0...1
        filter.value = log(1000.0 / 20) / log(1000)
        filter.defaultValue = log(1000.0 / 20) / log(1000)
        filter.labels = .custom(["20", "200", "2k", "20k"])
        filter.label = "Filter"
        filter.onValueChange = { [weak self] value in
            guard let self else { return }
            self.status.text = String(format: "Filter: %.0f Hz", frequency(value))
        }

        let knobs = UIStackView(arrangedSubviews: [gain, pan, filter])
        knobs.axis = .horizontal
        knobs.alignment = .center
        knobs.spacing = 8
        for knob in [gain, pan, filter] as [LumenKnobView] {
            knob.translatesAutoresizingMaskIntoConstraints = false
        }
        gain.widthAnchor.constraint(equalToConstant: 96).isActive = true
        gain.heightAnchor.constraint(equalToConstant: 96).isActive = true
        pan.widthAnchor.constraint(equalToConstant: 96).isActive = true
        pan.heightAnchor.constraint(equalToConstant: 96).isActive = true
        filter.widthAnchor.constraint(equalToConstant: 120).isActive = true
        filter.heightAnchor.constraint(equalToConstant: 120).isActive = true

        status.font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .regular)
        status.text = "No changes yet"
        status.translatesAutoresizingMaskIntoConstraints = false

        let reset = LumenButtonView()
        reset.title = "Reset"
        reset.translatesAutoresizingMaskIntoConstraints = false
        reset.widthAnchor.constraint(equalToConstant: 160).isActive = true
        reset.heightAnchor.constraint(equalToConstant: 48).isActive = true
        reset.action = { [weak self] in
            guard let self else { return }
            self.gain.value = 0.5
            self.pan.value = 0
            self.filter.value = log(1000.0 / 20) / log(1000)
        }

        let below = UIStackView(arrangedSubviews: [status, reset])
        below.axis = .vertical
        below.spacing = 20
        below.alignment = .center
        below.translatesAutoresizingMaskIntoConstraints = false

        let column = UIStackView(arrangedSubviews: [knobs, below])
        column.axis = .vertical
        column.spacing = 20
        column.alignment = .center
        column.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            column.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            column.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
        ])

        reduceMotion = ReduceMotionFollower(root: view)
    }

    /// Maps a knob position (0...1) to a frequency in Hz on a logarithmic scale.
    /// Frequencies are heard in ratios, so equal knob turns should mean equal
    /// ratios; this keeps the scale logarithmic.
    private func frequency(_ position: Double) -> Double { 20 * pow(1000, position) }
}