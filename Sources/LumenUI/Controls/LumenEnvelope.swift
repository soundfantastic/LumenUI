import Foundation

/// ADSR envelope edited by `LumenEnvelopeView` / `LumenEnvelopeEditor`.
public struct LumenEnvelope: Equatable, Sendable {
    /// Seconds.
    public var attack: Double
    /// Seconds.
    public var decay: Double
    /// Level 0...1.
    public var sustain: Double
    /// Seconds.
    public var release: Double

    public init(attack: Double = 0.02, decay: Double = 0.3, sustain: Double = 0.65, release: Double = 0.8) {
        self.attack = attack
        self.decay = decay
        self.sustain = sustain
        self.release = release
    }

    public enum Stage: Equatable, Sendable {
        case attack, decay, sustain, release
    }

    /// Where a playing note is: a stage and the progress 0...1 through it.
    /// For `.sustain`, progress just moves the dot along the plateau.
    public struct Playhead: Equatable, Sendable {
        public var stage: Stage
        public var progress: Double

        public init(stage: Stage, progress: Double) {
            self.stage = stage
            self.progress = progress
        }
    }
}
