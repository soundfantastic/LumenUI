import LumenUI
import SwiftUI
import UIKit

/// One style switch restyles several controls at once, so the segmented picker
/// shows what a style changes. Forcing dark shows Automatic following the
/// appearance while the other styles stay where they were set.
@MainActor
final class StylesViewController: UIViewController {
    private let segmented = LumenSegmentedView()
    private let knob = LumenKnobView()
    private let slider = LumenSliderView()
    private let toggle = LumenSwitchView()
    private let button = LumenButtonView()
    private var reduceMotion: ReduceMotionFollower?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Styles"
        view.backgroundColor = .systemBackground

        segmented.titles = ["Automatic", "Neon", "Ember", "Pink"]
        segmented.selectedIndex = 0
        segmented.onSelectionChange = { [weak self] index in
            self?.applyStyle(index: index)
        }

        knob.range = 0...1
        knob.value = 0.5
        knob.label = "Knob"

        slider.range = 0...1
        slider.value = 0.5
        slider.label = "Slider"

        toggle.label = "Switch"
        toggle.isOn = false

        button.title = "Press"

        for control in [segmented, knob, slider, toggle, button] as [LumenControlView] {
            control.translatesAutoresizingMaskIntoConstraints = false
        }
        segmented.widthAnchor.constraint(equalToConstant: 320).isActive = true
        segmented.heightAnchor.constraint(equalToConstant: 40).isActive = true
        knob.widthAnchor.constraint(equalToConstant: 96).isActive = true
        knob.heightAnchor.constraint(equalToConstant: 96).isActive = true
        slider.widthAnchor.constraint(equalToConstant: 240).isActive = true
        slider.heightAnchor.constraint(equalToConstant: 32).isActive = true
        toggle.widthAnchor.constraint(equalToConstant: 96).isActive = true
        toggle.heightAnchor.constraint(equalToConstant: 32).isActive = true
        button.widthAnchor.constraint(equalToConstant: 160).isActive = true
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let forceDarkLabel = UILabel()
        forceDarkLabel.text = "Force dark"
        let forceDark = LumenSwitchView()
        forceDark.label = "Force dark"
        forceDark.onChange = { [weak self] isOn in
            self?.overrideUserInterfaceStyle = isOn ? .dark : .unspecified
        }
        forceDark.translatesAutoresizingMaskIntoConstraints = false
        forceDark.widthAnchor.constraint(equalToConstant: 58).isActive = true
        forceDark.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let row = UIStackView(arrangedSubviews: [forceDarkLabel, forceDark])
        row.axis = .horizontal
        row.spacing = 12
        row.alignment = .center

        let stack = UIStackView(arrangedSubviews: [segmented, knob, slider, toggle, button, row])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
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

        reduceMotion = ReduceMotionFollower(root: view)
    }

    private func applyStyle(index: Int) {
        let controls = [segmented, knob, slider, toggle, button] as [LumenControlView]
        switch index {
        case 1:
            for control in controls {
                control.style = .neon
                control.usesAutomaticStyle = false
            }
        case 2:
            for control in controls {
                control.style = .ember
                control.usesAutomaticStyle = false
            }
        case 3:
            for control in controls {
                control.style = LumenStyle.neon.accent(.pink)
                control.usesAutomaticStyle = false
            }
        default:
            for control in controls {
                control.usesAutomaticStyle = true
            }
        }
    }
}