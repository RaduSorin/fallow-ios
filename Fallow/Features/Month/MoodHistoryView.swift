import SwiftUI

/// "How the days were": every day with a mood, a year at a time. Twelve rows, one square a day.
/// A month opens as a calendar, where any day up to today can be set or changed. Days that came
/// from another app in Apple Health only show here.
struct MoodHistoryView: View {
    @Environment(Vault.self) private var vault
    @State private var year = Calendar.current.component(.year, from: .now)

    private var years: [Int] { vault.contents?.moodYears() ?? [year] }

    var body: some View {
        NotebookPage {
            HStack {
                Button {
                    if let earlier = years.last(where: { $0 < year }) { year = earlier }
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 44, height: 44)
                }
                .disabled(years.first.map { $0 >= year } ?? true)
                .accessibilityLabel(Text("Year before"))
                Spacer()
                Text(verbatim: String(year))
                    .font(.notebookTitle(.title2))
                Spacer()
                Button {
                    if let later = years.first(where: { $0 > year }) { year = later }
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 44, height: 44)
                }
                .disabled(years.last.map { $0 <= year } ?? true)
                .accessibilityLabel(Text("Year after"))
            }
            .foregroundStyle(Theme.moss)

            yearCounts

            NotebookCard {
                VStack(spacing: 6) {
                    ForEach(1...12, id: \.self) { month in
                        let id = MonthID(year: year, month: month)
                        if id <= .current() {
                            NavigationLink {
                                MoodMonthHistoryView(month: id)
                            } label: {
                                MoodYearRow(month: id)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                MoodLegend()
            }

            Text("Tap a month to see its days and to set a day you missed.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
        .navigationTitle(Text("How the days were"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var yearCounts: some View {
        let moods = (vault.contents?.moods ?? [:]).filter { $0.key.hasPrefix("\(year)-") }.values.compactMap(DayMood.init(rawValue:))
        return HStack(spacing: 16) {
            count(moods.filter { $0 == .good }.count, Text("Good"))
            count(moods.filter { $0 == .soSo }.count, Text("So-so"))
            count(moods.filter { $0 == .hard }.count, Text("Hard"))
        }
        .frame(maxWidth: .infinity)
    }

    private func count(_ value: Int, _ label: Text) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: String(value))
                .font(.notebookTitle(.title3))
            label
                .font(.caption)
                .foregroundStyle(Theme.inkMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One month of the year: its short name, then a square for each day.
private struct MoodYearRow: View {
    @Environment(Vault.self) private var vault
    let month: MonthID

    var body: some View {
        let days = vault.contents?.moodDays(in: month) ?? []
        let length = Calendar.current.range(of: .day, in: .month, for: month.firstDay())?.count ?? 31
        HStack(spacing: 6) {
            Text(verbatim: month.firstDay().formatted(.dateTime.month(.abbreviated)))
                .font(.caption)
                .foregroundStyle(Theme.inkMuted)
                .frame(width: 34, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 1.5) {
                ForEach(0..<31, id: \.self) { index in
                    Group {
                        if index < days.count {
                            MoodSquare(mood: days[index].mood)
                        } else if index < length {
                            RoundedRectangle(cornerRadius: 2).fill(Theme.cardBorder.opacity(0.2))
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: month.nameWithYear))
        .accessibilityValue(Text("\(days.filter { $0.mood == .good }.count) good · \(days.filter { $0.mood == .hard }.count) hard"))
        .accessibilityAddTraits(.isButton)
    }
}

/// The month as a calendar, with a face on each day that has a mood.
struct MoodMonthHistoryView: View {
    @Environment(Vault.self) private var vault
    let month: MonthID
    @State private var editing: DayChoice?
    @State private var fromHealth: DayChoice?

    private var calendar: Calendar { .current }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        let days = vault.contents?.moodDays(in: month) ?? []
        NotebookPage {
            NotebookCard {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(weekdays.indices, id: \.self) { index in
                        Text(verbatim: weekdays[index])
                            .font(.caption2)
                            .foregroundStyle(Theme.inkMuted)
                    }
                    ForEach(0..<leadingBlanks, id: \.self) { _ in
                        Color.clear.frame(height: 1)
                    }
                    ForEach(days.indices, id: \.self) { index in
                        dayCell(days[index].day, mood: days[index].mood)
                    }
                }
                MoodLegend()
            }

            let tapped = days.compactMap(\.mood)
            Text("\(tapped.filter { $0 == .good }.count) good · \(tapped.filter { $0 == .soSo }.count) so-so · \(tapped.filter { $0 == .hard }.count) hard")
                .foregroundStyle(Theme.inkMuted)

            if vault.contents?.settings.healthMood == true {
                Text("Days marked with a heart came from Apple Health and are changed there. What you set here goes to Health too.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .navigationTitle(Text(verbatim: month.nameWithYear))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { choice in
            MoodDaySheet(day: choice.day)
                .presentationDetents([.height(340)])
        }
        .alert(
            Text("From Apple Health"),
            isPresented: Binding(get: { fromHealth != nil }, set: { if !$0 { fromHealth = nil } })
        ) {
            Button { fromHealth = nil } label: { Text("OK") }
        } message: {
            Text("Another app logged this day in Health. Fallow only shows it; change it in the Health app.")
        }
    }

    private func dayCell(_ day: String, mood: DayMood?) -> some View {
        let fromHealth = vault.contents?.moodIsFromHealth(day) ?? false
        let number = DayKey.date(day).map { calendar.component(.day, from: $0) } ?? 0
        return Button {
            if fromHealth {
                self.fromHealth = DayChoice(day: day)
            } else {
                editing = DayChoice(day: day)
            }
        } label: {
            VStack(spacing: 3) {
                Text(verbatim: String(number))
                    .font(.caption2)
                    .foregroundStyle(Theme.inkMuted)
                let score = vault.contents?.score(on: day)
                ZStack(alignment: .topTrailing) {
                    if let mood {
                        PauseFace(mouth: mood.mouth)
                            .frame(width: 26, height: 26)
                            .foregroundStyle(mood == .hard ? Theme.inkMuted : Theme.moss)
                    } else {
                        Circle()
                            .strokeBorder(Theme.cardBorder, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            .frame(width: 26, height: 26)
                    }
                    if let score {
                        Text(verbatim: String(score))
                            .font(.system(size: 9, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                            .offset(x: 6, y: 18)
                    }
                    if fromHealth {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.inkMuted)
                            .offset(x: 4, y: -3)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: DayKey.date(day)?.formatted(.dateTime.day().month(.wide)) ?? day))
        .accessibilityValue(accessibilityValue(day, mood: mood))
    }

    private func accessibilityValue(_ day: String, mood: DayMood?) -> Text {
        guard let mood else { return Text("Nothing set") }
        if let score = vault.contents?.score(on: day) { return Text("\(Text(mood.label)), \(score) of 10") }
        return Text(mood.label)
    }

    /// Short weekday names in the order the iPhone's calendar starts its weeks.
    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private var leadingBlanks: Int {
        let weekday = calendar.component(.weekday, from: month.firstDay(calendar: calendar))
        return (weekday - calendar.firstWeekday + 7) % 7
    }
}

private struct DayChoice: Identifiable {
    let day: String
    var id: String { day }
}

/// Sets or changes how an earlier day felt.
private struct MoodDaySheet: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    let day: String

    var body: some View {
        let chosen = vault.contents?.mood(on: day)
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: DayKey.date(day)?.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? day)
                .font(.notebookTitle(.title3))
            Text("How was this day?")
                .foregroundStyle(Theme.inkMuted)
            HStack(spacing: 10) {
                ForEach(DayMood.allCases) { mood in
                    Button {
                        choose(mood)
                    } label: {
                        VStack(spacing: 6) {
                            PauseFace(mouth: mood.mouth)
                                .frame(width: 30, height: 30)
                            Text(mood.label)
                                .font(.subheadline.weight(chosen == mood ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(chosen == mood ? Theme.moss : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .background(chosen == mood ? Theme.moss.opacity(0.13) : Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(chosen == mood ? Theme.moss : Theme.cardBorder))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen == mood ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: chosen)
            if chosen != nil {
                MoodScoreRow(day: day)
                Button {
                    try? vault.update { $0.chooseMood(nil, on: day) }
                    dismiss()
                } label: {
                    Text("Take it off in Fallow")
                }
                .buttonStyle(.fallowSecondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.paper)
    }

    private func choose(_ mood: DayMood) {
        try? vault.update { $0.chooseMood(mood, on: day) }
        MoodHealthSwitch.tapped(vault)
        dismiss()
    }
}

/// The squares' key: good, so-so, hard.
struct MoodLegend: View {
    var body: some View {
        HStack(spacing: 12) {
            item(.good, Text("Good"))
            item(.soSo, Text("So-so"))
            item(.hard, Text("Hard"))
        }
        .font(.caption2)
        .foregroundStyle(Theme.inkMuted)
        .accessibilityHidden(true)
    }

    private func item(_ mood: DayMood, _ text: Text) -> some View {
        HStack(spacing: 4) {
            MoodSquare(mood: mood).frame(width: 9, height: 9)
            text
        }
    }
}
