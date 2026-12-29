import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class RegisterTests: XCTestCase {

    /// A kernel registered later replaces one that was already used.
    func testRegisteringReplacesComputeKernels() throws {
        try requireMetal()
        let renderer = LumenRenderer.shared
        func source(_ value: Int) -> String {
            """
            #include <metal_stdlib>
            using namespace metal;
            kernel void lumen_test_replaced_kernel(device int *out [[buffer(0)]],
                                                   uint id [[thread_position_in_grid]]) { out[id] = \(value); }
            """
        }
        func run() throws -> Int32 {
            let pipeline = try renderer.computePipeline("lumen_test_replaced_kernel")
            let buffer = try XCTUnwrap(renderer.device.makeBuffer(length: 16, options: .storageModeShared))
            let commands = try XCTUnwrap(renderer.commandQueue.makeCommandBuffer())
            let encoder = try XCTUnwrap(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(buffer, offset: 0, index: 0)
            encoder.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1),
                                         threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            return buffer.contents().load(as: Int32.self)
        }
        try renderer.registerLibrary(source: source(1))
        XCTAssertEqual(try run(), 1)
        try renderer.registerLibrary(source: source(2))
        XCTAssertEqual(try run(), 2, "The first kernel is still cached")
    }

    /// Text still renders after a library was registered.
    func testTextSurvivesRegistering() throws {
        try requireMetal()
        LumenGlyphCache.shared.invalidate()
        XCTAssertEqual(LumenGlyphCache.shared.glyphCount, 0)
        let drawn = LumenGlyphCache.shared.masksDrawn
        let mask = LumenTextMask()
        mask.update(text: "Gain", fontSize: 14, scale: 2)
        XCTAssertNotNil(mask.texture)
        XCTAssertGreaterThan(LumenGlyphCache.shared.glyphCount, 0)
        XCTAssertEqual(LumenGlyphCache.shared.masksDrawn, drawn + 1)
    }
}
