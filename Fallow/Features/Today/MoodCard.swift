import SwiftUI

/// How today feels, in one tap on a big face. Tap the same face again to take it off. No score,
/// no streak. Under it, the last seven days; with the Health link on, the tap goes to Apple
/// Health and the days logged there show too.
struct MoodCard: View {
    @Environment(Vault.self) private var vault
    @State private var linking = false

    private var todayKey: String { DayKey.string(.now) }

    var body: some View {
        let chosen = vault.contents?.mood(on: todayKey)
        let linked = vault.contents?.settings.healthMood == true
        NotebookCard {
            HStack {
                SpecimenLabel(text: "How is today?")
                Spacer()
                if linked {
                    Label { Text("In Health") } icon: { Image(systemName: "heart.fill") }
                        .labelStyle(.titleAndIcon)
                        .font(.caption2)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
            HStack(spacing: 10) {
                ForEach(DayMood.allCases) { mood in
                    face(mood, chosen: chosen == mood)
                }
            }
            .sensoryFeedback(.selection, trigger: chosen)
            if chosen != nil {
                MoodScoreRow(day: todayKey)
            }
            week
            if !linked, MoodHealth.isAvailable {
                Button {
                    linking = true
                    Task {
                        await MoodHealthSwitch.turnOn(vault)
                        linking = false
                    }
                } label: {
                    HStack {
                        Label { Text("Keep it in Apple Health too") } icon: { Image(systemName: "heart") }
                        if linking { ProgressView() }
                    }
                }
                .buttonStyle(.fallowRow)
                .disabled(linking)
            }
        }
    }

    private func face(_ mood: DayMood, chosen: Bool) -> some View {
        Button {
            try? vault.update { $0.setMood(mood, on: todayKey) }
            MoodHealthSwitch.tapped(vault)
        } label: {
            VStack(spacing: 6) {
                PauseFace(mouth: mood.mouth)
                    .frame(width: 34, height: 34)
                Text(mood.label)
                    .font(.subheadline.weight(chosen ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(chosen ? Theme.moss : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(chosen ? Theme.moss.opacity(0.13) : Theme.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(chosen ? Theme.moss : Theme.cardBorder, lineWidth: chosen ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// The last seven days, today last, as the small squares of Month.
    private var week: some View {
        let calendar = Calendar.current
        let days: [(key: String, mood: DayMood?)] = (0..<7).reversed().map { back in
            let date = calendar.date(byAdding: .day, value: -back, to: .now) ?? .now
            let key = DayKey.string(date)
            return (key, vault.contents?.mood(on: key))
        }
        return HStack(spacing: 5) {
            Text("Last 7 days")
                .font(.caption)
                .foregroundStyle(Theme.inkMuted)
                .padding(.trailing, 4)
            ForEach(days.indices, id: \.self) { index in
                MoodSquare(mood: days[index].mood)
                    .frame(width: 20, height: 20)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Last 7 days"))
        .accessibilityValue(Text("\(days.filter { $0.mood == .good }.count) good · \(days.filter { $0.mood == .hard }.count) hard"))
    }
}

/// One day's square: full green for good, pale for so-so, dashed for hard, empty for none.
struct MoodSquare: View {
    let mood: DayMood?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        switch mood {
        case .good: shape.fill(Theme.moss)
        case .soSo: shape.fill(Theme.sage.opacity(0.45))
        case .hard: shape.strokeBorder(Theme.inkMuted, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2]))
        case .none: shape.fill(Theme.cardBorder.opacity(0.5))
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
        if !tapped.isEmpty || !(vault.contents?.moods.isEmpty ?? true) {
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
                NavigationLink {
                    MoodHistoryView()
                } label: {
                    Label { Text("How the days were") } icon: { Image(systemName: "calendar") }
                }
                .buttonStyle(.fallowRow)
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

/// "How hard was it?": an optional score from 1 (very easy) to 10 (impossibly hard), under the
/// faces. The face follows the score; the same number again takes the score off.
struct MoodScoreRow: View {
    @Environment(Vault.self) private var vault
    let day: String

    var body: some View {
        let score = vault.contents?.score(on: day)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("How hard was it?")
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)
                Spacer()
                Text("1 very easy · 10 impossibly hard")
                    .font(.caption2)
                    .foregroundStyle(Theme.inkMuted)
            }
            HStack(spacing: 3) {
                ForEach(1...10, id: \.self) { value in
                    Button {
                        try? vault.update { $0.chooseScore(value, on: day) }
                        MoodHealthSwitch.tapped(vault)
                    } label: {
                        Text(verbatim: String(value))
                            .font(.subheadline.weight(score == value ? .semibold : .regular).monospacedDigit())
                            .foregroundStyle(score == value ? Theme.onMoss : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(score == value ? Theme.moss : Theme.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(score == value ? Theme.moss : Theme.cardBorder))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(value) of 10"))
                    .accessibilityAddTraits(score == value ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: score)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("How hard was it?"))
    }
}
