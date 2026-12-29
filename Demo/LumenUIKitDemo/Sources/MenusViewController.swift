import LumenUI
import UIKit

/// A liquid action menu, a drum picker and a button that shows a tooltip for
/// two seconds. The status label reports the last choice.
@MainActor
final class MenusViewController: UIViewController {
    private let actionsPopup = LumenPopupButtonView()
    private let pickerPopup = LumenPopupButtonView()
    private let tooltipButton = LumenButtonView()
    private let status = UILabel()
    private var tooltipTask: Task<Void, Never>?
    private var reduceMotion: ReduceMotionFollower?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Menus and tooltips"
        view.backgroundColor = .systemBackground

        actionsPopup.title = "Actions"
        actionsPopup.menuStyle = .liquid
        actionsPopup.items = [
            LumenMenuItem("Copy", systemImage: "doc.on.doc"),
            LumenMenuItem("Share", systemImage: "square.and.arrow.up"),
            LumenMenuItem("Delete", systemImage: "trash", isDestructive: true),
        ]
        actionsPopup.onSelect = { [weak self] index in
            guard let self, self.actionsPopup.items.indices.contains(index) else { return }
            self.status.text = "Actions: \(self.actionsPopup.items[index].title)"
        }

        pickerPopup.title = "Waveform"
        pickerPopup.showsSelection = true
        pickerPopup.selectedIndex = 0
        pickerPopup.menuStyle = .drum
        pickerPopup.items = ["Sine", "Square", "Sawtooth", "Triangle", "Noise"]
            .map { LumenMenuItem($0) }
        pickerPopup.onSelect = { [weak self] index in
            guard let self, self.pickerPopup.items.indices.contains(index) else { return }
            self.status.text = "Waveform: \(self.pickerPopup.items[index].title)"
        }

        tooltipButton.title = "Show tooltip"
        tooltipButton.action = { [weak self] in
            self?.showTooltip()
        }

        status.font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .regular)
        status.text = "No choice yet"

        for control in [actionsPopup, pickerPopup, tooltipButton] as [UIView] {
            control.translatesAutoresizingMaskIntoConstraints = false
        }
        actionsPopup.widthAnchor.constraint(equalToConstant: 220).isActive = true
        actionsPopup.heightAnchor.constraint(equalToConstant: 48).isActive = true
        pickerPopup.widthAnchor.constraint(equalToConstant: 220).isActive = true
        pickerPopup.heightAnchor.constraint(equalToConstant: 48).isActive = true
        tooltipButton.widthAnchor.constraint(equalToConstant: 160).isActive = true
        tooltipButton.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let stack = UIStackView(arrangedSubviews: [actionsPopup, pickerPopup, tooltipButton, status])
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

    /// Shows the tooltip and hides it again two seconds later.
    private func showTooltip() {
        tooltipTask?.cancel()
        LumenTooltip.show("This button shows a tooltip", from: tooltipButton)
        tooltipTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled else { return }
            LumenTooltip.hide(from: self.tooltipButton)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        tooltipTask?.cancel()
    }
}