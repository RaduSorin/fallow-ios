import SwiftUI

/// How today feels, in one tap. Tap the same face again to take it off. No score, no streak.
struct MoodCard: View {
    @Environment(Vault.self) private var vault

    private var todayKey: String { DayKey.string(.now) }

    var body: some View {
        let chosen = vault.contents?.mood(on: todayKey)
        NotebookCard {
            SpecimenLabel(text: "How is today?")
            HStack(spacing: 10) {
                ForEach(DayMood.allCases) { mood in
                    Button {
                        try? vault.update { $0.setMood(mood, on: todayKey) }
                    } label: {
                        HStack(spacing: 6) {
                            PauseFace(mouth: mood.mouth)
                                .frame(width: 20, height: 20)
                            Text(mood.label)
                                .font(.subheadline.weight(chosen == mood ? .semibold : .regular))
                        }
                        .foregroundStyle(chosen == mood ? Theme.moss : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(chosen == mood ? Theme.moss.opacity(0.13) : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(chosen == mood ? Theme.moss : Theme.cardBorder))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen == mood ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: chosen)
        }
    }
}

/// The month's days by how they felt: full green for good, pale for so-so, dashed for hard,
/// empty when nothing was tapped.
struct MoodMonthCard: View {
    @Environment(Vault.self) private var vault
    let month: MonthID

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 10)

    var body: some View {
        let days = vault.contents?.moodDays(in: month) ?? []
        let tapped = days.compactMap { $0.mood }
        if !tapped.isEmpty {
            NotebookCard {
                HStack(alignment: .firstTextBaseline) {
                    SpecimenLabel(text: "Days")
                    Spacer()
                    Text("\(tapped.filter { $0 == .good }.count) good · \(tapped.filter { $0 == .hard }.count) hard")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
                    ForEach(days.indices, id: \.self) { index in
                        square(days[index].mood)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Days"))
                .accessibilityValue(Text("\(tapped.filter { $0 == .good }.count) good · \(tapped.filter { $0 == .hard }.count) hard"))
                HStack(spacing: 12) {
                    legend(Theme.moss, dashed: false, Text("Good"))
                    legend(Theme.sage.opacity(0.45), dashed: false, Text("So-so"))
                    legend(Theme.inkMuted, dashed: true, Text("Hard"))
                }
                .font(.caption2)
                .foregroundStyle(Theme.inkMuted)
            }
        }
    }

    @ViewBuilder
    private func square(_ mood: DayMood?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3)
        switch mood {
        case .good: shape.fill(Theme.moss).aspectRatio(1, contentMode: .fit)
        case .soSo: shape.fill(Theme.sage.opacity(0.45)).aspectRatio(1, contentMode: .fit)
        case .hard: shape.strokeBorder(Theme.inkMuted, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])).aspectRatio(1, contentMode: .fit)
        case .none: shape.fill(Theme.cardBorder.opacity(0.5)).aspectRatio(1, contentMode: .fit)
        }
    }

    private func legend(_ color: Color, dashed: Bool, _ text: Text) -> some View {
        HStack(spacing: 4) {
            Group {
                if dashed {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                } else {
                    RoundedRectangle(cornerRadius: 2).fill(color)
                }
            }
            .frame(width: 9, height: 9)
            text
        }
    }
}
