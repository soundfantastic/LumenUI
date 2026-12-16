import XCTest
import Metal
import CoreGraphics
import ImageIO
@testable import LumenUI

/// Reference images for rendered controls.
///
/// References live in `Tests/LumenUITests/__Snapshots__/<platform>-<GPU>/`,
/// because different GPUs (and the simulator) rasterise slightly differently.
/// A missing reference is recorded and the test is skipped; commit the new
/// PNGs. To re-record after an intended visual change, set the environment
/// variable `LUMEN_RECORD_SNAPSHOTS=1` in the test scheme (or
/// `TEST_RUNNER_LUMEN_RECORD_SNAPSHOTS=1` for xcodebuild).
enum Snapshots {

    /// A pixel counts as different when any channel differs by more than this.
    static let channelTolerance = 3
    /// The test fails when more than this fraction of pixels differ.
    static let allowedDifferentFraction = 0.002

    static var folderName: String {
        #if os(iOS) && targetEnvironment(simulator)
        let platform = "iOS-Simulator"
        #elseif os(iOS)
        let platform = "iOS"
        #else
        let platform = "macOS"
        #endif
        let gpu = MTLCreateSystemDefaultDevice()?.name ?? "NoGPU"
        let cleaned = gpu.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return platform + "-" + String(cleaned)
    }

    static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // Support
            .deletingLastPathComponent()      // LumenUITests
            .appendingPathComponent("__Snapshots__")
            .appendingPathComponent(folderName)
    }

    static var isRecording: Bool {
        ProcessInfo.processInfo.environment["LUMEN_RECORD_SNAPSHOTS"] == "1"
    }

    static func assertMatches(_ image: LumenRenderedImage,
                              named name: String,
                              in testCase: XCTestCase,
                              file: StaticString = #filePath,
                              line: UInt = #line) throws {
        let url = directory.appendingPathComponent(name + ".png")

        guard !isRecording, FileManager.default.fileExists(atPath: url.path) else {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            guard let data = image.pngData() else {
                XCTFail("Could not encode \(name) as PNG", file: file, line: line)
                return
            }
            try data.write(to: url)
            throw XCTSkip("Recorded reference \(folderName)/\(name).png")
        }

        guard let reference = loadPixels(url: url) else {
            XCTFail("Could not read reference \(url.path)", file: file, line: line)
            return
        }
        guard reference.width == image.width, reference.height == image.height else {
            XCTFail("\(name): size \(image.width)x\(image.height) differs from reference "
                    + "\(reference.width)x\(reference.height)", file: file, line: line)
            attach(image, name: "\(name) actual", to: testCase)
            return
        }

        var different = 0
        var diff = [UInt8](repeating: 0, count: image.pixels.count)
        for y in 0..<image.height {
            for x in 0..<image.width {
                let a = y * image.bytesPerRow + x * 4
                let b = y * reference.bytesPerRow + x * 4
                var worst = 0
                for c in 0..<4 {
                    worst = max(worst, abs(Int(image.pixels[a + c]) - Int(reference.pixels[b + c])))
                }
                if worst > channelTolerance {
                    different += 1
                    diff[a + 2] = 255   // red, opaque
                    diff[a + 3] = 255
                }
            }
        }

        let fraction = Double(different) / Double(image.width * image.height)
        if fraction > allowedDifferentFraction {
            XCTFail(String(format: "%@: %.2f%% of pixels differ from the reference (allowed %.2f%%)",
                           name, fraction * 100, allowedDifferentFraction * 100),
                    file: file, line: line)
            attach(image, name: "\(name) actual", to: testCase)
            attach(reference, name: "\(name) reference", to: testCase)
            attach(LumenRenderedImage(width: image.width, height: image.height,
                                      bytesPerRow: image.bytesPerRow, pixels: diff, gpuTime: 0),
                   name: "\(name) difference", to: testCase)
        }
    }

    static func attach(_ image: LumenRenderedImage, name: String, to testCase: XCTestCase) {
        guard let data = image.pngData() else { return }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        testCase.add(attachment)
    }

    /// Decodes a PNG into the same BGRA premultiplied layout the renderer produces.
    private static func loadPixels(url: URL) -> LumenRenderedImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                          space: space, bitmapInfo: info) else { return false }
            context.setBlendMode(.copy)
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        return LumenRenderedImage(width: width, height: height, bytesPerRow: bytesPerRow,
                                  pixels: pixels, gpuTime: 0)
    }
}
