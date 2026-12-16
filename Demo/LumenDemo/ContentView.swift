import SwiftUI
import LumenUI

struct ContentView: View {
    @State private var gain = 0.5
    @State private var drive = 0.7
    @State private var mix = 0.3

    @State private var mode = 1.0
    @State private var octave = 0.0
    @State private var level = 5.0

    @State private var size: Double = 96
    @State private var enabled = true
    @State private var isEditing = false
    @State private var showGrid = false
    @State private var gridValues = Array(repeating: 0.5, count: 24)

    private let gridStyles: [LumenStyle] = [.default, .ember, .neon]

    var body: some View {
        VStack(spacing: 28) {
            HStack(spacing: 28) {
                knob("Gain", value: $gain, style: .default)
                knob("Drive", value: $drive, style: .ember)
                knob("Mix", value: $mix, style: .neon)
            }
            .disabled(!enabled)

            HStack(spacing: 12) {
                labeledKnob("Mode", value: $mode, in: 0...3, steps: 4,
                            labels: .custom(["Off", "Low", "Mid", "High"]), style: .neon)
                labeledKnob("Octave", value: $octave, in: -2...2, steps: 5,
                            labels: .values(format: "%+.0f"), style: .ember)
                labeledKnob("Level", value: $level, in: 0...10, steps: nil,
                            labels: .values(count: 6, format: "%.0f"), style: .default)
            }
            .disabled(!enabled)

            VStack(alignment: .leading, spacing: 12) {
                Toggle("Enabled", isOn: $enabled)

                HStack {
                    Text("Size")
                    Slider(value: $size, in: 40...200)
                    Text("\(Int(size)) pt")
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }

                Toggle("Stress grid (24 knobs)", isOn: $showGrid)

                Text(isEditing ? "Editing…" : "Idle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 420)

            if showGrid {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 10), count: 6),
                          spacing: 10) {
                    ForEach(gridValues.indices, id: \.self) { index in
                        LumenKnob("Knob \(index + 1)", value: $gridValues[index], defaultValue: 0.5)
                            .frame(width: 44, height: 44)
                            .lumenStyle(gridStyles[index % gridStyles.count])
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.08))
        .preferredColorScheme(.dark)
    }

    private func knob(_ title: String, value: Binding<Double>, style: LumenStyle) -> some View {
        VStack(spacing: 10) {
            LumenKnob(title, value: value, defaultValue: 0.5) { isEditing = $0 }
                .frame(width: size, height: size)
                .lumenStyle(style)
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.caption.monospacedDigit())
        }
    }

    private func labeledKnob(_ title: String,
                             value: Binding<Double>,
                             in range: ClosedRange<Double>,
                             steps: Int?,
                             labels: LumenKnobLabels,
                             style: LumenStyle) -> some View {
        VStack(spacing: 6) {
            LumenKnob(title, value: value, in: range,
                      defaultValue: range.lowerBound, steps: steps, labels: labels) { isEditing = $0 }
                .frame(width: 100, height: 100)
                .lumenStyle(style)
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.caption.monospacedDigit())
        }
    }
}

#Preview {
    ContentView()
}
