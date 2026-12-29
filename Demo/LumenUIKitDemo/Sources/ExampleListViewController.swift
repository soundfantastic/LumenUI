import UIKit

@MainActor
struct Example {
    let id, title, summary, symbol: String
    let make: @MainActor () -> UIViewController

    static let all: [Example] = [
        Example(id: "knobs", title: "Knobs", summary: "Knobs, closures and reset",
                symbol: "dial.medium", make: { KnobsViewController() }),
        Example(id: "mixer", title: "Mixer", summary: "Four channel strips with live meters",
                symbol: "slider.vertical.3", make: { MixerViewController() }),
        Example(id: "settings", title: "Settings list", summary: "Grouped rows with toggles and swipe",
                symbol: "list.bullet", make: { SettingsViewController() }),
        Example(id: "form", title: "Form", summary: "Name, email, plan and seats",
                symbol: "square.and.pencil", make: { FormViewController() }),
        Example(id: "scope", title: "Scope and vectorscope", summary: "Waveform scope and vectorscope",
                symbol: "waveform", make: { ScopeViewController() }),
        Example(id: "styles", title: "Styles", summary: "Automatic, neon, ember and pink styles",
                symbol: "paintpalette", make: { StylesViewController() }),
        Example(id: "menus", title: "Menus and tooltips", summary: "Liquid menu, drum picker and tooltip",
                symbol: "filemenu.and.selection", make: { MenusViewController() }),
        Example(id: "performance", title: "Many controls", summary: "120 gauges, live render statistics",
                symbol: "speedometer", make: { PerformanceViewController() }),
    ]
}

@MainActor
final class ExampleListViewController: UITableViewController {
    override init(style: UITableView.Style) {
        super.init(style: .insetGrouped)
    }

    convenience init() {
        self.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Examples"
    }

    func open(_ id: String, animated: Bool) {
        guard let example = Example.all.first(where: { $0.id == id }) else { return }
        navigationController?.pushViewController(example.make(), animated: animated)
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        open(Example.all[indexPath.row].id, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Example.all.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let example = Example.all[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "ExampleCell")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "ExampleCell")
        var config = UIListContentConfiguration.subtitleCell()
        config.text = example.title
        config.secondaryText = example.summary
        config.image = UIImage(systemName: example.symbol)
        cell.contentConfiguration = config
        cell.accessoryType = .disclosureIndicator
        return cell
    }
}