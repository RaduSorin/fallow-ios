import SwiftUI
import WatchKit

/// The anger wheel on the wrist: spin, then do the one small thing it stops on. The slices come
/// with the iPhone's snapshot (the person's own) or are the starter ones.
struct WatchWheelView: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0
    @State private var chosen: Int?
    @State private var spinning = false

    private var slices: [String] { AngerWheel.slices(model.snapshot?.wheel) }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ZStack(alignment: .top) {
                    WatchWheelDisc(count: slices.count, highlighted: spinning ? nil : chosen)
                        .rotationEffect(.degrees(angle))
                        .frame(width: 110, height: 110)
                        .padding(.top, 8)
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.caption)
                        .foregroundStyle(WatchPalette.ink)
                }
                .accessibilityHidden(true)

                if let chosen, !spinning, chosen < slices.count {
                    Text(slices[chosen])
                        .font(.system(.headline, design: .serif))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(WatchPalette.ink)
                }

                Button(action: spin) {
                    Label("Spin", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .tint(WatchPalette.mossDeep)
                .disabled(spinning)
                .handGestureShortcut(.primaryAction)

                ForEach(slices.indices, id: \.self) { index in
                    Button {
                        chosen = index
                    } label: {
                        Text(slices[index])
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .navigationTitle(Text("Anger wheel"))
    }

    private func spin() {
        let next = AngerWheel.spin(from: angle, count: slices.count, avoiding: chosen)
        spinning = true
        chosen = next.index
        withAnimation(.timingCurve(0.15, 0.8, 0.25, 1, duration: reduceMotion ? 0.2 : 2.2)) {
            angle = reduceMotion ? next.angle - 360 * 4 : next.angle
        } completion: {
            spinning = false
            WKInterfaceDevice.current().play(.success)
        }
    }
}

private struct WatchWheelDisc: View {
    let count: Int
    var highlighted: Int?

    var body: some View {
        Canvas { context, size in
            let n = max(count, 1)
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let step = 2 * Double.pi / Double(n)
            for index in 0..<n {
                let start = -Double.pi / 2 + Double(index) * step
                var path = Path()
                path.move(to: center)
                path.addArc(center: center, radius: radius, startAngle: .radians(start), endAngle: .radians(start + step), clockwise: false)
                path.closeSubpath()
                let fill = index == highlighted ? WatchPalette.moss : (index.isMultiple(of: 2) ? WatchPalette.mossDeep : WatchPalette.card)
                context.fill(path, with: .color(fill))
                context.stroke(path, with: .color(.black), lineWidth: 1.5)
            }
        }
    }
}
