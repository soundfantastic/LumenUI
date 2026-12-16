import SwiftUI

/// A color as hue, saturation and brightness (all 0...1), as edited by the
/// color wheel. Keeping HSB (rather than RGB) means the hue survives when
/// saturation or brightness reach zero.
public struct LumenHSB: Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var brightness: Double

    public init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    /// sRGB components, 0...1.
    public var rgb: SIMD3<Double> {
        func channel(_ n: Double) -> Double {
            let k = (n + hue * 6).truncatingRemainder(dividingBy: 6)
            let f = min(max(min(k, 4 - k), 0), 1)
            return brightness - brightness * saturation * f
        }
        return SIMD3<Double>(channel(5), channel(3), channel(1))
    }

    /// For `LumenStyle` colors.
    public var rgba: SIMD4<Float> {
        let c = rgb
        return SIMD4<Float>(Float(c.x), Float(c.y), Float(c.z), 1)
    }

    public var color: Color {
        Color(hue: hue, saturation: saturation, brightness: brightness)
    }
}
