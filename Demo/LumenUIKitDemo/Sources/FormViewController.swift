import LumenUI
import UIKit

/// A sign-up form: a name field, an email field with validation, a plan picker,
/// a seats stepper and a Send button that shows a toast when it finishes.
@MainActor
final class FormViewController: UIViewController {
    let name = LumenTextFieldView()
    let email = LumenTextFieldView()
    let plan = LumenSegmentedView()
    let seats = LumenStepperView()
    let sendButton = LumenButtonView()
    private let scrollView = UIScrollView()
    private var reduceMotion: ReduceMotionFollower?
    private var sendTask: Task<Void, Never>?
    private var planIndex = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Form"
        view.backgroundColor = .systemBackground

        name.title = "Name"
        name.textField.textContentType = .name
        name.onSubmit = { [weak self] in
            self?.email.textField.becomeFirstResponder()
        }

        email.title = "Email"
        email.textField.keyboardType = .emailAddress
        email.textField.autocapitalizationType = .none
        email.textField.autocorrectionType = .no
        email.textField.textContentType = .emailAddress
        email.onSubmit = { [weak self] in
            self?.email.textField.resignFirstResponder()
        }
        email.onTextChange = { [weak self] _ in
            self?.email.isInvalid = false
        }

        plan.titles = ["Free", "Pro", "Team"]
        plan.selectedIndex = 0
        plan.label = "Plan"
        plan.onSelectionChange = { [weak self] index in
            self?.planIndex = index
        }

        seats.range = 1...20
        seats.step = 1
        seats.value = 1
        seats.label = "Seats"

        sendButton.title = "Send"
        sendButton.action = { [weak self] in
            self?.send()
        }

        let seatsLabel = UILabel()
        seatsLabel.text = "Seats"
        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let seatsRow = UIStackView(arrangedSubviews: [seatsLabel, spacer, seats])
        seatsRow.axis = .horizontal
        seatsRow.spacing = 12
        seatsRow.alignment = .center
        seatsRow.distribution = .fill
        seatsRow.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [name, email, plan, seatsRow, sendButton])
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        name.heightAnchor.constraint(equalToConstant: 60).isActive = true
        email.heightAnchor.constraint(equalToConstant: 60).isActive = true
        plan.heightAnchor.constraint(equalToConstant: 40).isActive = true
        seats.heightAnchor.constraint(equalToConstant: 40).isActive = true
        seats.widthAnchor.constraint(equalToConstant: 128).isActive = true
        sendButton.heightAnchor.constraint(equalToConstant: 52).isActive = true

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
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

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        sendTask?.cancel()
        sendTask = nil
    }

    private func send() {
        guard sendButton.phase != .loading else { return }
        guard email.text.contains("@") else {
            email.isInvalid = true
            return
        }
        email.isInvalid = false
        sendButton.phase = .loading
        sendTask?.cancel()
        sendTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            self.sendButton.phase = .done
            LumenToastCenter.show(LumenToast("Sent", kind: .success), from: self.sendButton)
        }
    }
}