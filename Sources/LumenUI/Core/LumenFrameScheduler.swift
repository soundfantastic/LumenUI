import Foundation
import Metal
import QuartzCore
import os
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Every screen drives its own display link.
/// Views ask for a frame when their state changes; each screen encodes the views
/// waiting on it into one command buffer, and its link pauses when nothing animates.
@MainActor
final class LumenFrameScheduler: NSObject {
    static let shared = LumenFrameScheduler()

    /// Intervals for Instruments (os_signpost): one "Frame" per display-link
    /// tick, one "View" per control encoded in it.
    static let signposter = OSSignposter(subsystem: "LumenUI", category: "Rendering")

    private struct WeakView {
        weak var view: LumenMetalView?
    }

    private final class ScreenQueue {
        var pending: [ObjectIdentifier: WeakView] = [:]
        var link: CADisplayLink?
    }

    private var queues: [UInt32: ScreenQueue] = [:]

    /// Views waiting for a frame, for tests.
    var pendingCount: Int { queues.values.reduce(0) { $0 + $1.pending.count } }

    #if canImport(AppKit) && !canImport(UIKit)
    override init() {
        super.init()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
    }

    /// The screen a view draws on, or 0 when there is none.
    func screenID(for view: LumenMetalView) -> UInt32 {
        guard let screen = view.window?.screen ?? NSScreen.main,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return 0
        }
        return number.uint32Value
    }

    /// Re-queues every pending view after the screens changed: a link of a
    /// disconnected screen never fires again.
    @objc func screensChanged() {
        var views: [LumenMetalView] = []
        for queue in queues.values {
            for weak in queue.pending.values {
                if let view = weak.view { views.append(view) }
            }
            queue.link?.invalidate()
        }
        queues = [:]
        for view in views {
            request(view)
        }
    }
    #endif

    func request(_ view: LumenMetalView) {
        let id = ObjectIdentifier(view)
        for key in queues.keys {
            queues[key]?.pending.removeValue(forKey: id)
        }
        #if canImport(UIKit)
        let screenID: UInt32 = 0
        #else
        let screenID = screenID(for: view)
        #endif
        let queue = queues[screenID] ?? ScreenQueue()
        queues[screenID] = queue
        queue.pending[id] = WeakView(view: view)
        start(queue, screenID: screenID)
    }

    private func start(_ queue: ScreenQueue, screenID: UInt32) {
        if let link = queue.link {
            link.isPaused = false
            return
        }
        #if canImport(UIKit)
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        #else
        guard let screen = NSScreen.screens.first(where: { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            return number?.uint32Value == screenID
        }) ?? NSScreen.main else { return }
        let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
        #endif
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        queue.link = link
        link.isPaused = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let queue = queues.first(where: { $0.value.link === link })?.value else {
            link.invalidate()
            return
        }
        let views = queue.pending.values.compactMap(\.view)
        queue.pending.removeAll()

        guard !views.isEmpty else {
            link.isPaused = true
            return
        }

        var commandBuffer: MTLCommandBuffer?
        var drawn = 0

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
            guard view.canRender else {
                signposter.endInterval("View", viewInterval)
                continue
            }
            let step = view.stepFrame(time: time)
            var again = step.wantsMore
            if step.needsDraw {
                if commandBuffer == nil {
                    commandBuffer = LumenRenderer.shared.commandQueue.makeCommandBuffer()
                    commandBuffer?.label = "Lumen.frame"
                }
                if let commandBuffer {
                    switch view.encodeFrame(into: commandBuffer, time: time) {
                    case .drawn: drawn += 1
                    case .noDrawable: again = true
                    case .failed: again = false
                    }
                } else {
                    again = true
                }
            }
            if again { request(view) }
            signposter.endInterval("View", viewInterval)
        }

        if let commandBuffer {
            if measuring {
                commandBuffer.addCompletedHandler { buffer in
                    let gpu = buffer.gpuEndTime - buffer.gpuStartTime
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { LumenDiagnostics.recordGPU(seconds: gpu) }
                    }
                }
            }
            commandBuffer.commit()
        }
        signposter.endInterval("Frame", frameInterval)

        if measuring && drawn > 0 {
            let now = CACurrentMediaTime()
            LumenDiagnostics.recordFrame(views: drawn, cpuSeconds: now - cpuStart, now: now)
        }

        if queue.pending.isEmpty {
            link.isPaused = true
        }
    }
}