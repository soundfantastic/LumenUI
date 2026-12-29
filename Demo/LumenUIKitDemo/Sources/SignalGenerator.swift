import Dispatch
import Foundation

/// Stands in for an audio engine: about 94 times a second it renders 512
/// stereo samples on its own queue and hands them to `onBlock` as pointers,
/// the way an audio callback does.
final class SignalGenerator: @unchecked Sendable {
    typealias Block = @Sendable (_ left: UnsafeBufferPointer<Float>, _ right: UnsafeBufferPointer<Float>) -> Void

    private let queue = DispatchQueue(label: "art.polytonic.LumenUIKitDemo.signal", qos: .userInitiated)
    private let frames = 512
    private let sampleRate = 48_000.0
    private let left: UnsafeMutableBufferPointer<Float>
    private let right: UnsafeMutableBufferPointer<Float>
    private let onBlock: Block
    private var timer: DispatchSourceTimer?
    private var position = 0

    init(onBlock: @escaping Block) {
        self.onBlock = onBlock
        left = .allocate(capacity: frames)
        right = .allocate(capacity: frames)
        left.initialize(repeating: 0)
        right.initialize(repeating: 0)
    }

    deinit {
        timer?.cancel()
        left.deallocate()
        right.deallocate()
    }

    func start() {
        queue.async { [weak self] in
            guard let self, self.timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: Double(self.frames) / self.sampleRate)
            timer.setEventHandler { [weak self] in self?.render() }
            self.timer = timer
            timer.resume()
        }
    }

    /// After the last block that is already running, `onBlock` is not called again.
    func stop() {
        queue.async { [weak self] in
            self?.timer?.cancel()
            self?.timer = nil
        }
    }

    private func render() {
        for i in 0..<frames {
            let t = Double(position + i) / sampleRate
            let swell = 0.35 + 0.3 * sin(2 * .pi * 0.4 * t)
            let low = sin(2 * .pi * 187.5 * t)
            let high = 0.4 * sin(2 * .pi * 281.25 * t + 1.5 * sin(2 * .pi * 0.2 * t))
            left[i] = Float(swell * (low + high) * 0.6)
            right[i] = Float(swell * (low - high) * 0.6)
        }
        position += frames
        onBlock(UnsafeBufferPointer(left), UnsafeBufferPointer(right))
    }
}