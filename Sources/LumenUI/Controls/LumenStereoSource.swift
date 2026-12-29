import Foundation

/// Thread-safe feed of stereo sample pairs for `LumenVectorscopeView`.
/// Push from your audio thread or tap; the view reads what arrived since
/// its last frame.
public final class LumenStereoSource: @unchecked Sendable {

    static let capacity = 8192

    let lock = NSLock()
    private var left = [Float](repeating: 0, count: capacity)
    private var right = [Float](repeating: 0, count: capacity)
    private var written = 0          // total pairs pushed

    public init() {}

    /// Interleaved or separate channels, -1...1. For the audio thread: it
    /// never waits or allocates, and returns false when a block was skipped
    /// because the lock was held.
    @discardableResult
    public func push(left l: UnsafeBufferPointer<Float>, right r: UnsafeBufferPointer<Float>) -> Bool {
        guard min(l.count, r.count) > 0 else { return true }
        guard lock.try() else { return false }
        defer { lock.unlock() }
        store(left: l, right: r)
        return true
    }

    /// Interleaved or separate channels, -1...1. It waits for the lock, so a
    /// single push is never lost; it allocates; for analysis queues and the
    /// main thread.
    public func push(left l: [Float], right r: [Float]) {
        lock.lock()
        defer { lock.unlock() }
        l.withUnsafeBufferPointer { lp in r.withUnsafeBufferPointer { rp in store(left: lp, right: rp) } }
    }

    private func store(left l: UnsafeBufferPointer<Float>, right r: UnsafeBufferPointer<Float>) {
        let n = min(l.count, r.count)
        guard n > 0 else { return }
        let start = max(n - Self.capacity, 0)
        for i in start..<n {
            let slot = (written + i - start) % Self.capacity
            left[slot] = l[i]
            right[slot] = r[i]
        }
        written += n - start
    }

    /// Pairs pushed after `since` (a previous `written` value), newest last,
    /// at most `limit`; and the new `written` value.
    func read(since: Int, limit: Int = capacity) -> (left: [Float], right: [Float], written: Int) {
        lock.lock()
        defer { lock.unlock() }
        let available = min(written - min(since, written), min(limit, Self.capacity))
        var l = [Float](repeating: 0, count: available)
        var r = [Float](repeating: 0, count: available)
        for i in 0..<available {
            let slot = (written - available + i) % Self.capacity
            l[i] = left[slot]
            r[i] = right[slot]
        }
        return (l, r, written)
    }
}
