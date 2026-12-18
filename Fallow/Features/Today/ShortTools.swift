import SwiftUI

/// 5-4-3-2-1: back to the room through the senses. Five things you see, four you can touch,
/// three you hear, two you smell, one you taste. One tap for each thing noticed.
struct GroundingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var noticed = 0

    private static let counts = [5, 4, 3, 2, 1]
    private var finished: Bool { step >= Self.counts.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()
                if finished {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(HardMoment.accent)
                    Text("You are here, now.")
                        .font(.notebookTitle(.title).italic())
                        .foregroundStyle(HardMoment.ink)
                    Text("Take one more slow breath before you go on.")
                        .foregroundStyle(HardMoment.inkSoft)
                        .multilineTextAlignment(.center)
                    Button { dismiss() } label: { Text("Done") }
                        .buttonStyle(.fallowPrimary)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 52, weight: .light))
                        .foregroundStyle(HardMoment.accent)
                        .id(step)
                        .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                    prompt
                        .font(.notebookTitle(.title2))
                        .foregroundStyle(HardMoment.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        ForEach(0..<Self.counts[step], id: \.self) { index in
                            Circle()
                                .fill(index < noticed ? HardMoment.accent : .clear)
                                .overlay(Circle().strokeBorder(HardMoment.accent, lineWidth: 2))
                                .frame(width: 18, height: 18)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(noticed) of \(Self.counts[step])"))
                    Button(action: notice) {
                        Text("I noticed one")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 180, height: 180)
                            .background(HardMoment.accent, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("grounding.notice")
                    Text("Name each one quietly, in your head or out loud.")
                        .font(.footnote)
                        .foregroundStyle(HardMoment.inkSoft)
                }
                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xF8 / 255))
            .navigationTitle(Text(verbatim: "5-4-3-2-1"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
            }
            .sensoryFeedback(.selection, trigger: noticed)
            .sensoryFeedback(.success, trigger: finished) { _, done in done }
        }
    }

    private var symbol: String {
        switch step {
        case 0: "eye"
        case 1: "hand.raised"
        case 2: "ear"
        case 3: "nose"
        default: "mouth"
        }
    }

    @ViewBuilder
    private var prompt: some View {
        switch step {
        case 0: Text("Five things you can see")
        case 1: Text("Four things you can touch")
        case 2: Text("Three things you can hear")
        case 3: Text("Two things you can smell")
        default: Text("One thing you can taste")
        }
    }

    private func notice() {
        guard !finished else { return }
        noticed += 1
        if noticed >= Self.counts[step] {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.5)) {
                step += 1
                noticed = 0
            }
        }
    }
}

/// Hand on heart: thirty seconds with a slow beat felt in the iPhone, and three short lines of
/// kindness to yourself.
struct HandOnHeartView: View {
    static let length: TimeInterval = 30
    static let beat: TimeInterval = 1.2

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: start, by: 0.1)) { timeline in
                let elapsed = timeline.date.timeIntervalSince(start)
                let done = elapsed >= Self.length
                let beats = done ? Int(Self.length / Self.beat) : Int(elapsed / Self.beat)
                let phase = elapsed.truncatingRemainder(dividingBy: Self.beat) / Self.beat
                VStack(spacing: 30) {
                    Spacer()
                    Image(systemName: "heart.fill")
                        .font(.system(size: 96))
                        .foregroundStyle(Color(red: 0xA8 / 255, green: 0x3A / 255, blue: 0x33 / 255))
                        .scaleEffect(reduceMotion || done ? 1 : 1 + 0.12 * max(0, 1 - phase * 4))
                        .accessibilityHidden(true)
                    Group {
                        if done {
                            Text("You were here for yourself. That counts.")
                        } else if elapsed < 10 {
                            Text("Put a hand on your heart and feel its warmth.")
                        } else if elapsed < 20 {
                            Text("Breathe out slowly, longer than you breathe in.")
                        } else {
                            Text("Say to yourself: this is hard, and I am here for me.")
                        }
                    }
                    .font(.notebookTitle(.title2).italic())
                    .foregroundStyle(HardMoment.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(.easeInOut(duration: 0.6), value: Int(elapsed / 10))
                    if done {
                        Button { dismiss() } label: { Text("Done") }
                            .buttonStyle(.fallowPrimary)
                    } else {
                        ProgressView(value: elapsed, total: Self.length)
                            .tint(HardMoment.accent)
                            .frame(maxWidth: 220)
                            .accessibilityLabel(Text("Time"))
                    }
                    Spacer()
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: beats)
            }
            .background(Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xF8 / 255))
            .navigationTitle(Text("Hand on heart"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
            }
        }
        .onAppear { start = .now }
    }
}
