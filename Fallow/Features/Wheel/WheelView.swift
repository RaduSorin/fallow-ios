import SwiftUI

/// Whether the anger wheel is on screen. Like "Two minutes", it opens over everything without
/// Face ID: it shows only its slices, which are kept outside the vault.
@MainActor
@Observable
final class WheelCenter {
    static let shared = WheelCenter()
    var isShowing = false
}

/// The anger wheel: for when everything is too much. Spin it and do the one small thing it
/// stops on, or pick one yourself from the list under it.
struct WheelView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Vault.self) private var vault
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The wheel grows with larger text, as far as the screen allows.
    @ScaledMetric(relativeTo: .body) private var discSize: CGFloat = 300

    @State private var angle: Double = 0
    @State private var chosen: Int?
    @State private var spinning = false
    @State private var spins = 0

    private var slices: [String] {
        AngerWheel.slices(vault.contents?.wheel ?? SharedStore.readSnapshot()?.wheel)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Text("When it is all too much, you do not have to solve it. Do one small thing first.")
                        .font(.notebookTitle(.body).italic())
                        .foregroundStyle(Theme.moss)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)

                    ZStack(alignment: .top) {
                        WheelDisc(slices: slices, highlighted: spinning ? nil : chosen)
                            .rotationEffect(.degrees(angle))
                            .frame(width: min(discSize, 350), height: min(discSize, 350))
                            .padding(.top, 14)
                        Image(systemName: "arrowtriangle.down.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.ink)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Anger wheel"))
                    .accessibilityValue(chosen.map { Text(slices[min($0, slices.count - 1)]) } ?? Text(verbatim: ""))
                    .sensoryFeedback(.success, trigger: spins)

                    Button(action: spin) {
                        Label { Text("Spin") } icon: { Image(systemName: "arrow.clockwise") }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.fallowPrimary)
                    .controlSize(.large)
                    .disabled(spinning)

                    if let chosen, !spinning, chosen < slices.count {
                        NotebookCard {
                            SpecimenLabel(text: "Now")
                            Text(slices[chosen])
                                .font(.notebookTitle(.title2))
                            Text("Then see how you feel. You can spin again.")
                                .foregroundStyle(Theme.inkMuted)
                            Button {
                                dismiss()
                                // After this cover has gone, so the two do not collide.
                                Task {
                                    try? await Task.sleep(for: .milliseconds(500))
                                    PauseCenter.shared.isShowing = true
                                }
                            } label: {
                                Label { Text("Breathe for two minutes") } icon: { Image(systemName: "wind") }
                            }
                            .buttonStyle(.fallowSecondary)
                        }
                        .transition(.opacity)
                    }

                    NotebookCard {
                        SpecimenLabel(text: "Or choose one")
                        ForEach(slices.indices, id: \.self) { index in
                            Button {
                                chosen = index
                            } label: {
                                HStack {
                                    Text(slices[index]).foregroundStyle(Theme.ink)
                                    Spacer()
                                    if chosen == index && !spinning {
                                        Image(systemName: "checkmark").foregroundStyle(Theme.moss)
                                    }
                                }
                                .frame(minHeight: 36)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(chosen == index ? .isSelected : [])
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.paper)
            .navigationTitle(Text("Anger wheel"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
            }
        }
    }

    private func spin() {
        let next = AngerWheel.spin(from: angle, count: slices.count, avoiding: chosen)
        spinning = true
        chosen = next.index
        let duration = reduceMotion ? 0.2 : 2.6
        withAnimation(.timingCurve(0.15, 0.8, 0.25, 1, duration: duration)) {
            angle = reduceMotion ? next.angle - 360 * 4 : next.angle
        } completion: {
            spinning = false
            spins += 1
        }
    }
}

/// The wheel itself: alternating moss and sage slices, each with its words along the radius.
struct WheelDisc: View {
    let slices: [String]
    var highlighted: Int?
    /// The words follow the iPhone's text size, up to what still fits in a slice.
    @ScaledMetric(relativeTo: .caption) private var labelSize: CGFloat = 11.5

    var body: some View {
        let fontSize = min(labelSize * (slices.count > 10 ? 0.87 : 1), slices.count > 10 ? 14 : 16)
        Canvas { context, size in
            let count = max(slices.count, 1)
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let step = 2 * Double.pi / Double(count)
            for index in 0..<count {
                // Slice 0 starts at the top and the slices go clockwise.
                let start = -Double.pi / 2 + Double(index) * step
                var path = Path()
                path.move(to: center)
                path.addArc(center: center, radius: radius, startAngle: .radians(start), endAngle: .radians(start + step), clockwise: false)
                path.closeSubpath()
                let fill: Color = index == highlighted ? Theme.moss : (index.isMultiple(of: 2) ? Theme.sage.opacity(0.55) : Theme.sage.opacity(0.28))
                context.fill(path, with: .color(fill))
                context.stroke(path, with: .color(Theme.paper), lineWidth: 2)

                guard index < slices.count else { continue }
                var label = context
                label.translateBy(x: center.x, y: center.y)
                label.rotate(by: .radians(start + step / 2))
                let text = Text(slices[index])
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(index == highlighted ? Theme.onMoss : Theme.ink)
                let resolved = label.resolve(text)
                let height = fontSize * 1.6
                label.draw(resolved, in: CGRect(x: radius * 0.24, y: -height / 2, width: radius * 0.72, height: height))
            }
            context.fill(Path(ellipseIn: CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)), with: .color(Theme.card))
            context.stroke(Path(ellipseIn: CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)), with: .color(Theme.cardBorder), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

/// Changes the wheel's slices. They are kept outside the vault too, so keep them general.
struct WheelEditor: View {
    @Environment(Vault.self) private var vault
    @State private var draft: [String] = []
    @State private var newSlice = ""
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                ForEach(draft.indices, id: \.self) { index in
                    TextField(text: Binding(
                        get: { index < draft.count ? draft[index] : "" },
                        set: { if index < draft.count { draft[index] = $0 } }
                    )) { Text("A small thing") }
                }
                .onDelete { draft.remove(atOffsets: $0); save() }
                .onMove { draft.move(fromOffsets: $0, toOffset: $1); save() }
                if draft.count < AngerWheel.maxSlices {
                    HStack {
                        TextField(text: $newSlice) { Text("Add a slice") }
                            .onSubmit(add)
                        Button(action: add) {
                            Image(systemName: "plus.circle.fill")
                        }
                        .accessibilityLabel(Text("Add"))
                        .disabled(newSlice.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            } header: {
                Text("Slices")
            } footer: {
                Text("The wheel opens without Face ID and on the Apple Watch, so its slices are kept unencrypted outside the vault. Keep them general.")
            }
            Section {
                Button {
                    draft = AngerWheel.starter
                    try? vault.update { $0.wheel = nil }
                } label: {
                    Label { Text("Back to the starter slices") } icon: { Image(systemName: "arrow.uturn.backward") }
                }
                Button {
                    WheelCenter.shared.isShowing = true
                } label: {
                    Label { Text("Open the wheel") } icon: { Image(systemName: "circle.circle") }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(Text("Anger wheel"))
        .toolbar { EditButton() }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft = AngerWheel.slices(vault.contents?.wheel)
        }
        .onDisappear(perform: save)
    }

    private func add() {
        let clean = newSlice.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, draft.count < AngerWheel.maxSlices else { return }
        draft.append(clean)
        newSlice = ""
        save()
    }

    private func save() {
        let clean = draft.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let value: [String]? = clean.isEmpty || clean == AngerWheel.starter ? nil : clean
        guard vault.contents?.wheel != value else { return }
        try? vault.update { $0.wheel = value }
    }
}
