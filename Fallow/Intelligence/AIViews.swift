import SwiftUI

/// Who writes the month summary and the intention ideas.
/// Claude, when the person set it up in Me (signed in and agreed): it speaks the app's language,
/// Romanian too, and is asked only after the person confirms what is sent. Otherwise Apple
/// Intelligence, on this iPhone, where it speaks the app's language. Nil: neither is there.
enum MonthHelper: Equatable {
    case claude
    case onDevice

    static func pick(claudeReady: Bool, onDeviceAvailable: Bool) -> MonthHelper? {
        if claudeReady { return .claude }
        if onDeviceAvailable { return .onDevice }
        return nil
    }

    @MainActor
    static func current(vault: Vault, client: CoachClient) -> MonthHelper? {
        let claudeReady = client.isConfigured && client.signedInEmail != nil && vault.contents?.coach?.consent == true
        return pick(claudeReady: claudeReady, onDeviceAvailable: OnDeviceAI.isAvailable)
    }

    /// The longest month text sent to Claude (the server cuts at 12,000 characters).
    static let claudeCharacters = 10_000

    var icon: String {
        switch self {
        case .claude: "sparkles"
        case .onDevice: "apple.intelligence"
        }
    }

    @MainActor
    func summary(plan: MonthPlan?, notes: [Note], client: CoachClient) async throws -> String {
        switch self {
        case .claude:
            let month = OnDeviceAI.digest(plan: plan, notes: notes, limit: Self.claudeCharacters)
            return try await client.summarize(month: month, english: OnDeviceAI.appLanguage != "ro")
        case .onDevice:
            return try await OnDeviceAI.monthSummary(plan: plan, notes: notes)
        }
    }

    @MainActor
    func ideas(plan: MonthPlan?, notes: [Note], client: CoachClient) async throws -> [String] {
        switch self {
        case .claude:
            let month = OnDeviceAI.digest(plan: plan, notes: notes, limit: Self.claudeCharacters)
            return try await client.intentionIdeas(month: month, english: OnDeviceAI.appLanguage != "ro")
        case .onDevice:
            return try await OnDeviceAI.intentionIdeas(plan: plan, notes: notes)
        }
    }
}

/// Why it did not work, in words the person can act on.
private func helperProblem(_ error: Error, helper: MonthHelper) -> LocalizedStringResource {
    guard helper == .claude else { return "Apple Intelligence could not help this time." }
    switch error as? CoachError {
    case .offline: return "No connection. Try again when you are online."
    case .signedOut: return "Sign in to Claude again in Me, then try again."
    case .server(let message) where !message.isEmpty: return "\(message)"
    default: return "Claude cannot answer right now. Try again in a moment."
    }
}

/// In the reflection: "Summarize my month", by Claude or by Apple Intelligence.
struct MonthSummarySection: View {
    let helper: MonthHelper
    let plan: MonthPlan?
    let notes: [Note]
    var client: CoachClient = .live()
    /// Adds the summary to the "What changed?" answer.
    let onUse: (String) -> Void

    @State private var summary: String?
    @State private var working = false
    @State private var problem: LocalizedStringResource?
    @State private var confirming = false

    var body: some View {
        Section {
            if let summary {
                Text(summary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Button { onUse(summary) } label: {
                    Label { Text("Add to “What changed?”") } icon: { Image(systemName: "text.badge.plus") }
                }
            }
            Button {
                if helper == .claude { confirming = true } else { Task { await run() } }
            } label: {
                HStack {
                    Label {
                        if summary == nil { Text("Summarize my month") } else { Text("Try again") }
                    } icon: {
                        Image(systemName: helper.icon)
                    }
                    if working {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(working || notes.isEmpty)
            .accessibilityIdentifier("reflection.summarize")
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        } header: {
            if helper == .claude { Text(verbatim: "Claude") } else { Text("Apple Intelligence") }
        } footer: {
            if helper == .claude {
                Text("Your intention, the sign and this month's notes go to Claude through your Kitchen Tales account, only for this answer. Nothing is kept there.")
            } else {
                Text("Made on this iPhone from your notes. Nothing leaves it.")
            }
        }
        .confirmationDialog(Text("Send this month's notes to Claude?"), isPresented: $confirming, titleVisibility: .visible) {
            Button { Task { await run() } } label: { Text("Send to Claude") }
            Button(role: .cancel) { } label: { Text("Cancel") }
        } message: {
            Text("Claude reads the intention, the sign and the text of this month's notes to write the summary. Nothing is kept on the server.")
        }
    }

    private func run() async {
        working = true
        problem = nil
        defer { working = false }
        do {
            summary = try await helper.summary(plan: plan, notes: notes, client: client)
        } catch {
            problem = helperProblem(error, helper: helper)
        }
    }
}

/// In the planner: three ideas for the intention, from the month before.
struct IntentionIdeasRow: View {
    let helper: MonthHelper
    let plan: MonthPlan?
    let notes: [Note]
    var client: CoachClient = .live()
    let onPick: (String) -> Void

    @State private var ideas: [String] = []
    @State private var working = false
    @State private var problem: LocalizedStringResource?
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if helper == .claude { confirming = true } else { Task { await run() } }
            } label: {
                HStack {
                    Label { Text("Suggest intentions") } icon: { Image(systemName: helper.icon) }
                    if working {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(working)
            ForEach(ideas, id: \.self) { idea in
                Button { onPick(idea) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(idea)
                            .font(.notebookTitle(.subheadline).italic())
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "plus.circle")
                            .foregroundStyle(Theme.moss)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Use as the intention"))
            }
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .confirmationDialog(Text("Send last month's notes to Claude?"), isPresented: $confirming, titleVisibility: .visible) {
            Button { Task { await run() } } label: { Text("Send to Claude") }
            Button(role: .cancel) { } label: { Text("Cancel") }
        } message: {
            Text("Claude reads the intention, the sign and the text of last month's notes to suggest three intentions. Nothing is kept on the server.")
        }
    }

    private func run() async {
        working = true
        problem = nil
        defer { working = false }
        do {
            ideas = try await helper.ideas(plan: plan, notes: notes, client: client)
        } catch {
            problem = helperProblem(error, helper: helper)
        }
    }
}
