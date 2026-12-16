import Foundation
import Metal
import QuartzCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A single display link drives every Lumen view.
/// Views ask for a frame when their state changes; all requested views are
/// encoded into one command buffer, and the link pauses when nothing animates.
@MainActor
final class LumenFrameScheduler: NSObject {
    static let shared = LumenFrameScheduler()

    private struct WeakView {
        weak var view: LumenMetalView?
    }

    private var pending: [ObjectIdentifier: WeakView] = [:]
    private var displayLink: CADisplayLink?

    func request(_ view: LumenMetalView) {
        pending[ObjectIdentifier(view)] = WeakView(view: view)
        startIfNeeded()
    }

    private func startIfNeeded() {
        if displayLink == nil {
            #if canImport(UIKit)
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            #else
            guard let screen = NSScreen.main else { return }
            let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
            #endif
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        displayLink?.isPaused = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        let views = pending.values.compactMap(\.view)
        pending.removeAll()

        guard !views.isEmpty else {
            link.isPaused = true
            return
        }
        guard let commandBuffer = LumenRenderer.shared.commandQueue.makeCommandBuffer() else {
            return
        }
        commandBuffer.label = "Lumen.frame"

        let time = link.timestamp
        for view in views where view.encodeFrame(into: commandBuffer, time: time) {
            pending[ObjectIdentifier(view)] = WeakView(view: view)
        }
        commandBuffer.commit()

        if pending.isEmpty {
            link.isPaused = true
        }
    }
}
