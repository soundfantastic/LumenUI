import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

final class StereoSourceTests: XCTestCase {

    func testPointerPushNeverWaits() {
        let source = LumenStereoSource()
        let l: [Float] = [1, 2], r: [Float] = [3, 4]
        func push() -> Bool {
            l.withUnsafeBufferPointer { lp in r.withUnsafeBufferPointer { rp in source.push(left: lp, right: rp) } }
        }
        source.lock.lock()
        XCTAssertFalse(push())
        source.lock.unlock()
        XCTAssertEqual(source.read(since: 0).written, 0)
        XCTAssertTrue(push())
        XCTAssertEqual(source.read(since: 0).left, l)
        XCTAssertEqual(source.read(since: 0).right, r)
    }

    func testKeepsTheNewestPairs() {
        let source = LumenStereoSource()
        let long = (0..<10_000).map { Float($0) }
        source.push(left: long, right: long)
        let block = source.read(since: 0)
        XCTAssertEqual(block.left.count, LumenStereoSource.capacity)
        XCTAssertEqual(block.left.last, 9999)
    }
}
