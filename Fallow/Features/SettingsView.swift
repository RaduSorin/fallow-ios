import SwiftUI

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.locale) private var locale
    @Environment(Vault.self) private var vault
    @Environment(Backup.self) private var backup
    /// Read when Me appears, not live: the row must not vanish while its page is open.
    @State private var claudeInMe = true
    @State private var confirmErase = false
    @AppStorage(SeasonalIcon.key) private var seasonalIcon = false
    @AppStorage(Season.settingKey) private var seasonalToday = true
    @AppStorage(LockDelay.key) private var lockDelay = LockDelay.immediately.rawValue
    @State private var hintsAgain = Hints.willShowAgain
    @State private var showingWhatsNew: WhatsNew.Edition?
    @State private var syncing = false
    @State private var synced: MoodSync.Result?

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Text(AppLanguage.current(locale).displayName)
                } label: {
                    Text("Language")
                }
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label { Text("Change language") } icon: { Image(systemName: "arrow.up.forward.app") }
                }
            } footer: {
                Text("Fallow is in English by default. You can switch to Romanian in the app's iOS settings.")
            }

            Section {
                NavigationLink {
                    ExercisesView()
                } label: {
                    Label { Text("My exercises") } icon: { Image(systemName: "books.vertical") }
                }
                NavigationLink {
                    NeedsView()
                } label: {
                    Label { Text("My needs") } icon: { Image(systemName: "leaf") }
                }
                NavigationLink {
                    WheelEditor()
                } label: {
                    Label { Text("Anger wheel") } icon: { Image(systemName: "circle.circle") }
                }
                NavigationLink {
                    JournalView()
                } label: {
                    Label { Text("Journal") } icon: { Image(systemName: "book.closed") }
                }
                // Once Claude is set up it has its own tab, so the row is only here for the setup.
                if claudeInMe {
                    NavigationLink {
                        CoachView()
                    } label: {
                        Label { Text(verbatim: "Claude") } icon: { Image(systemName: "quote.bubble") }
                    }
                }
                NavigationLink {
                    BackupView()
                } label: {
                    Label { Text("Backup and transfer") } icon: { Image(systemName: "icloud") }
                }
            }

            Section {
                reminderToggle("Morning", value: settingBinding(\.morningReminder), fallback: 8 * 60 + 30)
                reminderToggle("Evening", value: settingBinding(\.eveningReminder), fallback: 21 * 60)
                Toggle(isOn: settingBinding(\.fridayReminder)) { Text("Friday evening, 20:00") }
                Toggle(isOn: settingBinding(\.worryReminder)) { Text("Monday worry list, 8:30") }
                Toggle(isOn: settingBinding(\.reflectionReminder)) { Text("Monthly reflection, first Monday, 20:00") }
                Toggle(isOn: settingBinding(\.promiseReminder)) { Text("Promises to myself, first Saturday, 10:00") }
            } header: {
                Text("Reminders")
            } footer: {
                Text("Reminders are set on this iPhone only and never show what you wrote.")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { vault.contents?.herbarium?.quiet != true },
                    set: { show in try? vault.update { $0.herbarium?.quiet = show ? nil : true } }
                )) {
                    Text("Show when a plant comes")
                }
            } header: {
                Text("Herbarium")
            } footer: {
                Text("When off, new plants wait quietly in the herbarium.")
            }

            if MindfulHealth.isAvailable {
                Section {
                    Toggle(isOn: Binding(
                        get: { vault.contents?.settings.healthMindful ?? false },
                        set: { on in
                            if on {
                                Task {
                                    let allowed = await MindfulHealth.requestAccess()
                                    try? vault.update { $0.settings.healthMindful = allowed }
                                }
                            } else {
                                try? vault.update { $0.settings.healthMindful = false }
                            }
                        }
                    )) {
                        Text("Save mindful minutes")
                    }
                    Toggle(isOn: Binding(
                        get: { vault.contents?.settings.healthMood ?? false },
                        set: { on in
                            if on {
                                Task { await MoodHealthSwitch.turnOn(vault) }
                            } else {
                                try? vault.update { $0.settings.healthMood = false }
                            }
                        }
                    )) {
                        Text("How the day feels, as State of Mind")
                    }
                    if vault.contents?.settings.healthMood == true {
                        Button {
                            syncing = true
                            Task {
                                let result = await MoodSync.run(vault)
                                syncing = false
                                synced = result
                            }
                        } label: {
                            HStack {
                                Label { Text("Sync moods now") } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
                                if syncing {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(syncing)
                        if let synced {
                            Text("\(synced.brought) days from Health · \(synced.sent) sent to Health")
                                .font(.footnote)
                                .foregroundStyle(Theme.inkMuted)
                        }
                    }
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("After a guided exercise with a timer, its length goes to Health as mindful minutes. The faces you set in Fallow, today or on an earlier day, go to Health as the day's mood, and every mood other apps logged in Health comes into Fallow. Fallow only changes what it wrote and deletes nothing there. Nothing you wrote goes there.")
                }
            }

            Section {
                Toggle(isOn: $seasonalToday) { Text("Snow in winter, petals in spring") }
            } header: {
                Text("Today")
            } footer: {
                Text("The intention card on Today takes the colours of the season, with something falling gently on it. It stays still when Reduce Motion is on.")
            }

            Section {
                Toggle(isOn: $seasonalIcon) { Text("Change with the seasons") }
                    .onChange(of: seasonalIcon) { SeasonalIcon.apply() }
            } header: {
                Text("App icon")
            } footer: {
                Text("The icon becomes the month's plant from the herbarium. It changes the first time you open Fallow in a new month, and iOS shows a short note when it does.")
            }

            Section {
                Toggle(isOn: settingBinding(\.widgetIntention)) { Text("Show the month's intention") }
                Toggle(isOn: settingBinding(\.widgetRhythms)) { Text("Show and tick rhythms") }
                Toggle(isOn: settingBinding(\.watchExerciseSteps)) { Text("Show exercise steps on the watch") }
            } header: {
                Text("Widgets and Apple Watch")
            } footer: {
                Text("By default widgets and the Apple Watch show only dates and counts. What you turn on here is kept unencrypted outside the vault, so it can show on the Home Screen, the Lock Screen and the watch face.")
            }

            Section {
                Picker(selection: $lockDelay) {
                    ForEach(LockDelay.allCases) { delay in
                        Text(delay.label).tag(delay.rawValue)
                    }
                } label: {
                    Label { Text("Lock when I leave Fallow") } icon: { Image(systemName: "timer") }
                }
                Button {
                    vault.lock()
                } label: {
                    Label { Text("Lock now") } icon: { Image(systemName: "lock") }
                }
                Button(role: .destructive) {
                    confirmErase = true
                } label: {
                    Label { Text("Erase everything") } icon: { Image(systemName: "trash") }
                }
            } header: {
                Text("Privacy")
            } footer: {
                Text("With a delay, coming back soon after does not ask for Face ID again; the App Switcher still shows only a leaf. If you turn off the iPhone passcode, iOS removes this key and the journal on this iPhone can no longer be opened. The iCloud backup can bring it back.")
            }

            Section {
                Button {
                    Hints.showAgainOnNextLaunch()
                    hintsAgain = true
                } label: {
                    Label { Text("Show hints again") } icon: { Image(systemName: "lightbulb") }
                }
                .disabled(hintsAgain)
            } header: {
                Text("Hints")
            } footer: {
                if hintsAgain {
                    Text("They show again the next time you open Fallow.")
                } else {
                    Text("Short hints about what is not obvious at first sight, one at a time.")
                }
            }

            Section {
                LabeledContent {
                    Text(Bundle.main.appVersion)
                } label: {
                    Text("Version")
                }
                if WhatsNew.latest != nil {
                    Button {
                        showingWhatsNew = WhatsNew.latest
                    } label: {
                        Label { Text("What's new") } icon: { Image(systemName: "sparkles") }
                    }
                }
            }
        }
        .onAppear { claudeInMe = vault.contents?.coach?.consent != true }
        .sheet(item: $showingWhatsNew) { edition in
            WhatsNewView(edition: edition)
        }
        .confirmationDialog(
            Text("Erase everything?"),
            isPresented: $confirmErase,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                try? vault.eraseEverything()
            } label: {
                Text("Erase from this iPhone")
            }
            Button(role: .destructive) {
                // The backup goes first, so the first-run screen does not still find it.
                Task {
                    try? await backup.deleteBackup()
                    try? vault.eraseEverything()
                }
            } label: {
                Text("Erase here and in iCloud")
            }
        } message: {
            Text("This deletes your journal and its key from this iPhone. With iCloud, the backup and its key go too. It cannot be undone.")
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
    }
}

extension SettingsView {
    fileprivate func settingBinding<Value>(_ path: WritableKeyPath<VaultSettings, Value>) -> Binding<Value> {
        Binding(
            get: { (vault.contents?.settings ?? VaultSettings())[keyPath: path] },
            set: { value in try? vault.update { $0.settings[keyPath: path] = value } }
        )
    }

    @ViewBuilder
    fileprivate func reminderToggle(_ title: LocalizedStringResource, value: Binding<Int?>, fallback: Int) -> some View {
        Toggle(isOn: Binding(
            get: { value.wrappedValue != nil },
            set: { value.wrappedValue = $0 ? fallback : nil }
        )) {
            Text(title)
        }
        if let minutes = value.wrappedValue {
            DatePicker(
                selection: Binding(
                    get: { VaultSettings.date(fromMinutes: minutes) },
                    set: { value.wrappedValue = VaultSettings.minutes(from: $0) }
                ),
                displayedComponents: .hourAndMinute
            ) {
                Text("Time")
            }
        }
    }
}

/// Languages the app ships with. English is the default.
enum AppLanguage: String, CaseIterable {
    case english = "en"
    case romanian = "ro"

    static func current(_ locale: Locale) -> AppLanguage {
        let code = Bundle.main.preferredLocalizations.first ?? locale.language.languageCode?.identifier ?? "en"
        return AppLanguage(rawValue: code) ?? .english
    }

    var displayName: String {
        switch self {
        case .english: "English"
        case .romanian: "Română"
        }
    }
}

extension Bundle {
    var appVersion: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}
