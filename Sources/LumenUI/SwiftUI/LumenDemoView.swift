#if DEBUG
import SwiftUI

struct LumenDemoView: View {
    @State private var gain = 0.5
    @State private var drive = 0.7
    @State private var mix = 0.3

    var body: some View {
        HStack(spacing: 32) {
            knob("Gain", value: $gain, style: .default)
            knob("Drive", value: $drive, style: .ember)
            knob("Mix", value: $mix, style: .neon)
        }
        .padding(40)
        .background(Color(white: 0.08))
    }

    private func knob(_ title: String, value: Binding<Double>, style: LumenStyle) -> some View {
        VStack(spacing: 10) {
            LumenKnob(title, value: value, defaultValue: 0.5)
                .frame(width: 96, height: 96)
                .lumenStyle(style)
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white)
        }
    }
}

#Preview {
    LumenDemoView()
}
#endif
