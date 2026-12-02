import SwiftUI

/// Whether "Two minutes" is on screen. It opens over everything, the lock screen too: it needs
/// no Face ID, because what it saves is sealed for the vault.
@MainActor
@Observable
final class PauseCenter {
    static let shared = PauseCenter()
    /// The link and Siri route: "fallow://pause".
    static let route = "pause"

    var isShowing = false
}

/// "Two minutes": breathing for the hard moments (4 seconds in, 6 out, a light tap at each
/// turn), then one tap for how it went. Nothing to read, nothing to choose first.
struct PauseView: View {
    static let length: TimeInterval = 120
    static let inhale: TimeInterval = 4
    static let exhale: TimeInterval = 6

    @Environment(\.dismiss) private var dismiss
    @Environment(Vault.self) private var vault
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var start = Date.now
    @State private var finished = false
    @State private var feeling: PauseFeeling?
    @State private var trigger = ""
    @State private var problem: LocalizedStringResource?

    var body: some View {
        NavigationStack {
            Group {
                if finished {
                    result
                } else {
                    breathing
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
            .navigationTitle(Text("Two minutes"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
                if !finished {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { finished = true } label: { Text("Finish") }
                    }
                }
            }
        }
    }

    // MARK: Breathing

    private var breathing: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let cycle = Self.inhale + Self.exhale
            let phase = elapsed.truncatingRemainder(dividingBy: cycle)
            let inhaling = phase < Self.inhale
            let depth = inhaling ? phase / Self.inhale : 1 - (phase - Self.inhale) / Self.exhale
            let left = max(0, Int((Self.length - elapsed).rounded(.up)))
            VStack(spacing: 28) {
                Spacer()
                ZStack {
                    Circle().fill(Theme.moss.opacity(0.10))
                    Circle().fill(Theme.moss.opacity(0.18)).padding(22)
                    Circle().fill(Theme.moss.opacity(reduceMotion ? 0.35 + 0.5 * depth : 0.85)).padding(48)
                    Group {
                        if inhaling { Text("Breathe in") } else { Text("Breathe out") }
                    }
                    .font(.notebookTitle(.title2).italic())
                    .foregroundStyle(Theme.onMoss)
                }
                .frame(width: 260, height: 260)
                .scaleEffect(reduceMotion ? 1 : 0.62 + 0.38 * depth)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(inhaling ? Text("Breathe in") : Text("Breathe out"))
                .sensoryFeedback(.impact(weight: .light), trigger: inhaling)
                Text(Duration.seconds(left), format: .time(pattern: .minuteSecond))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.inkMuted)
                Text("You do not have to fix everything now. Only the next breath.")
                    .font(.notebookTitle(.body).italic())
                    .foregroundStyle(Theme.moss)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Spacer()
            }
            .onChange(of: left == 0) { _, done in
                if done { finished = true }
            }
        }
        .onAppear { start = .now }
    }

    // MARK: Result

    private var result: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("How was it?")
                    .font(.notebookTitle(.title))
                HStack(spacing: 10) {
                    ForEach(PauseFeeling.allCases) { option in
                        Button {
                            feeling = option
                        } label: {
                            VStack(spacing: 8) {
                                PauseFace(mouth: option.mouth)
                                    .frame(width: 30, height: 30)
                                Text(option.label)
                                    .font(.footnote.weight(feeling == option ? .semibold : .regular))
                                    .multilineTextAlignment(.center)
                            }
                            .foregroundStyle(feeling == option ? Theme.moss : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 96)
                            .background(feeling == option ? Theme.moss.opacity(0.13) : Theme.card, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(feeling == option ? Theme.moss : Theme.cardBorder))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(feeling == option ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: feeling)
                NotebookCard {
                    SpecimenLabel(text: "What set it off")
                    TextField(text: $trigger, axis: .vertical) { Text("Optional, a few words") }
                        .lineLimit(1...4)
                }
                Button(action: save) {
                    Text("Done").frame(maxWidth: .infinity)
                }
                .buttonStyle(.fallowPrimary)
                .controlSize(.large)
                if let problem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                } else {
                    Text("Sealed on this iPhone; you see it in the journal after Face ID.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func save() {
        let day = DayKey.string(start)
        let line = trigger.trimmingCharacters(in: .whitespacesAndNewlines)
        let end = Date.now
        if vault.contents != nil {
            try? vault.update { $0.addPause(feeling: feeling, trigger: line, day: day, at: end) }
        } else {
            do {
                try Inbox.post(.pause(feeling: feeling?.rawValue, text: line.isEmpty ? nil : line, day: day, at: end))
            } catch {
                problem = "Open Fallow once with Face ID, then try again."
                return
            }
        }
        // Mindful minutes, when the person allowed them (the setting is mirrored outside the vault).
        if SharedStore.readSnapshot()?.healthMindful == true {
            let seconds = min(end.timeIntervalSince(start), Self.length)
            if seconds >= 60 {
                let interval = DateInterval(start: end.addingTimeInterval(-seconds), end: end)
                Task { await MindfulHealth.save(interval) }
            }
        }
        dismiss()
    }
}

/// A face drawn with one line colour: the mouth turns down, stays flat or turns up.
struct PauseFace: View {
    let mouth: PauseMouth

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let stroke = StrokeStyle(lineWidth: max(1.5, w / 18), lineCap: .round)
            context.stroke(Path(ellipseIn: CGRect(x: 1, y: 1, width: w - 2, height: h - 2)), with: .foreground, style: stroke)
            let eye = w * 0.07
            context.fill(Path(ellipseIn: CGRect(x: w * 0.34 - eye / 2, y: h * 0.38 - eye / 2, width: eye, height: eye)), with: .foreground)
            context.fill(Path(ellipseIn: CGRect(x: w * 0.66 - eye / 2, y: h * 0.38 - eye / 2, width: eye, height: eye)), with: .foreground)
            var path = Path()
            let y = mouth == .down ? h * 0.70 : h * 0.62
            path.move(to: CGPoint(x: w * 0.32, y: y))
            switch mouth {
            case .up: path.addQuadCurve(to: CGPoint(x: w * 0.68, y: y), control: CGPoint(x: w * 0.5, y: y + h * 0.16))
            case .flat: path.addLine(to: CGPoint(x: w * 0.68, y: y))
            case .down: path.addQuadCurve(to: CGPoint(x: w * 0.68, y: y), control: CGPoint(x: w * 0.5, y: y - h * 0.14))
            }
            context.stroke(path, with: .foreground, style: stroke)
        }
        .accessibilityHidden(true)
    }
}
