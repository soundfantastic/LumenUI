import LumenUI
import UIKit

/// Platform views don't read Reduce Motion themselves. Keep one of these in
/// your view controller and it passes the setting on, now and when it changes.
@MainActor
final class ReduceMotionFollower: NSObject {
    private weak var root: UIView?

    init(root: UIView) {
        self.root = root
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(update),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        update()
    }

    @objc func update() {
        if let root { apply(to: root, UIAccessibility.isReduceMotionEnabled) }
    }

    private func apply(to view: UIView, _ reduceMotion: Bool) {
        if let control = view as? LumenControlView { control.reduceMotion = reduceMotion }
        for child in view.subviews { apply(to: child, reduceMotion) }
    }
}