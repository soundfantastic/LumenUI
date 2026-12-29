import LumenUI
import UIKit

/// 120 reusable gauge cells and live render statistics. Teaches cell reuse
/// and measuring with `LumenDiagnostics`.
@MainActor
final class PerformanceViewController: UIViewController {
    private let statsLabel = UILabel()
    private let collectionView = UICollectionView(frame: .zero, collectionViewLayout: PerformanceViewController.makeLayout())
    private let registration = UICollectionView.CellRegistration<UICollectionViewCell, IndexPath> { cell, indexPath, _ in
        let gauge: LumenGaugeView
        if let existing = cell.contentView.subviews.compactMap({ $0 as? LumenGaugeView }).first {
            gauge = existing
        } else {
            gauge = LumenGaugeView()
            gauge.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(gauge)
            NSLayoutConstraint.activate([
                gauge.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                gauge.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
                gauge.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
                gauge.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
            ])
        }
        gauge.shape = .circle
        gauge.value = Double(indexPath.item) / 119.0
        gauge.reduceMotion = UIAccessibility.isReduceMotionEnabled
    }
    private var reduceMotion: ReduceMotionFollower?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Many controls"
        view.backgroundColor = .systemBackground

        statsLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 17, weight: .regular)
        statsLabel.text = "— fps"
        statsLabel.translatesAutoresizingMaskIntoConstraints = false
        statsLabel.numberOfLines = 0

        collectionView.dataSource = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(statsLabel)
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            statsLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            statsLabel.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            statsLabel.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            collectionView.topAnchor.constraint(equalTo: statsLabel.bottomAnchor, constant: 20),
            collectionView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])

        reduceMotion = ReduceMotionFollower(root: view)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        LumenDiagnostics.isEnabled = true
        LumenDiagnostics.onStatistics = { [weak self] stats in
            self?.statsLabel.text = String(format: "%.0f fps · %.1f views/frame\n%.2f ms CPU · %.2f ms GPU",
                                           stats.framesPerSecond, stats.viewsPerFrame,
                                           stats.cpuMilliseconds, stats.gpuMilliseconds)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        LumenDiagnostics.isEnabled = false
        LumenDiagnostics.onStatistics = nil
    }

    private static func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { _, environment in
            let columns = environment.traitCollection.horizontalSizeClass == .compact ? 2 : 3
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1 / CGFloat(columns)), heightDimension: .fractionalHeight(1)))
            item.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                   heightDimension: .fractionalWidth(1 / CGFloat(columns))),
                repeatingSubitem: item, count: columns)
            return NSCollectionLayoutSection(group: group)
        }
    }
}

extension PerformanceViewController: UICollectionViewDataSource {
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        1
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        120
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: indexPath)
    }
}