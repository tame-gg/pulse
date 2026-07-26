import SwiftUI
import AppKit

struct FanCurveEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var profile: FanCurveProfile
    let onSave: (FanCurveProfile) -> Void

    init(profile: FanCurveProfile, onSave: @escaping (FanCurveProfile) -> Void) {
        _profile = State(initialValue: profile)
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Fan Curve")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    onSave(profile)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }

            TextField("Profile name", text: $profile.name)
                .textFieldStyle(.roundedBorder)

            FanCurveCanvas(points: $profile.points)
                .frame(height: 260)
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )

            List {
                ForEach($profile.points) { $point in
                    HStack {
                        Text("Temp")
                        Slider(value: $point.temperatureCelsius, in: 20...100, step: 1)
                        Text("\(Int(point.temperatureCelsius))°C")
                            .frame(width: 44, alignment: .trailing)
                            .monospacedDigit()
                        Text("RPM")
                        Slider(value: $point.rpm, in: 800...8000, step: 50)
                        Text("\(Int(point.rpm))")
                            .frame(width: 52, alignment: .trailing)
                            .monospacedDigit()
                    }
                }
                .onDelete { profile.points.remove(atOffsets: $0) }
            }
            .frame(minHeight: 160)

            HStack {
                Button("Add Point") {
                    profile.points.append(
                        FanCurvePoint(temperatureCelsius: 70, rpm: 3500)
                    )
                    profile.points.sort { $0.temperatureCelsius < $1.temperatureCelsius }
                }
                Spacer()
            }
        }
        .padding(20)
        .frame(width: 560, height: 560)
    }
}

struct FanCurveCanvas: View {
    @Binding var points: [FanCurvePoint]

    private let tempRange: ClosedRange<Double> = 20...100
    private let rpmRange: ClosedRange<Double> = 800...8000

    var body: some View {
        GeometryReader { geo in
            let sorted = points.sorted { $0.temperatureCelsius < $1.temperatureCelsius }
            ZStack {
                grid(in: geo.size)

                Path { path in
                    guard let first = sorted.first else { return }
                    path.move(to: position(for: first, in: geo.size))
                    for point in sorted.dropFirst() {
                        path.addLine(to: position(for: point, in: geo.size))
                    }
                }
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                ForEach(sorted) { point in
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 12, height: 12)
                        .position(position(for: point, in: geo.size))
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    update(pointID: point.id, location: value.location, in: geo.size)
                                }
                        )
                }

                axisLabels(in: geo.size)
            }
        }
    }

    private func grid(in size: CGSize) -> some View {
        Path { path in
            for i in 0...4 {
                let x = size.width * CGFloat(i) / 4
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                let y = size.height * CGFloat(i) / 4
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
        }
        .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
    }

    private func axisLabels(in size: CGSize) -> some View {
        VStack {
            HStack {
                Text("RPM")
                Spacer()
                Text("Temperature →")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            Spacer()
            HStack {
                Text("\(Int(rpmRange.lowerBound))")
                Spacer()
                Text("\(Int(tempRange.lowerBound))°C")
                Spacer()
                Text("\(Int(tempRange.upperBound))°C")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(4)
    }

    private func position(for point: FanCurvePoint, in size: CGSize) -> CGPoint {
        let tx = (point.temperatureCelsius - tempRange.lowerBound) / (tempRange.upperBound - tempRange.lowerBound)
        let ty = (point.rpm - rpmRange.lowerBound) / (rpmRange.upperBound - rpmRange.lowerBound)
        return CGPoint(
            x: CGFloat(tx) * size.width,
            y: size.height - CGFloat(ty) * size.height
        )
    }

    private func update(pointID: UUID, location: CGPoint, in size: CGSize) {
        guard let index = points.firstIndex(where: { $0.id == pointID }) else { return }
        let tx = min(1, max(0, location.x / size.width))
        let ty = min(1, max(0, 1 - location.y / size.height))
        points[index].temperatureCelsius = tempRange.lowerBound + Double(tx) * (tempRange.upperBound - tempRange.lowerBound)
        points[index].rpm = rpmRange.lowerBound + Double(ty) * (rpmRange.upperBound - rpmRange.lowerBound)
    }
}
