import SwiftUI

/// Today's small rhythms: tap to mark one kept. The dots show the last seven days, nothing more.
struct RhythmsCard: View {
    @Environment(Vault.self) private var vault
    @State private var editing = false

    private var todayKey: String { DayKey.string(.now) }
    private var rhythms: [Rhythm] { vault.contents?.rhythms ?? [] }

    var body: some View {
        NotebookCard {
            HStack {
                SpecimenLabel(text: "Rhythms")
                Spacer()
                Button {
                    editing = true
                } label: {
                    if rhythms.isEmpty {
                        Label { Text("Add") } icon: { Image(systemName: "plus") }
                    } else {
                        Label { Text("Edit") } icon: { Image(systemName: "pencil") }
                    }
                }
                .buttonStyle(.fallowSecondary)
                .controlSize(.small)
            }
            if rhythms.isEmpty {
                Text("A few small things you want to do most days, like a walk without the phone. Missing a day costs nothing.")
                    .foregroundStyle(Theme.inkMuted)
            }
            ForEach(rhythms) { rhythm in
                row(rhythm)
                if rhythm.sleepBefore != nil {
                    lastNight(rhythm)
                }
            }
        }
        .sheet(isPresented: $editing) {
            RhythmsEditor()
        }
    }

    /// A sleep rhythm: when sleep began last night, from Apple Health.
    @ViewBuilder
    private func lastNight(_ rhythm: Rhythm) -> some View {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now).map { DayKey.string($0) } ?? ""
        if let minutes = vault.contents?.sleepLog[yesterday] {
            let inTime = rhythm.sleepBefore.map { minutes < SleepNight.limit($0) } ?? false
            Label {
                Text("Last night: asleep at \(SleepNight.clock(minutes)), from Health")
            } icon: {
                Image(systemName: inTime ? "checkmark" : "moon.zzz")
            }
            .font(.footnote)
            .foregroundStyle(Theme.inkMuted)
            .padding(.leading, 36)
        }
    }

    private func row(_ rhythm: Rhythm) -> some View {
        let done = vault.contents?.rhythmsDone(on: todayKey).contains(rhythm.id) ?? false
        let week = vault.contents?.week(for: rhythm.id, endingOn: .now) ?? []
        return Button {
            try? vault.update { $0.toggleRhythm(rhythm.id, on: todayKey) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? Theme.moss : Theme.inkMuted)
                Text(rhythm.title)
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, kept in
                        Circle()
                            .strokeBorder(Theme.sage, lineWidth: 1)
                            .background(Circle().fill(kept ? Theme.sage : .clear))
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: done) { _, isDone in isDone }
        .accessibilityValue(done ? Text("Done today") : Text("Not yet today"))
        .accessibilityIdentifier("rhythm.\(rhythm.title)")
    }
}

/// Adds and removes rhythms.
struct RhythmsEditor: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var newTitle = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(vault.contents?.rhythms ?? []) { rhythm in
                        NavigationLink {
                            RhythmSleepSettings(rhythmID: rhythm.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rhythm.title)
                                if let before = rhythm.sleepBefore {
                                    Text("Ticked from Health: asleep before \(SleepNight.clock(before))")
                                        .font(.caption)
                                        .foregroundStyle(Theme.inkMuted)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        let ids = offsets.compactMap { vault.contents?.rhythms[$0].id }
                        try? vault.update { contents in ids.forEach { contents.removeRhythm($0) } }
                    }
                    HStack {
                        TextField(text: $newTitle) { Text("e.g. Walk without the phone") }
                            .onSubmit(add)
                            .accessibilityIdentifier("rhythm.new")
                        Button(action: add) {
                            Image(systemName: "plus.circle.fill")
                        }
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel(Text("Add"))
                    }
                } footer: {
                    Text("Keep it to two or three. Swipe left to remove one. Tap one to tick it from your sleep in Apple Health.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(Text("Rhythms"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
        }
    }

    private func add() {
        let title = newTitle
        try? vault.update { $0.addRhythm(title) }
        newTitle = ""
    }
}

/// A rhythm ticked from Apple Health: when sleep began before a time. Only sleep is read.
struct RhythmSleepSettings: View {
    @Environment(Vault.self) private var vault
    let rhythmID: String

    @State private var asking = false

    private var rhythm: Rhythm? { vault.contents?.rhythms.first { $0.id == rhythmID } }

    var body: some View {
        Form {
            if let rhythm {
                Section {
                    Toggle(isOn: Binding(get: { rhythm.sleepBefore != nil }, set: { setOn($0) })) {
                        Text("Tick from my sleep")
                    }
                    .disabled(asking || !SleepHealth.isAvailable)
                    if let before = rhythm.sleepBefore {
                        DatePicker(
                            selection: Binding(
                                get: { VaultSettings.date(fromMinutes: before) },
                                set: { date in setLimit(VaultSettings.minutes(from: date)) }
                            ),
                            displayedComponents: .hourAndMinute
                        ) {
                            Text("Asleep before")
                        }
                    }
                } header: {
                    Text(rhythm.title)
                } footer: {
                    Text("Fallow reads only when you fell asleep, from Apple Health (your Apple Watch or iPhone), and ticks this rhythm for that night. Nothing else is read, and nothing leaves this iPhone. A tick you take off stays off.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(Text("Sleep"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func setOn(_ on: Bool) {
        guard on else {
            try? vault.update { contents in
                if let index = contents.rhythms.firstIndex(where: { $0.id == rhythmID }) {
                    contents.rhythms[index].sleepBefore = nil
                }
                if contents.sleepRhythm == nil { contents.settings.healthSleep = false }
            }
            return
        }
        asking = true
        Task {
            defer { asking = false }
            guard await SleepHealth.requestAccess() else { return }
            try? vault.update { contents in
                for index in contents.rhythms.indices {
                    // One sleep rhythm at a time.
                    contents.rhythms[index].sleepBefore = contents.rhythms[index].id == rhythmID ? 23 * 60 : nil
                }
                contents.settings.healthSleep = true
            }
            await SleepSync.run(vault)
        }
    }

    private func setLimit(_ minutes: Int) {
        try? vault.update { contents in
            if let index = contents.rhythms.firstIndex(where: { $0.id == rhythmID }) {
                contents.rhythms[index].sleepBefore = minutes
            }
        }
    }
}
