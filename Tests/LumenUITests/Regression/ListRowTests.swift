import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class ListRowUpdateTests: XCTestCase {

    private func action(_ title: String, _ handler: @escaping () -> Void) -> LumenRowAction {
        LumenRowAction(title, systemImage: "trash", isDestructive: true, handler: handler)
    }

    func testSameContentNeedsNoRedraw() throws {
        try requireMetal()
        let row = LumenListRowView(frame: CGRect(x: 0, y: 0, width: 320, height: 48))
        func fill() {
            row.title = "Wi-Fi"
            row.subtitle = "Home"
            row.systemImage = "wifi"
            row.iconColor = SIMD4<Float>(0, 0, 1, 1)
            row.accessory = .toggle(true)
            row.position = .first
            row.isSelected = true
            row.actions = [action("Delete") {}]
        }
        fill()
        row.drawRequested = false
        fill()
        XCTAssertFalse(row.drawRequested)
        row.actions = [action("Remove") {}]
        XCTAssertTrue(row.drawRequested)
        row.drawRequested = false
        row.actions = []
        XCTAssertTrue(row.drawRequested)
        row.drawRequested = false
        row.accessory = .toggle(false)
        XCTAssertTrue(row.drawRequested)
    }

    func testNewHandlersAreUsed() throws {
        try requireMetal()
        let row = LumenListRowView(frame: CGRect(x: 0, y: 0, width: 320, height: 48))
        var calls: [String] = []
        row.actions = [action("Delete") { calls.append("old") }]
        row.actions = [action("Delete") { calls.append("new") }]
        row.actions.first?.handler()
        XCTAssertEqual(calls, ["new"])
    }

    #if canImport(AppKit) && !canImport(UIKit)
    /// A subtitle makes the row taller in Auto Layout, also when it comes later.
    func testSubtitleChangesTheHeight() throws {
        try requireMetal()
        let row = LumenListRowView(frame: .zero)
        row.title = "Wi-Fi"
        row.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        container.addSubview(row)
        NSLayoutConstraint.activate([row.topAnchor.constraint(equalTo: container.topAnchor),
                                     row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                                     row.widthAnchor.constraint(equalToConstant: 320)])
        container.layoutSubtreeIfNeeded()
        XCTAssertEqual(row.frame.height, 44, accuracy: 0.5)
        row.subtitle = "Home"
        container.layoutSubtreeIfNeeded()
        XCTAssertEqual(row.frame.height, 56, accuracy: 0.5)
    }
    #endif
}
