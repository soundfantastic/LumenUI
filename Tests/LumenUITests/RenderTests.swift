import XCTest
@testable import LumenUI

/// Renders every control off screen.
@MainActor
final class RenderTests: XCTestCase {

    /// Every control draws something and leaves the corners of its view clear
    /// (a glow that reaches the corners shows up as a visible box).
    func testEveryControlRenders() throws {
        try requireMetal()
        for fixture in Fixtures.all {
            let image = try fixture.make().renderOffscreen(size: fixture.size)
            let total = image.width * image.height
            XCTAssertGreaterThan(image.coveredPixelCount, total / 50, "\(fixture.name) draws almost nothing")

            guard !fixture.fillsBounds else { continue }
            let corners = [(0, 0), (image.width - 1, 0), (0, image.height - 1), (image.width - 1, image.height - 1)]
            for (x, y) in corners {
                let alpha = image.pixels[y * image.bytesPerRow + x * 4 + 3]
                XCTAssertLessThanOrEqual(alpha, 2, "\(fixture.name) draws into its corner (\(x), \(y)): "
                                         + "a glow or fill reaches the edge of the view")
            }
        }
    }

    /// Changing the value changes the picture.
    func testValueChangesRendering() throws {
        try requireMetal()
        let size = CGSize(width: 100, height: 100)

        let knob = LumenKnobView(frame: .zero)
        knob.reduceMotion = true
        knob.value = 0.1
        let low = try knob.renderOffscreen(size: size)
        knob.value = 0.9
        let high = try knob.renderOffscreen(size: size)
        XCTAssertNotEqual(low.pixels, high.pixels, "Knob looks the same at 0.1 and 0.9")

        let toggle = LumenSwitchView(frame: .zero)
        toggle.reduceMotion = true
        let off = try toggle.renderOffscreen(size: CGSize(width: 64, height: 40))
        toggle.isOn = true
        let on = try toggle.renderOffscreen(size: CGSize(width: 64, height: 40))
        XCTAssertNotEqual(off.pixels, on.pixels, "Toggle looks the same on and off")
    }

    func testDisabledRendersDifferently() throws {
        try requireMetal()
        let slider = LumenSliderView(frame: .zero)
        slider.reduceMotion = true
        slider.value = 0.6
        let enabled = try slider.renderOffscreen(size: CGSize(width: 200, height: 40))
        slider.isEnabled = false
        let disabled = try slider.renderOffscreen(size: CGSize(width: 200, height: 40))
        XCTAssertNotEqual(enabled.pixels, disabled.pixels)
    }

    func testRenderingIsDeterministic() throws {
        try requireMetal()
        for fixture in Fixtures.all {
            let first = try fixture.make().renderOffscreen(size: fixture.size)
            let second = try fixture.make().renderOffscreen(size: fixture.size)
            XCTAssertEqual(first.pixels, second.pixels, "\(fixture.name) renders differently twice in a row")
        }
    }

    /// Compares against reference images recorded on the same kind of GPU.
    func testSnapshots() throws {
        try requireMetal()
        var recorded: [String] = []
        for fixture in Fixtures.all {
            let image = try fixture.make().renderOffscreen(size: fixture.size)
            do {
                try Snapshots.assertMatches(image, named: fixture.name, in: self)
            } catch is XCTSkip {
                recorded.append(fixture.name)
            }
        }
        if !recorded.isEmpty {
            throw XCTSkip("Recorded \(recorded.count) new reference image(s) in "
                          + "__Snapshots__/\(Snapshots.folderName): \(recorded.joined(separator: ", "))")
        }
    }
}
