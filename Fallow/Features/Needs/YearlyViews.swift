import SwiftUI

/// On Today: a yearly gift from a few days before until its day, while not given this year.
struct YearlyTodayCards: View {
    @Environment(Vault.self) private var vault

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        ForEach(book.yearlyComing()) { item in
            NotebookCard {
                Group {
                    if item.days == 0 {
                        Text("Every year · today")
                    } else if item.days == 1 {
                        Text("Every year · tomorrow")
                    } else {
                        Text("Every year · in \(item.days) days")
                    }
                }
                .font(.specimenLabel)
                .textCase(.uppercase)
                .foregroundStyle(Theme.inkMuted)
                if let need = book.need(item.gift.needId) {
                    Text(need.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.moss)
                }
                Text(item.gift.title)
                    .font(.notebookTitle(.title3))
                if item.days == 0 {
                    Button {
                        try? vault.updateNeeds {
                            $0.toggleKept(yearly: item.gift.id, year: item.year, day: DayKey.string(.now))
                        }
                    } label: {
                        Label {
                            Text("Given to myself this year")
                        } icon: {
                            Image(systemName: item.kept ? "checkmark.circle.fill" : "checkmark.circle")
                        }
                    }
                    .buttonStyle(.fallowSecondary)
                    .accessibilityAddTraits(item.kept ? .isSelected : [])
                    .sensoryFeedback(.success, trigger: item.kept) { _, now in now }
                } else {
                    Text("Make room for it in the days ahead.")
                        .foregroundStyle(Theme.inkMuted)
                }
            }
        }
    }
}

/// In My needs: the gifts that come back every year.
struct YearlyCard: View {
    @Environment(Vault.self) private var vault
    @Binding var editing: YearlyGift?

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let year = Calendar.current.component(.year, from: .now)
        NotebookCard {
            SpecimenLabel(text: "Every year")
            if book.yearly.isEmpty {
                Text("Something you give yourself once a year, on the same day: a trip, a day at the spa, a letter to yourself on your birthday.")
                    .foregroundStyle(Theme.inkMuted)
            }
            ForEach(book.yearlyByNext()) { gift in
                Button {
                    editing = gift
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(gift.title)
                        Group {
                            if let date = gift.date(in: year) {
                                if gift.wasKept(in: year) {
                                    Text("\(date.formatted(.dateTime.day().month(.wide))) · given this year")
                                } else {
                                    Text(date.formatted(.dateTime.day().month(.wide)))
                                }
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                    }
                }
                .buttonStyle(.fallowRow)
            }
            Button {
                editing = YearlyEditor.blank()
            } label: {
                Label { Text("New yearly gift") } icon: { Image(systemName: "plus") }
            }
            .buttonStyle(.fallowSecondary)
        }
    }
}

/// Writes or changes a yearly gift: what, which day, reminders, and which years it was given.
struct YearlyEditor: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var draft: YearlyGift
    @State private var confirmDelete = false

    init(gift: YearlyGift) {
        _draft = State(initialValue: gift)
    }

    /// A new one, on today's day.
    static func blank(now: Date = .now, calendar: Calendar = .current) -> YearlyGift {
        let parts = calendar.dateComponents([.month, .day], from: now)
        return YearlyGift(title: "", month: parts.month ?? 1, day: parts.day ?? 1)
    }

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let stored = book.yearly.contains { $0.id == draft.id }
        let year = Calendar.current.component(.year, from: .now)
        NavigationStack {
            Form {
                Section {
                    TextField(text: $draft.title, axis: .vertical) { Text("e.g. A day at the sea, only for me") }
                        .lineLimit(1...4)
                    Picker(selection: Binding(
                        get: { draft.needId ?? "" },
                        set: { draft.needId = $0.isEmpty ? nil : $0 }
                    )) {
                        Text("No need").tag("")
                        ForEach(book.allNeeds) { need in
                            Text(need.title).tag(need.id)
                        }
                    } label: {
                        Text("Need")
                    }
                    DatePicker(selection: Binding(
                        get: { draft.date(in: year) ?? .now },
                        set: { date in
                            let parts = Calendar.current.dateComponents([.month, .day], from: date)
                            draft.month = parts.month ?? draft.month
                            draft.day = parts.day ?? draft.day
                        }
                    ), displayedComponents: .date) {
                        Text("Every year on")
                    }
                } footer: {
                    Text("Only the day and month count; it comes back every year.")
                }

                Section {
                    Toggle(isOn: Binding(
                        get: { draft.reminder != nil },
                        set: { draft.reminder = $0 ? 9 * 60 : nil }
                    )) {
                        Text("Remind me")
                    }
                    if let minutes = draft.reminder {
                        DatePicker(selection: Binding(
                            get: { VaultSettings.date(fromMinutes: minutes) },
                            set: { draft.reminder = VaultSettings.minutes(from: $0) }
                        ), displayedComponents: .hourAndMinute) {
                            Text("Time")
                        }
                        Picker(selection: $draft.ahead) {
                            ForEach(YearlyGift.aheadChoices, id: \.self) { days in
                                aheadLabel(days).tag(days)
                            }
                        } label: {
                            Text("Also before")
                        }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("A reminder that does not show what you wrote. The one before leaves time to plan.")
                }

                Section {
                    ForEach(keptYears(now: year), id: \.self) { kept in
                        Toggle(isOn: Binding(
                            get: { draft.kept[String(kept)] != nil },
                            set: { on in draft.kept[String(kept)] = on ? (draft.dayKey(in: kept) ?? DayKey.string(.now)) : nil }
                        )) {
                            Text(verbatim: String(kept))
                        }
                    }
                } header: {
                    Text("Given")
                }

                if stored {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: { Text("Delete yearly gift") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(stored ? Text("Edit yearly gift") : Text("New yearly gift"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        var gift = draft
                        gift.title = gift.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? vault.updateNeeds { $0.save(gift) }
                        dismiss()
                    } label: { Text("Save") }
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(Text("Delete this yearly gift?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(role: .destructive) {
                    try? vault.updateNeeds { $0.deleteYearly(draft.id) }
                    dismiss()
                } label: { Text("Delete yearly gift") }
            }
        }
    }

    /// This year, and every earlier year it was already marked given.
    private func keptYears(now: Int) -> [Int] {
        let marked = draft.kept.keys.compactMap { Int($0) }
        return Array(Set(marked + [now])).sorted(by: >)
    }

    private func aheadLabel(_ days: Int) -> Text {
        switch days {
        case 0: Text("Only on the day")
        case 1: Text("1 day before")
        case 7: Text("A week before")
        case 14: Text("Two weeks before")
        case 30: Text("A month before")
        default: Text("\(days) days before")
        }
    }
}
