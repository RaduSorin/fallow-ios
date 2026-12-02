import SwiftUI

/// On Sundays: a short letter from Claude about the week, written only from what the person lets
/// Claude see and this week's counts. Asked for by a tap, after showing what is sent.
struct SundayLetterCard: View {
    @Environment(Vault.self) private var vault
    @Environment(\.locale) private var locale
    var client: CoachClient = .live()

    @State private var confirming = false
    @State private var writing = false
    @State private var kept = false
    @State private var problem: LocalizedStringResource?

    private var sunday: String { DayKey.string(.now) }
    private var letter: String? { vault.contents?.weekLetters[sunday] }
    private var english: Bool { AppLanguage.current(locale) == .english }
    private var claudeReady: Bool {
        client.isConfigured && client.signedInEmail != nil && vault.contents?.coach?.consent == true
    }

    var body: some View {
        if claudeReady || letter != nil {
            NotebookCard {
                SpecimenLabel(text: "Sunday letter")
                if let letter {
                    Text(letter)
                        .font(.notebookTitle(.body))
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Theme.sage).frame(width: 2)
                        }
                    Button(action: keep) {
                        Label {
                            if kept { Text("Kept in your journal") } else { Text("Keep the letter in my journal") }
                        } icon: {
                            Image(systemName: kept ? "checkmark" : "book.closed")
                        }
                    }
                    .buttonStyle(.fallowSecondary)
                    .disabled(kept)
                } else {
                    Text("Claude can look back on your week with you, in a few lines.")
                        .foregroundStyle(Theme.inkMuted)
                    Button {
                        confirming = true
                    } label: {
                        HStack {
                            Label { Text("Ask for this week's letter") } icon: { Image(systemName: "sparkles") }
                            if writing { ProgressView() }
                        }
                    }
                    .buttonStyle(.fallowSecondary)
                    .disabled(writing)
                }
                if let problem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
            .confirmationDialog(Text("Ask Claude for this week's letter?"), isPresented: $confirming, titleVisibility: .visible) {
                Button { Task { await write() } } label: { Text("Send to Claude") }
                Button(role: .cancel) { } label: { Text("Cancel") }
            } message: {
                Text("Claude gets what you let it see in the Claude tab and this week's counts (rhythms, Fridays, days, pauses), never your notes. Nothing is kept on the server.")
            }
        }
    }

    private func write() async {
        guard let contents = vault.contents else { return }
        writing = true
        problem = nil
        defer { writing = false }
        let level = contents.coach?.level ?? .intention
        let facts = contents.weekDigest(level: level, english: english)
        let ask = english
            ? "It is Sunday. Write me a short, warm letter about my week (under 120 words), from the facts in the context only. Notice one thing I did for myself, be kind about what was hard, and end with one small, gentle idea for the week ahead or for Friday. No lists."
            : "E duminică. Scrie-mi o scrisoare scurtă și caldă despre săptămâna mea (sub 120 de cuvinte), doar din faptele din context. Observă un lucru pe care l-am făcut pentru mine, fii blând cu ce a fost greu și încheie cu o idee mică și blândă pentru săptămâna care vine sau pentru vineri. Fără liste."
        do {
            let text = try await client.chat([.init(role: .user, text: ask)], note: contents.coach?.note ?? "", context: facts, english: english)
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw CoachError.server("") }
            let day = sunday
            try? vault.update { $0.weekLetters[day] = clean }
        } catch {
            switch error as? CoachError {
            case .offline: problem = "No connection. Try again when you are online."
            case .signedOut: problem = "Sign in to Claude again in Me, then try again."
            default: problem = "Claude cannot answer right now. Try again in a moment."
            }
        }
    }

    private func keep() {
        guard let letter else { return }
        let day = sunday
        try? vault.update { contents in
            contents.save(Note(date: day, month: .current(), kind: .free, title: String(localized: "Sunday letter"), text: letter))
        }
        kept = true
    }
}
