import XCTest
import SwiftUI
@testable import LumenUI

final class StyleTests: XCTestCase {

    func testAutomaticStyleFollowsColorScheme() {
        var environment = EnvironmentValues()

        environment.colorScheme = .dark
        let dark = LumenStyle.automatic(for: environment)
        XCTAssertEqual(dark.body, LumenStyle.default.body)
        XCTAssertEqual(dark.labelColor, LumenStyle.default.labelColor)

        environment.colorScheme = .light
        let light = LumenStyle.automatic(for: environment)
        XCTAssertEqual(light.body, LumenStyle.light.body)
        XCTAssertEqual(light.labelColor, LumenStyle.light.labelColor)
    }

    func testEnvironmentFallsBackToAutomatic() {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        XCTAssertEqual(environment.lumenStyle.body, LumenStyle.light.body)

        environment.lumenStyle = .ember
        XCTAssertEqual(environment.lumenStyle, .ember, "An explicit style wins over the color scheme")
    }

    func testAccentReplacesOnlyTheAccent() {
        let style = LumenStyle.neon.accent(Color(red: 1, green: 0, blue: 0))
        XCTAssertEqual(style.accent.x, 1, accuracy: 0.01)
        XCTAssertEqual(style.accent.y, 0, accuracy: 0.01)
        XCTAssertEqual(style.body, LumenStyle.neon.body)
        XCTAssertEqual(style.track, LumenStyle.neon.track)
        XCTAssertEqual(style.knobFragment, LumenStyle.neon.knobFragment)
    }

    func testLightStyleHasDarkLabelsOnLightBody() {
        let light = LumenStyle.light
        let bodyLuma = 0.2126 * light.body.x + 0.7152 * light.body.y + 0.0722 * light.body.z
        let labelLuma = 0.2126 * light.labelColor.x + 0.7152 * light.labelColor.y + 0.0722 * light.labelColor.z
        XCTAssertGreaterThan(bodyLuma - labelLuma, 0.4, "Labels need contrast against the body")
    }
}
