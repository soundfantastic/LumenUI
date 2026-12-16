import Foundation

/// Text placed around a knob.
public enum LumenKnobLabels: Equatable, Sendable {
    /// No labels.
    case none
    /// Numbers generated from the range. `count` defaults to the knob's
    /// steps, or 5 for a continuous knob. `format` is a printf-style format.
    case values(count: Int? = nil, format: String = "%g")
    /// Your own texts, spread evenly over the sweep (e.g. option names).
    case custom([String])
}
