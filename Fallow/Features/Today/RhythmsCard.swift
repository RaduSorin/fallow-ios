import SwiftUI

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
                    Text("Small things you want on most days. They light up on Today when you tap them. Keep it to two or three. Swipe left to remove one. Tap one to tick it from your sleep in Apple Health.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(Text("Small habits"))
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
