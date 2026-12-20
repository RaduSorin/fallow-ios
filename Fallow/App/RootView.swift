import SwiftUI

/// The main sections of the app, shown as tabs at the bottom. Claude is a tab only once it is set
/// up (signed in and agreed to what is sent); until then it is a row in Me.
enum AppTab: String, CaseIterable, Identifiable {
    case today, month, herbarium, claude, me

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .today: "Today"
        case .month: "Month"
        case .herbarium: "Herbarium"
        case .claude: "Claude"
        case .me: "Me"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "sun.horizon"
        case .month: "moon"
        case .herbarium: "leaf"
        case .claude: "quote.bubble"
        case .me: "person.crop.circle"
        }
    }
}

/// Decides what to show: first-run setup, the lock screen or the app.
struct RootView: View {
    @Environment(Vault.self) private var vault

    var body: some View {
        switch vault.state {
        case .notSetUp: SetupFlow()
        case .locked: LockView()
        case .unlocked: MainTabs()
        }
    }
}

struct MainTabs: View {
    @Environment(Vault.self) private var vault
    @Environment(ExerciseRun.self) private var run
    @Environment(Router.self) private var router
    @State private var selection: AppTab = .today
    /// The plant chosen in the moment, to land in the herbarium.
    @State private var landing: String?
    /// Plants put off with "Later" while the app is open: they wait in the herbarium.
    @State private var later: Set<String> = []
    /// A note that was being written when Fallow locked, opened again after Face ID.
    @State private var resumed: Note?
    @State private var whatsNew: WhatsNew.Edition?

    /// The plant to show in the moment now, if any.
    private var coming: Herb? {
        guard selection != .herbarium, landing == nil, run.session == nil,
              let book = vault.contents?.herbarium, book.quiet != true,
              let id = book.pending.first(where: { !later.contains($0) && !(book.found ?? []).contains($0) }) else { return nil }
        return Herb.find(id)
    }

    /// Plants of the new catalogue found in what was already written, shown together once.
    private var found: [Herb] {
        guard selection != .herbarium, landing == nil, run.session == nil,
              let book = vault.contents?.herbarium, book.quiet != true else { return [] }
        return book.foundPending.filter { !later.contains($0) }.compactMap(Herb.find)
    }

    var body: some View {
        tabs
            .overlay {
                if !found.isEmpty {
                    FoundMoment(herbs: found) {
                        landing = found.first?.id
                        selection = .herbarium
                    } onLater: {
                        withAnimation { later.formUnion(found.map(\.id)) }
                    }
                    .transition(.opacity)
                } else if let herb = coming {
                    HerbMoment(herb: herb) {
                        landing = herb.id
                        selection = .herbarium
                    } onLater: {
                        withAnimation { _ = later.insert(herb.id) }
                    }
                    .id(herb.id)
                    .transition(.opacity)
                }
            }
            // A guided exercise covers everything; it comes back after the vault opens again.
            .fullScreenCover(item: Binding(get: { run.session }, set: { _ in })) { _ in
                ExerciseSessionView()
            }
            // Takes in what widgets and Siri left in the sealed inbox while Fallow was locked.
            .sheet(item: $resumed) { note in
                NoteEditor(note: note, isNew: !(vault.contents?.notes.contains(where: { $0.id == note.id }) ?? false))
            }
            .sheet(item: $whatsNew) { edition in
                WhatsNewView(edition: edition)
            }
            .task {
                SharedBridge.drain(into: vault)
                vault.removeUnusedPhotos()
                if run.session == nil, let draft = vault.contents?.draft { resumed = draft }
                // Once after an update: what came in it.
                if resumed == nil, run.session == nil, let created = vault.contents?.createdAt {
                    whatsNew = WhatsNew.take(vaultCreated: created)
                }
                // Last nights from Apple Health, for a sleep rhythm.
                await SleepSync.run(vault)
                // Weekly letters kept before their asterisks were fixed.
                var copy = vault.contents
                if copy?.cleanKeptLetters() == true {
                    try? vault.update { _ = $0.cleanKeptLetters() }
                }
                // Moods with Apple Health, both ways, when that is on.
                await MoodSync.run(vault)
            }
            .onChange(of: router.pending, initial: true) { _, route in
                guard let route else { return }
                // Claude is a tab only once it is set up; until then it lives in Me.
                selection = visibleTabs.contains(route.tab) ? route.tab : .me
                if route == .today || route == .exercise || route == .claude || route == .promise { router.pending = nil }
            }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            ForEach(visibleTabs) { tab in
                NavigationStack {
                    screen(for: tab)
                        .navigationTitle(Text(tab.title))
                }
                .tabItem { Label { Text(tab.title) } icon: { Image(systemName: tab.systemImage) } }
                .tag(tab)
            }
        }
    }

    private var visibleTabs: [AppTab] {
        let claudeReady = vault.contents?.coach?.consent == true
        return AppTab.allCases.filter { $0 != .claude || claudeReady }
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .today: TodayView()
        case .month: MonthView()
        case .herbarium: HerbariumView(landing: $landing)
        case .claude: CoachView()
        case .me: SettingsView()
        }
    }
}

#Preview {
    RootView()
        .environment(Vault(keyStore: InMemoryKeyStore(), fileURL: URL.temporaryDirectory.appending(path: "preview.fallow")))
        .environment(ExerciseRun())
        .environment(Router.shared)
        .environment(Backup(store: FolderBackupStore(url: URL.temporaryDirectory.appending(path: "preview.backup")), keys: InMemoryBackupKey()))
}
