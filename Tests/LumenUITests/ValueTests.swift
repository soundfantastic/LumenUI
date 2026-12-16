import XCTest
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
@testable import LumenUI

/// Value handling of the controls: clamping, steps, ordering.
@MainActor
final class ValueTests: XCTestCase {

    func testKnobClampsAndQuantizes() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: .zero)
        knob.range = 0...10

        knob.value = -5
        XCTAssertEqual(knob.value, 0)
        knob.value = 20
        XCTAssertEqual(knob.value, 10)

        knob.value = 3.4
        XCTAssertEqual(knob.value, 3.4, accuracy: 1e-9, "Continuous knob keeps its value")

        knob.steps = 11
        XCTAssertEqual(knob.value, 3, accuracy: 1e-9, "Setting steps snaps the current value")
        knob.value = 6.6
        XCTAssertEqual(knob.value, 7, accuracy: 1e-9)
        XCTAssertEqual(knob.normalizedValue(), 0.7, accuracy: 1e-6)
        XCTAssertEqual(knob.tickCount, 11)
    }

    func testKnobRangeChangeClampsValue() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: .zero)
        knob.range = 0...100
        knob.value = 80
        knob.range = 0...50
        XCTAssertEqual(knob.value, 50)
    }

    func testKnobIgnoresStepCountBelowTwo() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: .zero)
        knob.steps = 1
        knob.value = 0.37
        XCTAssertEqual(knob.value, 0.37, accuracy: 1e-9)
    }

    func testSliderClampsAndQuantizes() throws {
        try requireMetal()
        let slider = LumenSliderView(frame: .zero)
        slider.range = -1...1
        slider.value = 3
        XCTAssertEqual(slider.value, 1)
        XCTAssertEqual(slider.normalizedValue(), 1, accuracy: 1e-6)

        slider.steps = 5   // -1, -0.5, 0, 0.5, 1
        slider.value = 0.3
        XCTAssertEqual(slider.value, 0.5, accuracy: 1e-9)
        slider.value = -0.2
        XCTAssertEqual(slider.value, 0, accuracy: 1e-9)
    }

    func testWheelClamps() throws {
        try requireMetal()
        let wheel = LumenWheelView(frame: .zero)
        wheel.range = -2...2
        wheel.value = 5
        XCTAssertEqual(wheel.value, 2)
        wheel.value = -5
        XCTAssertEqual(wheel.value, -2)
        XCTAssertEqual(wheel.normalizedValue(), 0, accuracy: 1e-6)
    }

    func testWheelShowsCenterDetentOnlyForPitchBend() throws {
        try requireMetal()
        let wheel = LumenWheelView(frame: .zero)
        wheel.mode = .modulation
        XCTAssertEqual(wheel.tickCount, 0)
        wheel.mode = .pitchBend
        XCTAssertEqual(wheel.tickCount, 1)
    }

    func testRangeSliderOrdersValues() throws {
        try requireMetal()
        let slider = LumenRangeSliderView(frame: .zero)
        slider.setValues(lower: 0.8, upper: 0.2)
        XCTAssertEqual(slider.lowerValue, 0.2, accuracy: 1e-9)
        XCTAssertEqual(slider.upperValue, 0.8, accuracy: 1e-9)
    }

    func testRangeSliderKeepsMinimumDistance() throws {
        try requireMetal()
        let slider = LumenRangeSliderView(frame: .zero)
        slider.minimumDistance = 0.3
        slider.setValues(lower: 0.5, upper: 0.6)
        XCTAssertEqual(slider.upperValue - slider.lowerValue, 0.3, accuracy: 1e-9)

        slider.setValues(lower: 0.95, upper: 1.0)
        XCTAssertEqual(slider.upperValue, 1.0, accuracy: 1e-9, "Gap stays inside the range")
        XCTAssertEqual(slider.lowerValue, 0.7, accuracy: 1e-9)
    }

    func testRangeSliderQuantizes() throws {
        try requireMetal()
        let slider = LumenRangeSliderView(frame: .zero)
        slider.steps = 5
        slider.setValues(lower: 0.3, upper: 0.6)
        XCTAssertEqual(slider.lowerValue, 0.25, accuracy: 1e-9)
        XCTAssertEqual(slider.upperValue, 0.5, accuracy: 1e-9)
    }

    func testXYPadClampsToRanges() throws {
        try requireMetal()
        let pad = LumenXYPadView(frame: .zero)
        pad.xRange = 0...10
        pad.yRange = -1...1
        pad.setPosition(x: 12, y: -3)
        XCTAssertEqual(pad.x, 10)
        XCTAssertEqual(pad.y, -1)
    }

    func testUnitValuesClamp() throws {
        try requireMetal()
        let gauge = LumenGaugeView(frame: .zero)
        gauge.value = 1.4
        XCTAssertEqual(gauge.value, 1)

        let ring = LumenProgressRingView(frame: .zero)
        ring.value = -0.2
        XCTAssertEqual(ring.value, 0)
    }

    func testSegmentedClampsSelection() throws {
        try requireMetal()
        let picker = LumenSegmentedView(frame: .zero)
        picker.titles = ["A", "B", "C"]
        picker.selectedIndex = 7
        XCTAssertEqual(picker.selectedIndex, 2)
        picker.selectedIndex = -1
        XCTAssertEqual(picker.selectedIndex, 0)

        picker.selectedIndex = 2
        picker.titles = ["A", "B"]
        XCTAssertEqual(picker.selectedIndex, 1, "Removing titles keeps the selection valid")
    }

    func testTabBarClampsSelection() throws {
        try requireMetal()
        let bar = LumenTabBarView(frame: .zero)
        bar.items = Fixtures.items
        bar.selectedIndex = 10
        XCTAssertEqual(bar.selectedIndex, Fixtures.items.count - 1)
    }

    func testStepperStepsOnAClearGrid() throws {
        try requireMetal()
        let stepper = LumenStepperView(frame: .zero)
        stepper.range = 0...1
        stepper.step = 0.1
        var changes: [Double] = []
        stepper.onValueChange = { changes.append($0) }

        stepper.increment()
        stepper.increment()
        stepper.increment()
        XCTAssertEqual(stepper.value, 0.3, "No binary noise such as 0.30000000000000004")
        XCTAssertEqual(changes.count, 3)

        stepper.value = 1
        stepper.increment()
        XCTAssertEqual(stepper.value, 1)
        XCTAssertEqual(changes.count, 3, "Pressing at the limit changes nothing")
    }

    func testStepperSnapsOffGridValues() throws {
        try requireMetal()
        let stepper = LumenStepperView(frame: .zero)
        stepper.range = 0...10
        stepper.value = 2.5
        stepper.decrement()
        XCTAssertEqual(stepper.value, 2)
        stepper.value = -4
        XCTAssertEqual(stepper.value, 0, "Values are clamped to the range")
    }

    func testMenuOpensBelowOrAboveTheButton() throws {
        try requireMetal()
        let items = Fixtures.menuItems
        let host = CGSize(width: 400, height: 700)

        let top = LumenMenuView.place(items: items, style: .liquid,
                                      anchor: CGRect(x: 20, y: 40, width: 120, height: 32), hostSize: host)
        XCTAssertFalse(top.upward)
        XCTAssertGreaterThan(top.panel.minY, top.anchor.maxY, "Opens below a button near the top")

        let bottom = LumenMenuView.place(items: items, style: .liquid,
                                         anchor: CGRect(x: 20, y: 640, width: 120, height: 32), hostSize: host)
        XCTAssertTrue(bottom.upward)
        XCTAssertLessThan(bottom.panel.maxY, bottom.anchor.minY, "Opens above a button near the bottom")

        for placement in [top, bottom] {
            XCTAssertTrue(CGRect(origin: .zero, size: host).contains(placement.frame), "Stays inside the window")
        }
    }

    func testMenuStyleFallbacksAndDrumCentering() throws {
        try requireMetal()
        let many = (1...12).map { LumenMenuItem("Item \($0)") }
        let fan = LumenMenuView.place(items: many, style: .fan,
                                      anchor: CGRect(x: 20, y: 40, width: 120, height: 32),
                                      hostSize: CGSize(width: 600, height: 700))
        XCTAssertEqual(fan.style, .liquid, "More than 8 items is too many for a fan")

        let drum = LumenMenuView.place(items: many, style: .drum,
                                       anchor: CGRect(x: 20, y: 300, width: 120, height: 32),
                                       hostSize: CGSize(width: 600, height: 700))
        XCTAssertEqual(drum.panel.midY, drum.anchor.midY, accuracy: 0.5, "The drum's lens lines up with the button")
    }

    func testMenuKeyboardSkipsDisabledItems() throws {
        try requireMetal()
        let menu = LumenMenuView(frame: .zero)
        menu.items = Fixtures.menuItems   // item 2 is disabled
        menu.moveHighlight(1)
        menu.moveHighlight(1)
        XCTAssertEqual(menu.highlighted, 1)
        menu.moveHighlight(1)
        XCTAssertEqual(menu.highlighted, 3, "Skips the disabled item")
    }

    func testPopupButtonShowsSelectionInPickerMode() throws {
        try requireMetal()
        let button = LumenPopupButtonView(frame: .zero)
        button.title = "Sort by"
        button.items = [LumenMenuItem("Name"), LumenMenuItem("Size")]
        XCTAssertEqual(button.displayedTitle, "Sort by")
        button.showsSelection = true
        button.selectedIndex = 1
        XCTAssertEqual(button.displayedTitle, "Size")
        button.items = [LumenMenuItem("Name")]
        XCTAssertNil(button.selectedIndex, "A selection past the end is cleared")
    }

    func testTooltipGoesAboveOrBelow() {
        let host = CGSize(width: 400, height: 300)
        let above = LumenTooltipView.place(text: "Hello", anchor: CGRect(x: 100, y: 200, width: 60, height: 30),
                                           hostSize: host, safeTop: 0)
        XCTAssertTrue(above.pointsDown)
        XCTAssertLessThan(above.bubble.maxY, above.tip.y)

        let below = LumenTooltipView.place(text: "Hello", anchor: CGRect(x: 100, y: 10, width: 60, height: 30),
                                           hostSize: host, safeTop: 0)
        XCTAssertFalse(below.pointsDown, "No room above: the tooltip goes below")
        XCTAssertGreaterThan(below.bubble.minY, below.tip.y)

        for placement in [above, below] {
            XCTAssertTrue(placement.tip.x >= placement.bubble.minX + 11 && placement.tip.x <= placement.bubble.maxX - 11,
                          "The arrow stays on the bubble")
        }
    }

    func testToastSitsCenteredBelowTheSafeArea() {
        let placement = LumenToastView.place(LumenToast("Saved"), hostSize: CGSize(width: 400, height: 800), safeTop: 47)
        XCTAssertEqual(placement.frame.minX + placement.pill.midX, 200, accuracy: 1)
        XCTAssertEqual(placement.frame.minY + placement.pill.minY, 59, accuracy: 1)
        XCTAssertEqual(placement.frame.minY, 0, "The overlay reaches the top so the toast can drop in")
    }

    func testRowPositionsInASection() {
        XCTAssertEqual(LumenRowPosition.of(index: 0, count: 1), .single)
        XCTAssertEqual(LumenRowPosition.of(index: 0, count: 3), .first)
        XCTAssertEqual(LumenRowPosition.of(index: 1, count: 3), .middle)
        XCTAssertEqual(LumenRowPosition.of(index: 2, count: 3), .last)
    }

    func testRowSwipeSettles() throws {
        try requireMetal()
        let row = LumenListRowView(frame: CGRect(x: 0, y: 0, width: 360, height: 48))
        XCTAssertEqual(row.swipeRelease(offset: -100, velocity: 0).target, 0, "No actions: nothing to reveal")

        row.actions = [LumenRowAction("Delete", systemImage: "trash", isDestructive: true) {}]
        XCTAssertEqual(row.swipeRelease(offset: -20, velocity: 0).target, 0, "A short drag springs back")
        XCTAssertEqual(row.swipeRelease(offset: -50, velocity: 0).target, -74, "Past half an action: open")
        XCTAssertEqual(row.swipeRelease(offset: -20, velocity: -500).target, -74, "A flick opens")
        XCTAssertTrue(row.swipeRelease(offset: -250, velocity: 0).full, "Past 55% of the row: full swipe")
    }

    func testRowToggleAndAccessibility() throws {
        try requireMetal()
        let row = LumenListRowView(frame: .zero)
        row.title = "Airplane mode"
        row.subtitle = "Off for 2 hours"
        row.accessory = .toggle(false)
        var flipped: Bool?
        row.onToggle = { flipped = $0 }
        row.activate()
        XCTAssertEqual(flipped, true)
        XCTAssertEqual(row.accessory, .toggle(true))
        XCTAssertEqual(row.accessibilityValueText, "Off for 2 hours, On")
    }

    func testPianoFindsKeysAndVelocity() throws {
        try requireMetal()
        let piano = LumenPianoView(frame: CGRect(x: 0, y: 0, width: 300, height: 140))
        piano.lowestNote = 48
        piano.keyCount = 13   // C3...C4: 8 white keys
        let whiteWidth = (300.0 - 2) / 8

        let low = piano.key(at: CGPoint(x: 1 + whiteWidth * 0.5, y: 135))
        XCTAssertEqual(low?.note, 48)
        XCTAssertGreaterThan(low?.velocity ?? 0, 0.9, "Near the front edge is loud")

        let sharp = piano.key(at: CGPoint(x: 1 + whiteWidth, y: 40))
        XCTAssertEqual(sharp?.note, 49, "The upper part between C and D is C sharp")

        piano.lowestNote = 49
        XCTAssertEqual(piano.lowestNote, 48, "The keyboard starts on a white key")
    }

    func testEQBandResponses() {
        let peak = LumenEQBand(frequency: 1000, gain: 6, q: 1)
        XCTAssertEqual(peak.response(at: 1000, sampleRate: 48_000), 6, accuracy: 0.05)
        XCTAssertEqual(peak.response(at: 50, sampleRate: 48_000), 0, accuracy: 0.1)

        let cut = LumenEQBand(.lowCut, frequency: 100, q: 1 / 2.0.squareRoot())
        XCTAssertEqual(cut.response(at: 100, sampleRate: 48_000), -3.01, accuracy: 0.05)

        let shelf = LumenEQBand(.highShelf, frequency: 2000, gain: 4, q: 0.7)
        XCTAssertEqual(shelf.response(at: 18_000, sampleRate: 48_000), 4, accuracy: 0.2)

        var off = peak
        off.isEnabled = false
        XCTAssertEqual(off.response(at: 1000, sampleRate: 48_000), 0)
    }

    func testSequencerShapesAndToggles() throws {
        try requireMetal()
        let sequencer = LumenSequencerView(frame: .zero)
        sequencer.rowNames = ["Kick", "Snare", "Hat"]
        sequencer.stepCount = 16
        XCTAssertEqual(sequencer.pattern.count, 3)
        XCTAssertEqual(sequencer.pattern.map(\.count), [16, 16, 16])

        var changed: [[LumenStep]]?
        sequencer.onChange = { changed = $0 }
        sequencer.toggle(row: 1, step: 2)
        XCTAssertTrue(sequencer.pattern[1][2].isOn)
        XCTAssertEqual(changed?[1][2].isOn, true)
    }

    func testFretboardPositions() throws {
        try requireMetal()
        let board = LumenFretboardView(frame: .zero)
        XCTAssertEqual(board.note(string: 2, fret: 2), 52)
        let a = board.position(of: 45)
        XCTAssertEqual(a?.string, 1, "Open A string rather than the 5th fret of the low E")
        XCTAssertEqual(a?.fret, 0)
        XCTAssertNil(board.position(of: 30), "Below the lowest string")
    }

    func testTunerFindsNearestTargetAndCents() throws {
        try requireMetal()
        let tuner = LumenTunerView(frame: .zero)
        tuner.targets = [40, 45, 50, 55, 59, 64]
        tuner.frequency = 110 * pow(2, -12.0 / 1200)
        XCTAssertEqual(tuner.note, 45, "A2 string")
        XCTAssertEqual(tuner.cents, -12, accuracy: 0.01)
        XCTAssertFalse(tuner.isInTune)
        tuner.frequency = 440 * pow(2, 1.0 / 1200)
        tuner.targets = []
        XCTAssertEqual(tuner.note, 69, "Chromatic A4")
        XCTAssertTrue(tuner.isInTune)
        tuner.frequency = nil
        XCTAssertNil(tuner.note)
        XCTAssertEqual(LumenTunerView.name(of: 61), "C♯4")
    }

    func testPadGridHitTesting() throws {
        try requireMetal()
        let grid = LumenPadGridView(frame: CGRect(x: 0, y: 0, width: 240, height: 240))
        grid.columns = 4
        grid.rows = 4
        let center = grid.pad(at: CGPoint(x: 30, y: 30))
        XCTAssertEqual(center?.pad, 0, "Top-left pad")
        let edge = grid.pad(at: CGPoint(x: 230, y: 200))
        XCTAssertEqual(edge?.pad, 15, "Bottom-right pad")
        XCTAssertGreaterThan(center?.velocity ?? 0, edge?.velocity ?? 1, "Center hits are louder")
        XCTAssertNil(grid.pad(at: CGPoint(x: 1, y: 1)), "Outside the grid")
        grid.columns = 8
        grid.rows = 12
        XCTAssertEqual(grid.rows, 8, "At most 64 pads")
    }

    func testWaveformZoomKeepsAnchor() throws {
        try requireMetal()
        let view = LumenWaveformView(frame: CGRect(x: 0, y: 0, width: 404, height: 160))
        view.samples = Fixtures.waveformSamples
        view.zoomToFit()
        XCTAssertEqual(view.samplesPerPoint, 24_000.0 / 400, accuracy: 1e-6)
        let anchor = view.sample(atX: 150)
        view.zoom(by: 4, around: 150)
        XCTAssertEqual(view.samplesPerPoint, 15, accuracy: 1e-6)
        XCTAssertEqual(view.sample(atX: 150), anchor, accuracy: 1e-6)
        view.zoom(by: 1e6, around: 150)
        XCTAssertEqual(view.samplesPerPoint, 1.0 / 8, accuracy: 1e-9, "Zoom stops at 8 points per sample")
    }

    func testVectorscopeCorrelation() {
        let x: [Float] = (0..<512).map { Float(sin(Double($0) * 0.05)) }
        XCTAssertEqual(LumenVectorscopeView.correlation(left: x, right: x) ?? 0, 1, accuracy: 1e-5)
        XCTAssertEqual(LumenVectorscopeView.correlation(left: x, right: x.map { -$0 }) ?? 0, -1, accuracy: 1e-5)
        XCTAssertNil(LumenVectorscopeView.correlation(left: [0, 0], right: [0, 0]))
        let mono = LumenVectorscopeView.point(left: 0.5, right: 0.5)
        XCTAssertEqual(mono.x, 0, accuracy: 1e-6, "Mono plots straight up")
        XCTAssertGreaterThan(mono.y, 0)
    }

    func testStereoSourceReadsOnlyNewPairs() {
        let source = LumenStereoSource()
        source.push(left: [1, 2, 3], right: [4, 5, 6])
        let first = source.read(since: 0)
        XCTAssertEqual(first.left, [1, 2, 3])
        source.push(left: [7], right: [8])
        let second = source.read(since: first.written)
        XCTAssertEqual(second.left, [7])
        XCTAssertEqual(second.right, [8])
    }

    func testTextIsShapedAndOutlined() throws {
        let line = LumenTextLine("Hi", font: LumenFont(size: 20))
        XCTAssertEqual(line.glyphs.count, 2)
        XCTAssertGreaterThan(line.width, 10)
        XCTAssertGreaterThan(line.glyphs[1].position.x, line.glyphs[0].position.x)
        let glyph = line.glyphs[0]
        let outline = try XCTUnwrap(LumenGlyphCache.outline(font: glyph.font, glyph: glyph.key.glyph, size: 20))
        XCTAssertGreaterThanOrEqual(outline.segments.count, 4, "H has at least one closed contour")
        let space = LumenTextLine(" ", font: LumenFont(size: 20)).glyphs[0]
        XCTAssertNil(LumenGlyphCache.outline(font: space.font, glyph: space.key.glyph, size: 20), "Spaces have no outline")
    }

    /// Draws an "I" with the Metal text passes and reads the mask back.
    func testTextMaskIsDrawnOnTheGPU() throws {
        try requireMetal()
        let renderer = LumenRenderer.shared
        let line = LumenTextLine("I", font: LumenFont(size: 40, weight: 0.4))
        let mask = try XCTUnwrap(LumenGlyphCache.shared.renderMask([LumenTextDraw(line: line, x: 10, baseline: 50)],
                                                                   pixelWidth: 64, pixelHeight: 64, scale: 1))
        let buffer = try XCTUnwrap(renderer.device.makeBuffer(length: 64 * 64, options: .storageModeShared))
        let commandBuffer = try XCTUnwrap(renderer.commandQueue.makeCommandBuffer())
        let blit = try XCTUnwrap(commandBuffer.makeBlitCommandEncoder())
        blit.copy(from: mask, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: 64, height: 64, depth: 1), to: buffer, destinationOffset: 0,
                  destinationBytesPerRow: 64, destinationBytesPerImage: 64 * 64)
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let pixels = UnsafeBufferPointer(start: buffer.contents().assumingMemoryBound(to: UInt8.self), count: 64 * 64)
        let solid = pixels.filter { $0 > 200 }.count
        XCTAssertGreaterThan(solid, 60, "The stem of the I is filled")
        XCTAssertEqual(pixels[0..<(64 * 8)].filter { $0 > 0 }.count, 0, "Nothing above the cap height")
        XCTAssertEqual(pixels[(64 * 56)...].filter { $0 > 0 }.count, 0, "Nothing below the baseline")
        XCTAssertGreaterThan(LumenGlyphCache.shared.glyphCount, 0)
    }

    func testCooldownButtonWaitsAndEnds() throws {
        try requireMetal()
        let button = LumenButtonView(frame: CGRect(x: 0, y: 0, width: 200, height: 48))
        button.variant = .cooldown
        button.cooldownDuration = 10
        XCTAssertFalse(button.isCoolingDown)
        button.startCooldown()
        XCTAssertTrue(button.isCoolingDown)
        button.endCooldown()
        XCTAssertFalse(button.isCoolingDown)
    }

    func testDissolveButtonGoesAndComesBack() throws {
        try requireMetal()
        let button = LumenButtonView(frame: CGRect(x: 0, y: 0, width: 160, height: 48))
        button.variant = .dissolve
        button.reduceMotion = true
        button.dissolveRestoresAfter = nil
        button.dissolve()
        XCTAssertTrue(button.isDissolved)
        button.restore()
        XCTAssertFalse(button.isDissolved, "Back at once with reduced motion")
    }

    func testSlideConfirmsOnce() throws {
        try requireMetal()
        let slide = LumenSlideButtonView(frame: CGRect(x: 0, y: 0, width: 280, height: 52))
        var confirmations = 0
        slide.onConfirm = { confirmations += 1 }
        XCTAssertEqual(slide.progress, 0)
        slide.confirm()
        slide.confirm()
        XCTAssertTrue(slide.isConfirmed)
        XCTAssertEqual(confirmations, 1)
        XCTAssertEqual(slide.progress, 1, accuracy: 1e-9)
        slide.reset()
        XCTAssertFalse(slide.isConfirmed)
    }

    func testSplitButtonSegments() throws {
        try requireMetal()
        let button = LumenPopupButtonView(frame: CGRect(x: 0, y: 0, width: 170, height: 40))
        XCTAssertFalse(button.isSplit)
        button.primaryAction = {}
        XCTAssertTrue(button.isSplit)
        XCTAssertEqual(button.segment(atX: 20), 0, "Main action")
        XCTAssertEqual(button.segment(atX: 165), 1, "Menu arrow")
    }

    func testActionButtonLayoutAndHits() throws {
        try requireMetal()
        let button = LumenActionButtonView(frame: CGRect(x: 0, y: 0, width: 240, height: 200))
        button.items = [LumenRadialItem("A", systemImage: "a.circle"), LumenRadialItem("B", systemImage: "b.circle"),
                        LumenRadialItem("C", systemImage: "c.circle")]
        let hub = button.hubCenter
        XCTAssertEqual(button.hitTarget(at: hub), 3, "The hub")
        XCTAssertNil(button.hitTarget(at: button.itemCenter(1)), "Actions only respond while open")
        button.open()
        XCTAssertTrue(button.isOpen)
        for index in 0..<3 {
            XCTAssertLessThan(button.itemCenter(index).y, hub.y, "Actions fan out above the hub")
            XCTAssertEqual(button.hitTarget(at: button.itemCenter(index)), index)
        }
        XCTAssertEqual(button.itemCenter(1).x, hub.x, accuracy: 0.5, "The middle action is straight above")
        button.close()
        XCTAssertFalse(button.isOpen)
    }

    func testTransportPlayStopRecord() throws {
        try requireMetal()
        let transport = LumenTransportView(frame: CGRect(x: 0, y: 0, width: 200, height: 60))
        var pressed: [LumenTransportView.Kind] = []
        transport.onPress = { pressed.append($0) }
        transport.perform(.play)
        transport.perform(.record)
        XCTAssertTrue(transport.isPlaying)
        XCTAssertTrue(transport.isRecording)
        transport.perform(.stop)
        XCTAssertFalse(transport.isPlaying)
        XCTAssertFalse(transport.isRecording)
        XCTAssertEqual(pressed, [.play, .record, .stop])
        XCTAssertEqual(transport.button(at: transport.buttonCenter(2)), 2)
    }

    func testVariantSliderClampsSnapsAndSteps() throws {
        try requireMetal()
        let slider = LumenVariantSliderView(frame: CGRect(x: 0, y: 0, width: 260, height: 64))
        slider.variant = .stepped
        slider.stops = ["Off", "Low", "Mid", "High"]
        XCTAssertEqual(slider.range, 0...3)
        slider.setValue(1.7)
        XCTAssertEqual(slider.value, 2, "Stepped snaps to a stop")
        slider.setValue(9)
        XCTAssertEqual(slider.value, 3, "Clamped to the last stop")

        slider.variant = .bipolar
        slider.stops = []
        slider.range = -1...1
        slider.step = 0.25
        slider.setValue(0.3)
        XCTAssertEqual(slider.value, 0.25, accuracy: 1e-9, "Snaps to the step")
        XCTAssertEqual(slider.normalized, 0.625, accuracy: 1e-9)
        XCTAssertEqual(slider.valueAt(normalized: 0.5), 0, accuracy: 1e-9)
    }

    func testArcSliderGeometry() throws {
        try requireMetal()
        let slider = LumenVariantSliderView(frame: CGRect(x: 0, y: 0, width: 220, height: 170))
        slider.variant = .arc
        XCTAssertGreaterThan(slider.arcRadius, 40)
        XCTAssertLessThan(slider.arcCenter.y, 170)
    }

    func testCurveMath() {
        XCTAssertEqual(LumenEasing.linear.value(at: 0.3), 0.3, accuracy: 1e-4)
        XCTAssertEqual(LumenEasing.ease.value(at: 0), 0, accuracy: 1e-6)
        XCTAssertEqual(LumenEasing.ease.value(at: 1), 1, accuracy: 1e-6)
        XCTAssertGreaterThan(LumenEasing.easeOut.value(at: 0.3), 0.3, "Ease-out is ahead early on")
        XCTAssertGreaterThan((0...100).map { LumenEasing.overshoot.value(at: Double($0) / 100) }.max() ?? 0, 1,
                             "Overshoot goes past 1")

        XCTAssertEqual(LumenCurveMath.waveshape(1, drive: 3), 1, accuracy: 1e-9)
        XCTAssertEqual(LumenCurveMath.waveshape(-0.5, drive: 3), -LumenCurveMath.waveshape(0.5, drive: 3), accuracy: 1e-9)
        XCTAssertGreaterThan(LumenCurveMath.waveshape(0.3, drive: 5), 0.3, "Drive pushes small signals up")

        XCTAssertEqual(LumenCurveMath.velocity(0.5, bend: 0), 0.5, accuracy: 1e-9)
        XCTAssertGreaterThan(LumenCurveMath.velocity(0.5, bend: 0.5), 0.5, "Soft curve")
        XCTAssertLessThan(LumenCurveMath.velocity(0.5, bend: -0.5), 0.5, "Hard curve")

        XCTAssertEqual(LumenCurveMath.springResponse(0, stiffness: 200, damping: 0.4), 0, accuracy: 1e-9)
        XCTAssertEqual(LumenCurveMath.springResponse(10, stiffness: 200, damping: 0.4), 1, accuracy: 1e-3)
        let peak = (0...200).map { LumenCurveMath.springResponse(Double($0) / 100, stiffness: 200, damping: 0.3) }.max() ?? 0
        XCTAssertGreaterThan(peak, 1, "Underdamped springs overshoot")

        let lane = [LumenAutomationPoint(time: 0, value: 0), LumenAutomationPoint(time: 1, value: 1)]
        XCTAssertEqual(LumenCurveMath.automationValue(lane, at: 0.5), 0.5, accuracy: 1e-9)
        let bent = [LumenAutomationPoint(time: 0, value: 0, bend: 0.5), LumenAutomationPoint(time: 1, value: 1)]
        XCTAssertLessThan(LumenCurveMath.automationValue(bent, at: 0.5), 0.5)

        let tones = LumenToneCurves()
        XCTAssertEqual(tones.value(0.4, channel: .green), 0.4, accuracy: 1e-6, "Identity curve")
    }

    func testCurveEditorEditsPoints() throws {
        try requireMetal()
        let editor = LumenCurveEditorView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        editor.variant = .spline
        let p = CGPoint(x: 0.5, y: 0.5)
        let v = editor.viewPoint(p)
        let back = editor.normalizedPoint(v)
        XCTAssertEqual(back.x, p.x, accuracy: 1e-9)
        XCTAssertEqual(back.y, p.y, accuracy: 1e-9)
        XCTAssertLessThan(editor.viewPoint(CGPoint(x: 0, y: 1)).y, editor.viewPoint(CGPoint(x: 0, y: 0)).y, "y up")
    }

    func testTextFieldSyncsTextWithSystemField() throws {
        try requireMetal()
        let field = LumenTextFieldView(frame: CGRect(x: 0, y: 0, width: 280, height: 60))
        field.text = "abc"
        #if canImport(UIKit)
        XCTAssertEqual(field.textField.text, "abc")
        #else
        XCTAssertEqual(field.textField.stringValue, "abc")
        #endif
        XCTAssertFalse(field.hasFocus, "Not focused without a window")
    }

    func testTextFieldSecureEntryKeepsText() throws {
        try requireMetal()
        let field = LumenTextFieldView(frame: CGRect(x: 0, y: 0, width: 280, height: 60))
        field.text = "secret"
        field.isSecure = true
        #if canImport(UIKit)
        XCTAssertTrue(field.textField.isSecureTextEntry)
        XCTAssertEqual(field.textField.text, "secret")
        #else
        XCTAssertTrue(field.textField is NSSecureTextField)
        XCTAssertEqual(field.textField.stringValue, "secret")
        XCTAssertTrue(field.textField.superview === field, "The replacement field is installed")
        #endif
        field.isSecure = false
        #if canImport(AppKit) && !canImport(UIKit)
        XCTAssertFalse(field.textField is NSSecureTextField)
        #endif
    }

    func testTextFieldPlacesSystemFieldInsideChrome() throws {
        try requireMetal()
        let field = LumenTextFieldView(frame: CGRect(x: 0, y: 0, width: 280, height: 60))
        _ = try field.renderOffscreen(size: CGSize(width: 280, height: 60), settleFrames: 0)
        let frame = field.textField.frame
        XCTAssertGreaterThan(frame.width, 200)
        XCTAssertTrue(field.bounds.insetBy(dx: 5, dy: 5).contains(frame), "Text box \(frame) leaves the field")
    }

    func testEnvelopeIsClampedToLimits() throws {
        try requireMetal()
        let view = LumenEnvelopeView(frame: .zero)
        view.maxAttack = 2
        view.envelope = LumenEnvelope(attack: 10, decay: 0, sustain: 1.5, release: -1)
        XCTAssertEqual(view.envelope.attack, 2)
        XCTAssertGreaterThan(view.envelope.decay, 0, "Times never reach zero")
        XCTAssertGreaterThan(view.envelope.release, 0)
        XCTAssertEqual(view.envelope.sustain, 1)

        view.maxRelease = 0.5
        view.envelope = LumenEnvelope(release: 3)
        XCTAssertEqual(view.envelope.release, 0.5)
    }
}

/// Plain value types and data sources (no Metal needed except for sources).
final class ModelTests: XCTestCase {

    func testHSBPrimaries() {
        assertRGB(LumenHSB(hue: 0, saturation: 1, brightness: 1).rgb, 1, 0, 0)
        assertRGB(LumenHSB(hue: 1.0 / 3, saturation: 1, brightness: 1).rgb, 0, 1, 0)
        assertRGB(LumenHSB(hue: 2.0 / 3, saturation: 1, brightness: 1).rgb, 0, 0, 1)
        assertRGB(LumenHSB(hue: 1.0 / 6, saturation: 1, brightness: 1).rgb, 1, 1, 0)
    }

    func testHSBGrayAndBlack() {
        assertRGB(LumenHSB(hue: 0.4, saturation: 0, brightness: 0.5).rgb, 0.5, 0.5, 0.5)
        assertRGB(LumenHSB(hue: 0.7, saturation: 1, brightness: 0).rgb, 0, 0, 0)
    }

    func testHSBRGBAIsOpaque() {
        XCTAssertEqual(LumenHSB(hue: 0.2, saturation: 0.5, brightness: 0.5).rgba.w, 1)
    }

    func testMeterSourceVersionAdvances() {
        let source = LumenMeterSource()
        let before = source.snapshot().version
        source.push(peaks: [0.5, 0.25])
        let snapshot = source.snapshot()
        XCTAssertEqual(snapshot.version, before + 1)
        XCTAssertEqual(snapshot.peaks, [0.5, 0.25])
        XCTAssertNil(snapshot.rms)
    }

    func testMeterSourceComputesPeakAndRMS() {
        let source = LumenMeterSource()
        let samples: [Float] = [0.5, -1, 0.5, -0.5]
        samples.withUnsafeBufferPointer { source.push(channels: [$0]) }
        let snapshot = source.snapshot()
        XCTAssertEqual(snapshot.peaks.first ?? 0, 1, accuracy: 1e-6)
        let meanSquare: Float = (0.25 + 1.0 + 0.25 + 0.25) / 4
        let expectedRMS = meanSquare.squareRoot()
        XCTAssertEqual(snapshot.rms?.first ?? 0, expectedRMS, accuracy: 1e-6)
    }

    func testScopeSourceKeepsLatestData() {
        let source = LumenScopeSource()
        source.pushSpectrum([0.1, 0.2, 0.3], sampleRate: 44_100)
        source.pushWaveform([0, 1, -1])
        let snapshot = source.snapshot()
        XCTAssertEqual(snapshot.spectrum, [0.1, 0.2, 0.3])
        XCTAssertEqual(snapshot.sampleRate, 44_100)
        XCTAssertEqual(snapshot.waveform, [0, 1, -1])
        XCTAssertNil(snapshot.levels, "Pushing a spectrum clears precomputed levels")
    }

    private func assertRGB(_ c: SIMD3<Double>, _ r: Double, _ g: Double, _ b: Double,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(c.x, r, accuracy: 1e-9, "red", file: file, line: line)
        XCTAssertEqual(c.y, g, accuracy: 1e-9, "green", file: file, line: line)
        XCTAssertEqual(c.z, b, accuracy: 1e-9, "blue", file: file, line: line)
    }
}
