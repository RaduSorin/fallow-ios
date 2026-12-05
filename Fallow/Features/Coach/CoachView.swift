import SwiftUI
import TipKit
import UIKit

/// Me → Claude: a gentle coach to talk to. The conversation and the note stay in the vault.
struct CoachView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    let client: CoachClient

    @State private var email: String?
    @State private var draft = ""
    @State private var sending = false
    /// Claude's answer while it is being written; saved to the vault once it is complete.
    @State private var streaming: String?
    @State private var problem: LocalizedStringResource?
    @State private var showingNote = false
    @State private var proposal: String?
    @State private var confirmClear = false
    @State private var showingHistory = false
    @State private var saved: LocalizedStringResource?

    init(client: CoachClient = .live()) {
        self.client = client
        _email = State(initialValue: client.signedInEmail)
    }

    private var english: Bool { AppLanguage.current(locale) == .english }
    private var coach: CoachState { vault.contents?.coach ?? CoachState() }

    var body: some View {
        Group {
            if !client.isConfigured {
                ComingSoon(text: "Claude will be here once the connection to Kitchen Tales is set up.")
            } else if email == nil {
                CoachSignIn(client: client) { email = client.signedInEmail }
            } else if !coach.consent {
                consent
            } else {
                conversation
            }
        }
        .navigationTitle(Text(verbatim: "Claude"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if email != nil && coach.consent {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingHistory = true } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel(Text("Conversations"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: startNew) {
                        Image(systemName: "square.and.pencil")
                    }
                    .disabled(coach.messages.isEmpty || sending)
                    .accessibilityLabel(Text("New conversation"))
                }
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
        }
        .sheet(isPresented: $showingNote) {
            CoachNoteEditor(note: coach.note) { text in update { $0.note = text } }
        }
        .sheet(item: Binding(get: { proposal.map { Proposal(text: $0) } }, set: { proposal = $0?.text })) { item in
            CoachNoteEditor(note: coach.note.isEmpty ? item.text : coach.note + "\n" + item.text, proposed: true) { text in
                update { $0.note = text }
            }
        }
        .sheet(isPresented: $showingHistory) {
            CoachHistory(
                current: coach.messages.isEmpty ? nil : CoachState.Conversation(id: "current", messages: coach.messages),
                past: coach.past,
                onOpen: { id in
                    guard !sending else { return }
                    problem = nil
                    update { $0.open(id) }
                },
                onNew: startNew,
                onDelete: { id in
                    if id == "current" {
                        update { $0.messages = [] }
                    } else {
                        update { $0.deletePast(id) }
                    }
                }
            )
        }
        .alert(Text(saved ?? ""), isPresented: Binding(get: { saved != nil }, set: { if !$0 { saved = nil } })) {
            Button { saved = nil } label: { Text("OK") }
        }
        .confirmationDialog(Text("Delete this conversation?"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(role: .destructive) { update { $0.messages = [] } } label: { Text("Delete") }
        } message: {
            Text("The note stays. Only the messages on this iPhone are deleted.")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { keepDraft() }
        }
        .onAppear {
            // What was being written when Fallow locked.
            if draft.isEmpty, let kept = coach.draft { draft = kept }
        }
    }

    private struct Proposal: Identifiable {
        let text: String
        var id: String { text }
    }

    private func update(_ change: (inout CoachState) -> Void) {
        try? vault.update { contents in
            var state = contents.coach ?? CoachState()
            change(&state)
            contents.coach = state
        }
    }

    /// Like `update`, but also when Fallow locked meanwhile: saved at the next unlock.
    private func updateWhenOpen(_ change: @escaping (inout CoachState) -> Void) {
        vault.updateWhenOpen { contents in
            var state = contents.coach ?? CoachState()
            change(&state)
            contents.coach = state
        }
    }

    /// Fallow locks when it leaves the screen: what is written to Claude so far stays in the
    /// vault (encrypted) and comes back after Face ID.
    private func keepDraft() {
        guard vault.state == .unlocked else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft
        guard text != coach.draft else { return }
        update { $0.draft = text }
    }

    // MARK: Consent

    private var consent: some View {
        NotebookPage {
            SpecimenLabel(text: "Before you start")
            Text("Talk with Claude")
                .font(.notebookTitle())
            Text("Claude answers like a gentle coach: short, practical, without judging. It is not therapy and not a doctor.")
                .foregroundStyle(Theme.inkMuted)
            NotebookCard {
                SpecimenLabel(text: "What is sent")
                Text("Only what you write here, the recent messages, your note \"What Claude knows about me\" and what you allow below. Never your journal. Nothing is kept on the server; the conversation stays encrypted on this iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                levelPicker
            }
            Button {
                update { $0.consent = true }
            } label: {
                Text("Start").frame(maxWidth: .infinity)
            }
            .buttonStyle(.fallowPrimary)
            .controlSize(.large)
        }
    }

    private var levelPicker: some View {
        Picker(selection: Binding(get: { coach.level }, set: { level in update { $0.level = level } })) {
            Text("Only the conversation").tag(CoachState.Level.chat)
            Text("The month's intention").tag(CoachState.Level.intention)
            Text("The intention and the month's numbers").tag(CoachState.Level.month)
        } label: {
            Text("Claude also sees")
        }
        .pickerStyle(.inline)
    }

    // MARK: Conversation

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        seesChip
                        if coach.messages.isEmpty {
                            HintView(ClaudeSiriHint())
                            starters
                        }
                        ForEach(Array(coach.messages.enumerated()), id: \.element.id) { index, message in
                            if index == 0 || !Calendar.current.isDate(message.at, inSameDayAs: coach.messages[index - 1].at) {
                                Text(message.at, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute())
                                    .specimen()
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 4)
                            }
                            LetterLine(message: message, onKeep: { text in
                                ClaudeHoldHint().invalidate(reason: .actionPerformed)
                                keepInJournal(text)
                            }, onRemember: { text in
                                ClaudeHoldHint().invalidate(reason: .actionPerformed)
                                addToNote(text)
                            })
                                .id(message.id)
                        }
                        if !sending, coach.messages.contains(where: { $0.role == .assistant }) {
                            HintView(ClaudeHoldHint())
                        }
                        if let streaming, !streaming.isEmpty {
                            LetterLine(message: .init(role: .assistant, text: streaming))
                        }
                        if sending {
                            // Until the answer is complete, so it is clear when Claude has finished.
                            ThinkingDots().id("typing")
                        }
                        if let problem {
                            Text(problem)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: coach.messages.count) {
                    guard let last = coach.messages.last?.id else { return }
                    withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                }
                .onChange(of: sending) {
                    guard sending else { return }
                    withAnimation { proxy.scrollTo("typing", anchor: .bottom) }
                }
                .onChange(of: streaming) {
                    guard streaming != nil else { return }
                    proxy.scrollTo("typing", anchor: .bottom)
                }
                .onAppear {
                    if let last = coach.messages.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            composer
        }
        .background(Theme.paper)
    }

    /// What Claude gets besides the conversation, always in sight; tap to change it.
    private var seesChip: some View {
        Menu {
            levelPicker
        } label: {
            Label { seesText } icon: { Image(systemName: "eye") }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.moss)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.moss.opacity(0.13), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel(Text("What Claude sees"))
        .accessibilityValue(seesText)
    }

    private var seesText: Text {
        switch coach.level {
        case .chat: Text("Sees only the conversation")
        case .intention: Text("Sees the month's intention")
        case .month: Text("Sees the intention and the month's numbers")
        }
    }

    /// An empty conversation: a question, and three ways to begin that fit the week.
    private var starters: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What is on your mind today?")
                .font(.notebookTitle(.title2).italic())
                .foregroundStyle(Theme.moss)
                .padding(.vertical, 12)
            ForEach(starterPrompts, id: \.self) { prompt in
                Button {
                    draft = prompt
                    send()
                } label: {
                    Text(verbatim: prompt)
                }
                .buttonStyle(.fallowRow)
                .disabled(sending)
            }
        }
    }

    private var starterPrompts: [String] {
        let isMonday = Calendar.current.component(.weekday, from: .now) == 2
        return [
            String(localized: "How is my intention for this month going?"),
            isMonday
                ? String(localized: "Help me with this week's worry list")
                : String(localized: "Help me get ready for this Friday"),
            String(localized: "I just need to let it out"),
        ]
    }

    private var canSend: Bool {
        !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// A line to write on, like the next line of a letter.
    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(text: $draft, axis: .vertical) { Text("Write to Claude") }
                .font(.notebookTitle(.body).italic())
                .foregroundStyle(Theme.ink)
                .lineLimit(1...6)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Theme.sage).frame(height: 1)
                }
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.onMoss)
                    .frame(width: 34, height: 34)
                    .background(Theme.moss, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.4)
            .accessibilityLabel(Text("Send"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Theme.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.cardBorder).frame(height: 1)
        }
    }

    private var menu: some View {
        Menu {
            Button { showingNote = true } label: { Label { Text("What Claude knows about me") } icon: { Image(systemName: "note.text") } }
            Button(action: remember) { Label { Text("Remember from this conversation") } icon: { Image(systemName: "sparkles") } }
                .disabled(coach.messages.isEmpty || sending)
            Menu {
                levelPicker
            } label: {
                Label { Text("What Claude sees") } icon: { Image(systemName: "eye") }
            }
            Divider()
            Button(role: .destructive) { confirmClear = true } label: { Label { Text("Delete this conversation") } icon: { Image(systemName: "trash") } }
                .disabled(coach.messages.isEmpty || sending)
            Button {
                client.signOut()
                email = nil
            } label: {
                Label { Text("Sign out of Kitchen Tales") } icon: { Image(systemName: "rectangle.portrait.and.arrow.right") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    /// Keeps one of Claude's answers as a note of today.
    private func keepInJournal(_ text: String) {
        let day = DayKey.string(.now)
        try? vault.update { contents in
            contents.save(Note(date: day, month: .current(), kind: .free, title: "Claude", text: text))
        }
        saved = "Kept in your journal."
    }

    /// Opens the note "What Claude knows about me" with this answer added at the end, to edit first.
    private func addToNote(_ text: String) {
        proposal = text
    }

    private func startNew() {
        guard !sending else { return }
        problem = nil
        draft = ""
        update { $0.startNew() }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let contents = vault.contents else { return }
        draft = ""
        problem = nil
        update {
            $0.append(.init(role: .user, text: text))
            $0.draft = nil
        }
        let state = vault.contents?.coach ?? CoachState()
        let context = contents.coachContext(state.level, english: english)
        sending = true
        streaming = ""
        // A little time if Fallow leaves the screen while Claude writes, so the answer can finish.
        let work = BackgroundWork.begin("Claude answer")
        Task {
            var text = ""
            defer {
                sending = false
                streaming = nil
                work.end()
            }
            do {
                for try await piece in client.chatStream(state.messages, note: state.note, context: context, english: english) {
                    text += piece
                    streaming = text
                }
                let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !answer.isEmpty else { throw CoachError.server("") }
                // Fallow may have locked meanwhile: then the answer is saved after Face ID.
                updateWhenOpen { $0.append(.init(role: .assistant, text: answer)) }
            } catch {
                // What already arrived stays, so a dropped connection does not lose the answer.
                let partial = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !partial.isEmpty { updateWhenOpen { $0.append(.init(role: .assistant, text: partial + " …")) } }
                show(error)
            }
        }
    }

    private func remember() {
        let state = coach
        sending = true
        Task {
            defer { sending = false }
            do {
                let text = try await client.proposeMemory(state.messages, note: state.note, english: english)
                if text.isEmpty {
                    problem = "Nothing new to add to the note."
                } else {
                    proposal = text
                }
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: Error) {
        switch error as? CoachError {
        case .signedOut:
            email = nil
        case .offline:
            problem = "No connection. Your message is saved; send another when you are online."
        case .server(let message) where !message.isEmpty:
            problem = "\(message)"
        default:
            problem = "Claude cannot answer right now. Try again in a moment."
        }
    }
}

/// One message, set like a letter: Claude's answer in serif on the page, what you wrote on the
/// right in a deeper green italic, with a rule on its right edge.
private struct LetterLine: View {
    let message: CoachState.Message
    var onKeep: ((String) -> Void)? = nil
    var onRemember: ((String) -> Void)? = nil

    var body: some View {
        if message.role == .user {
            Text(message.text)
                .font(.notebookTitle(.body).italic().weight(.medium))
                .foregroundStyle(Theme.letter)
                .multilineTextAlignment(.trailing)
                .lineSpacing(2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 12)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(Theme.letter.opacity(0.7)).frame(width: 2)
                }
                .padding(.leading, 40)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("You: \(message.text)"))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "Claude").specimen()
                Text(message.text)
                    .font(.notebookTitle(.body))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .contextMenu {
                if let onKeep {
                    Button { onKeep(message.text) } label: {
                        Label { Text("Keep in my journal") } icon: { Image(systemName: "book.closed") }
                    }
                }
                if let onRemember {
                    Button { onRemember(message.text) } label: {
                        Label { Text("Add to what Claude knows about me") } icon: { Image(systemName: "note.text.badge.plus") }
                    }
                }
                Button { UIPasteboard.general.string = message.text } label: {
                    Label { Text("Copy") } icon: { Image(systemName: "doc.on.doc") }
                }
            }
        }
    }
}

/// Earlier conversations: open one to continue it, swipe to delete, or start a new one.
private struct CoachHistory: View {
    @Environment(\.dismiss) private var dismiss
    let current: CoachState.Conversation?
    let past: [CoachState.Conversation]
    let onOpen: (CoachState.Conversation.ID) -> Void
    let onNew: () -> Void
    let onDelete: (CoachState.Conversation.ID) -> Void

    @State private var confirmAll = false

    var body: some View {
        NavigationStack {
            List {
                if let current {
                    Section {
                        row(current)
                            .swipeActions { deleteButton(current.id) }
                    } header: {
                        Text("Now")
                    }
                }
                Section {
                    if past.isEmpty {
                        Text("Earlier conversations will be kept here when you start a new one.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkMuted)
                    }
                    ForEach(past) { conversation in
                        Button {
                            onOpen(conversation.id)
                            dismiss()
                        } label: {
                            row(conversation)
                        }
                        .swipeActions { deleteButton(conversation.id) }
                        .contextMenu { deleteButton(conversation.id) }
                    }
                } header: {
                    Text("Earlier")
                }
                if !past.isEmpty {
                    Section {
                        Button(role: .destructive) { confirmAll = true } label: {
                            Label { Text("Delete earlier conversations") } icon: { Image(systemName: "trash") }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(Text("Conversations"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Close") } }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        onNew()
                        dismiss()
                    } label: {
                        Label { Text("New conversation") } icon: { Image(systemName: "square.and.pencil") }
                    }
                    .disabled(current == nil)
                }
            }
            .confirmationDialog(Text("Delete earlier conversations?"), isPresented: $confirmAll, titleVisibility: .visible) {
                Button(role: .destructive) {
                    for conversation in past { onDelete(conversation.id) }
                } label: { Text("Delete") }
            } message: {
                Text("The note stays. Only the messages on this iPhone are deleted.")
            }
        }
    }

    private func row(_ conversation: CoachState.Conversation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: conversation.title)
                .font(.notebookTitle(.body))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            Text(conversation.lastAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                .font(.caption)
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func deleteButton(_ id: CoachState.Conversation.ID) -> some View {
        Button(role: .destructive) { onDelete(id) } label: {
            Label { Text("Delete") } icon: { Image(systemName: "trash") }
        }
    }
}

/// Shown for as long as Claude is answering, so its end is clear: four dots in the app's greens
/// that rise and swell one after another, like a small wave. With Reduce Motion they stay still.
struct ThinkingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let shades: [Color] = [Theme.moss, Theme.sage, Theme.moss.opacity(0.55), Theme.sage.opacity(0.65)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 6) {
                ForEach(shades.indices, id: \.self) { index in
                    let wave = sin(time * 2.6 - Double(index) * 0.7)
                    Circle()
                        .fill(shades[index])
                        .frame(width: 8, height: 8)
                        .scaleEffect(reduceMotion ? 1 : 0.75 + 0.3 * (wave + 1) / 2)
                        .offset(y: reduceMotion ? 0 : -5 * max(0, wave))
                }
            }
            .frame(height: 20, alignment: .bottom)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Claude is writing"))
    }
}

/// Signing in with the Kitchen Tales account, once per iPhone.
private struct CoachSignIn: View {
    let client: CoachClient
    let onDone: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var working = false
    @State private var problem: LocalizedStringResource?

    var body: some View {
        Form {
            Section {
                TextField(text: $email) { Text("Email") }
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField(text: $password) { Text("Password") }
                    .textContentType(.password)
            } header: {
                Text("Your Kitchen Tales account")
            } footer: {
                Text("For now, Claude in Fallow runs through Kitchen Tales. Sign in once; only a sign-in token stays on this iPhone, in the Keychain.")
            }
            if let problem {
                Section { Text(problem).foregroundStyle(.red) }
            }
            Section {
                Button(action: signIn) {
                    if working { ProgressView() } else { Text("Sign in") }
                }
                .disabled(working || email.isEmpty || password.isEmpty)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
    }

    private func signIn() {
        working = true
        problem = nil
        Task {
            defer { working = false }
            do {
                try await client.signIn(email: email, password: password)
                password = ""
                onDone()
            } catch CoachError.wrongPassword {
                problem = "That email and password do not match a Kitchen Tales account."
            } catch CoachError.newPasswordRequired {
                problem = "This account still has its temporary password. Sign in to Kitchen Tales once to choose your own, then come back."
            } catch CoachError.offline {
                problem = "No connection. Try again when you are online."
            } catch {
                problem = "Signing in did not work. Try again in a moment."
            }
        }
    }
}

/// "What Claude knows about me": written and approved by the person, sent with every message.
private struct CoachNoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    let proposed: Bool
    let onSave: (String) -> Void

    init(note: String, proposed: Bool = false, onSave: @escaping (String) -> Void) {
        _text = State(initialValue: note)
        self.proposed = proposed
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $text, axis: .vertical) { Text("What helps you, what you avoid, where you left off…") }
                        .lineLimit(6...20)
                } footer: {
                    if proposed {
                        Text("Claude proposed the last lines. Change or delete anything before saving.")
                    } else {
                        Text("Claude reads this with every message. Keep only what you are happy to share.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(Text("What Claude knows about me"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel") } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave(String(text.prefix(CoachState.maxNote)))
                        dismiss()
                    } label: { Text("Save") }
                }
            }
        }
    }
}
