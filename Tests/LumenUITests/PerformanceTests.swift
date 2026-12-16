import XCTest
import Metal
@testable import LumenUI

/// Rendering cost. Run in Release for representative CPU numbers
/// (Product > Perform Action > Test Without Building after a Release build,
/// or `-configuration Release` with xcodebuild); GPU numbers do not depend on it.
@MainActor
final class PerformanceTests: XCTestCase {

    /// GPU time of one frame per control at a typical size, as a table in
    /// the test log and as an attachment. No pass/fail threshold: GPUs differ
    /// too much. Compare runs on the same machine.
    func testGPUTimePerControl() throws {
        try requireMetal()
        let iterations = 30
        var rows: [(String, Double, Double)] = []

        for fixture in Fixtures.all {
            let view = fixture.make()
            _ = try view.renderOffscreen(size: fixture.size, scale: 3)   // warm up pipeline, textures
            var times: [Double] = []
            for i in 0..<iterations {
                let image = try view.renderOffscreen(size: fixture.size, scale: 3,
                                                     time: 100 + Double(i) / 60, settleFrames: 0)
                times.append(image.gpuTime * 1000)
            }
            times.sort()
            rows.append((fixture.name, times[times.count / 2], times[times.count * 9 / 10]))
        }

        let device = MTLCreateSystemDefaultDevice()?.name ?? "?"
        var report = "GPU time per frame at 3x, \(device)\n"
        report += "control".padding(toLength: 18, withPad: " ", startingAt: 0) + "  median ms   p90 ms\n"
        for (name, median, p90) in rows {
            report += name.padding(toLength: 18, withPad: " ", startingAt: 0)
                + String(format: "  %9.3f  %7.3f\n", median, p90)
        }
        print(report)

        let attachment = XCTAttachment(string: report)
        attachment.name = "GPU time per control"
        attachment.lifetime = .keepAlways
        add(attachment)

        for (name, median, _) in rows {
            XCTAssertGreaterThan(median, 0, "\(name): no GPU time recorded")
        }
    }

    /// Main-thread cost of a screen full of controls: animation updates plus
    /// encoding, for 100 views in one command buffer (like the frame scheduler).
    func testEncodingManyControls() throws {
        try requireMetal()
        let renderer = LumenRenderer.shared
        let fixtures = Fixtures.all
        let views = (0..<100).map { index -> (LumenControlView, CGSize) in
            let fixture = fixtures[index % fixtures.count]
            return (fixture.make(), fixture.size)
        }

        var targets: [MTLTexture] = []
        var pipelines: [MTLRenderPipelineState] = []
        for (view, size) in views {
            _ = try view.renderOffscreen(size: size, settleFrames: 0)   // layout, drawable size, caches
            let pixel = view.metalLayer.drawableSize
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                      width: Int(pixel.width),
                                                                      height: Int(pixel.height),
                                                                      mipmapped: false)
            descriptor.usage = [.renderTarget]
            descriptor.storageMode = .private
            targets.append(try XCTUnwrap(renderer.device.makeTexture(descriptor: descriptor)))
            pipelines.append(try renderer.pipeline(fragment: view.fragmentFunctionName, pixelFormat: .bgra8Unorm))
        }

        var time: CFTimeInterval = 100
        let options = XCTMeasureOptions()
        options.iterationCount = 10
        measure(metrics: [XCTClockMetric(), XCTCPUMetric()], options: options) {
            for _ in 0..<10 {
                time += 1.0 / 60
                guard let commandBuffer = renderer.commandQueue.makeCommandBuffer() else { return }
                for (index, (view, _)) in views.enumerated() {
                    _ = view.advanceAnimations(time: time)
                    _ = view.encodePass(into: commandBuffer, target: targets[index],
                                        pipeline: pipelines[index], time: time)
                }
                commandBuffer.commit()
                commandBuffer.waitUntilCompleted()
            }
        }
    }

    /// Text-heavy controls rebuild their label textures when the size changes.
    func testResizeCost() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: .zero)
        knob.reduceMotion = true
        knob.labels = .values(count: 11)
        var side: CGFloat = 80
        measure(metrics: [XCTClockMetric()]) {
            for _ in 0..<20 {
                side = side >= 200 ? 80 : side + 6
                _ = try? knob.renderOffscreen(size: CGSize(width: side, height: side), settleFrames: 0)
            }
        }
    }
}
