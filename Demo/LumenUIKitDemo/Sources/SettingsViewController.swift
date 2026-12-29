import LumenUI
import UIKit

/// A grouped settings list: teaches cell reuse with `LumenListRowView`. The
/// model lives in the controller, the cell holds no state of its own.
@MainActor
final class SettingsViewController: UITableViewController {
    fileprivate struct Setting {
        enum Kind {
            case toggle
            case value(String)
            case badge(Int)
            case chevron
            case plain
        }
        let id: String
        var title: String
        var subtitle: String?
        var systemImage: String
        var iconColor: SIMD4<Float>
        var kind: Kind
        var toggleOn: Bool = false
        var isDeletable = false
    }

    private var sections: [[Setting]] = [
        [Setting(id: "airplane", title: "Airplane Mode", subtitle: nil, systemImage: "airplane", iconColor: SIMD4<Float>(1, 0.6, 0.1, 1), kind: .toggle),
         Setting(id: "wifi", title: "Wi-Fi", subtitle: nil, systemImage: "wifi", iconColor: SIMD4<Float>(0.2, 0.5, 1, 1), kind: .value("Home-5G")),
         Setting(id: "notifications", title: "Notifications", subtitle: nil, systemImage: "bell.badge.fill", iconColor: SIMD4<Float>(1, 0.25, 0.25, 1), kind: .badge(3))],
        [Setting(id: "music", title: "Music", subtitle: "Library synced", systemImage: "music.note", iconColor: SIMD4<Float>(1, 0.35, 0.6, 1), kind: .chevron),
         Setting(id: "downloads", title: "Downloads", subtitle: "3.2 GB used", systemImage: "arrow.down.circle", iconColor: SIMD4<Float>(0.2, 0.8, 0.4, 1), kind: .plain),
         Setting(id: "old-playlist", title: "Old Playlist", subtitle: nil, systemImage: "music.note.list", iconColor: SIMD4<Float>(0.6, 0.4, 1, 1), kind: .plain, isDeletable: true),
         Setting(id: "sounds", title: "Sounds", subtitle: nil, systemImage: "speaker.wave.2.fill", iconColor: SIMD4<Float>(0.5, 0.5, 0.55, 1), kind: .toggle)],
    ]
    private var reduceMotion: ReduceMotionFollower?

    override init(style: UITableView.Style) { super.init(style: style) }

    convenience init() { self.init(style: .insetGrouped) }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        tableView.register(SettingsRowCell.self, forCellReuseIdentifier: "SettingsRowCell")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.separatorStyle = .none
        tableView.backgroundColor = .systemGroupedBackground

        reduceMotion = ReduceMotionFollower(root: view)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "SettingsRowCell", for: indexPath)
        guard let row = cell as? SettingsRowCell else { return cell }
        let section = indexPath.section
        let rowIndex = indexPath.row
        let setting = sections[section][rowIndex]
        let id = setting.id
        row.configure(with: setting, position: .of(index: rowIndex, count: sections[section].count),
                      onToggle: { [weak self] (isOn: Bool) in
                          guard let self else { return }
                          guard let path = self.indexPath(of: id) else { return }
                          self.sections[path.section][path.row].toggleOn = isOn
                      },
                      onDelete: { [weak self] in
                          guard let self else { return }
                          guard let path = self.indexPath(of: id) else { return }
                          self.sections[path.section].remove(at: path.row)
                          self.tableView.deleteRows(at: [path], with: .automatic)
                          if !self.sections[path.section].isEmpty {
                              self.tableView.reconfigureRows(at: (0..<self.sections[path.section].count).map {
                                  IndexPath(row: $0, section: path.section)
                              })
                          }
                      })
        row.reduceMotion = UIAccessibility.isReduceMotionEnabled
        return row
    }

    private func indexPath(of id: String) -> IndexPath? {
        for section in sections.indices {
            if let row = sections[section].firstIndex(where: { $0.id == id }) {
                return IndexPath(row: row, section: section)
            }
        }
        return nil
    }
}

/// One settings row: a `LumenListRowView` pinned to the cell's content view.
private final class SettingsRowCell: UITableViewCell {
    let row = LumenListRowView()

    var reduceMotion: Bool {
        get { row.reduceMotion }
        set { row.reduceMotion = newValue }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: "SettingsRowCell")
        backgroundConfiguration = .clear()
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([row.topAnchor.constraint(equalTo: contentView.topAnchor),
                                     row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                                     row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                                     row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with setting: SettingsViewController.Setting, position: LumenRowPosition,
                   onToggle: @escaping (Bool) -> Void, onDelete: @escaping () -> Void) {
        row.title = setting.title
        row.subtitle = setting.subtitle
        row.systemImage = setting.systemImage
        row.iconColor = setting.iconColor
        row.position = position
        switch setting.kind {
        case .toggle:
            row.accessory = .toggle(setting.toggleOn)
            row.onToggle = onToggle
        case .value(let text):
            row.accessory = .value(text)
        case .badge(let count):
            row.accessory = .badge(count)
        case .chevron:
            row.accessory = .chevron
        case .plain:
            row.accessory = .none
        }
        if setting.isDeletable {
            row.actions = [LumenRowAction("Delete", systemImage: "trash", isDestructive: true, handler: onDelete)]
        } else {
            row.actions = []
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        row.onTap = nil
        row.onToggle = nil
        row.actions = []
    }
}
