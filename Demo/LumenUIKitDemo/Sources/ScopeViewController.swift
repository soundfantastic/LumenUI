import LumenUI
import UIKit

/// A waveform scope and a vectorscope fed from one signal generator. The
/// generator runs while the Signal switch is on, starting when the page
/// appears.
@MainActor
final class ScopeViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let scopeSource = LumenScopeSource(capacity: 512)
    private let stereoSource = LumenStereoSource()
    private var signalSwitch: LumenSwitchView?
    private var generator: SignalGenerator?
    private var reduceMotion: ReduceMotionFollower?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Scope and vectorscope"
        view.backgroundColor = .systemBackground

        let scope = LumenScopeView()
        scope.mode = .waveform
        scope.source = scopeSource
        scope.translatesAutoresizingMaskIntoConstraints = false
        scope.heightAnchor.constraint(equalToConstant: 160).isActive = true

        let vectorscope = LumenVectorscopeView()
        vectorscope.source = stereoSource
        vectorscope.translatesAutoresizingMaskIntoConstraints = false
        vectorscope.widthAnchor.constraint(equalToConstant: 220).isActive = true
        vectorscope.heightAnchor.constraint(equalToConstant: 240).isActive = true

        let signal = LumenSwitchView()
        signal.label = "Signal"
        signal.isOn = true
        signal.translatesAutoresizingMaskIntoConstraints = false
        signal.widthAnchor.constraint(equalToConstant: 96).isActive = true
        signal.heightAnchor.constraint(equalToConstant: 32).isActive = true
        signal.onChange = { [weak self] isOn in
            if isOn {
                self?.generator?.start()
            } else {
                self?.generator?.stop()
            }
        }
        signalSwitch = signal

        let signalLabel = UILabel()
        signalLabel.text = "Signal"

        let signalRow = UIStackView(arrangedSubviews: [signalLabel, signal])
        signalRow.axis = .horizontal
        signalRow.spacing = 12
        signalRow.alignment = .center
        signalRow.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [scope, vectorscope, signalRow])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40),
        ])

        scope.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        let scopeSource = self.scopeSource
        let stereoSource = self.stereoSource
        generator = SignalGenerator { left, right in
            _ = scopeSource.pushWaveform(left)
            _ = stereoSource.push(left: left, right: right)
        }

        reduceMotion = ReduceMotionFollower(root: view)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if signalSwitch?.isOn == true {
            generator?.start()
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        generator?.stop()
    }
}