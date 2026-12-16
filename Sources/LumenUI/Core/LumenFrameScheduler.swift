import Foundation
import Metal
import QuartzCore
import os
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

    /// Intervals for Instruments (os_signpost): one "Frame" per display-link
    /// tick, one "View" per control encoded in it.
    static let signposter = OSSignposter(subsystem: "LumenUI", category: "Rendering")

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

        let signposter = Self.signposter
        let measuring = LumenDiagnostics.isEnabled
        let cpuStart = measuring ? CACurrentMediaTime() : 0
        let frameInterval = signposter.beginInterval("Frame", id: signposter.makeSignpostID(),
                                                     "\(views.count) views")

        let time = link.timestamp
        for view in views {
            let shader = view.fragmentFunctionName
            let viewInterval = signposter.beginInterval("View", id: signposter.makeSignpostID(),
                                                        "\(shader, privacy: .public)")
            if view.encodeFrame(into: commandBuffer, time: time) {
                pending[ObjectIdentifier(view)] = WeakView(view: view)
            }
            signposter.endInterval("View", viewInterval)
        }

        if measuring {
            commandBuffer.addCompletedHandler { buffer in
                let gpu = buffer.gpuEndTime - buffer.gpuStartTime
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { LumenDiagnostics.recordGPU(seconds: gpu) }
                }
            }
        }
        commandBuffer.commit()
        signposter.endInterval("Frame", frameInterval)

        if measuring {
            let now = CACurrentMediaTime()
            LumenDiagnostics.recordFrame(views: views.count, cpuSeconds: now - cpuStart, now: now)
        }

        if pending.isEmpty {
            link.isPaused = true
        }
    }
}
