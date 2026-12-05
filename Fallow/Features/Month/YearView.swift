import SwiftUI
import UIKit

/// "My year in Fallow": each month with its intention and its plant, the Fridays, what helped
/// most, and, if the person asks, a letter from Claude. Worked out on this iPhone from the vault.
struct YearView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.locale) private var locale
    let year: Int
    var client: CoachClient = .live()

    @State private var confirming = false
    @State private var writing = false
    @State private var problem: LocalizedStringResource?
    @State private var kept = false
    @State private var shareImage: Image?

    private var summary: YearSummary? { vault.contents.map { YearSummary($0, year: year) } }
    private var letter: String? { vault.contents?.yearLetters[String(year)] }
    private var english: Bool { AppLanguage.current(locale) == .english }
    private var claudeReady: Bool {
        client.isConfigured && client.signedInEmail != nil && vault.contents?.coach?.consent == true
    }

    var body: some View {
        NotebookPage {
            if let summary {
                YearCover(summary: summary)
                helped(summary)
                if let fullest = summary.fullest {
                    NotebookCard {
                        SpecimenLabel(text: "The fullest month")
                        Text(verbatim: monthName(fullest.id))
                            .font(.notebookTitle(.title3))
                        if !fullest.intention.isEmpty {
                            Text(verbatim: fullest.intention)
                                .font(.notebookTitle(.body).italic())
                                .foregroundStyle(Theme.moss)
                        }
                        Text("\(fullest.fridaysDone) Fridays done")
                            .foregroundStyle(Theme.inkMuted)
                    }
                }
                letterCard(summary)
            }
        }
        .navigationTitle(Text(verbatim: String(year)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let shareImage {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: shareImage, preview: SharePreview(Text("My year in Fallow"), image: shareImage)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Save or share as an image"))
                }
            }
        }
        .task { renderShareImage() }
        .confirmationDialog(Text("Ask Claude for a letter about your year?"), isPresented: $confirming, titleVisibility: .visible) {
            Button { Task { await writeLetter() } } label: { Text("Send to Claude") }
            Button(role: .cancel) { } label: { Text("Cancel") }
        } message: {
            Text("Claude reads only each month's intention and the numbers on this page, never your journal. Nothing is kept on the server.")
        }
    }

    private func monthName(_ month: MonthID) -> String {
        let name = month.name
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    @ViewBuilder
    private func helped(_ summary: YearSummary) -> some View {
        if !summary.helped.isEmpty {
            NotebookCard {
                SpecimenLabel(text: "What helped most")
                ForEach(summary.helped) { item in
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "leaf")
                            .foregroundStyle(Theme.moss)
                        Text(verbatim: item.title)
                        Spacer(minLength: 8)
                        Text("\(item.yes)× it fitted")
                            .font(.footnote)
                            .foregroundStyle(Theme.inkMuted)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func letterCard(_ summary: YearSummary) -> some View {
        NotebookCard {
            SpecimenLabel(text: "A letter from Claude")
            if let letter {
                Text(letter)
                    .font(.notebookTitle(.body))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Theme.sage).frame(width: 2)
                    }
                Button(action: keepInJournal) {
                    Label {
                        if kept { Text("Kept in your journal") } else { Text("Keep the letter in my journal") }
                    } icon: {
                        Image(systemName: kept ? "checkmark" : "book.closed")
                    }
                }
                .buttonStyle(.fallowSecondary)
                .disabled(kept)
            } else if claudeReady {
                Text("Claude can write you a short letter about your year, from your intentions and these numbers only.")
                    .foregroundStyle(Theme.inkMuted)
                Button {
                    confirming = true
                } label: {
                    HStack {
                        Label { Text("Ask Claude for a letter") } icon: { Image(systemName: "sparkles") }
                        if writing {
                            ProgressView()
                        }
                    }
                }
                .buttonStyle(.fallowSecondary)
                .disabled(writing || summary.isEmpty)
            } else {
                Text("Set up Claude in Me to get a letter about your year.")
                    .foregroundStyle(Theme.inkMuted)
            }
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
    }

    private func writeLetter() async {
        guard let summary else { return }
        writing = true
        problem = nil
        defer { writing = false }
        let ask = english
            ? "Write me a short, warm end-of-year letter (under 180 words) about my \(year) in Fallow, from the facts in the context only. Speak to me directly, notice what I kept choosing for myself, name one thing that helped, and end with a gentle thought for the new year. No lists, no advice on what I must do."
            : "Scrie-mi o scrisoare scurtă și caldă de final de an (sub 180 de cuvinte) despre anul meu \(year) în Fallow, doar din faptele din context. Vorbește-mi direct, observă ce am ales iar și iar pentru mine, numește un lucru care m-a ajutat și încheie cu un gând blând pentru anul nou. Fără liste, fără sfaturi despre ce trebuie să fac."
        do {
            let text = try await client.chat([.init(role: .user, text: ask)], note: "", context: summary.digest, english: english)
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw CoachError.server("") }
            try? vault.update { $0.yearLetters[String(year)] = clean }
        } catch {
            switch error as? CoachError {
            case .offline: problem = "No connection. Try again when you are online."
            case .signedOut: problem = "Sign in to Claude again in Me, then try again."
            default: problem = "Claude cannot answer right now. Try again in a moment."
            }
        }
    }

    private func keepInJournal() {
        guard let letter else { return }
        let day = DayKey.string(.now)
        try? vault.update { contents in
            contents.save(Note(date: day, month: .current(), kind: .free, title: String(localized: "My year in Fallow"), text: letter))
        }
        kept = true
    }

    /// The cover (months, plants and numbers, no journal text) as an image to save or share.
    private func renderShareImage() {
        guard let summary else { return }
        let renderer = ImageRenderer(
            content: YearCover(summary: summary)
                .padding(24)
                .frame(width: 390)
                .background(Theme.paper)
                .environment(\.locale, locale)
        )
        renderer.scale = 3
        if let image = renderer.uiImage {
            shareImage = Image(uiImage: image)
        }
    }
}

/// The year's first page: the title, each month with its intention and plant, and the numbers.
private struct YearCover: View {
    let summary: YearSummary

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("My year, \(String(summary.year))")
                .font(.notebookTitle(.largeTitle).italic())
                .foregroundStyle(Theme.moss)
            if summary.months.isEmpty {
                Text("No month was planned this year yet.")
                    .foregroundStyle(Theme.inkMuted)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(summary.months) { month in
                        MonthTile(month: month)
                    }
                }
            }
            HStack(spacing: 8) {
                stat(summary.fridaysDone, Text("Fridays done"))
                stat(summary.notes, Text("notes"))
                stat(summary.plants, Text("plants"))
            }
            if summary.pauses > 0 || summary.nightsKnown > 0 || summary.giftsGiven > 0 || summary.promisesKept > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    if summary.pauses > 0 {
                        Text("\(summary.pauses) times two minutes of breathing")
                    }
                    if summary.giftsGiven > 0 {
                        Text("\(summary.giftsGiven) gifts given to yourself")
                    }
                    if summary.promisesKept > 0 {
                        Text("\(summary.promisesKept) promises to yourself kept")
                    }
                    if let need = summary.mostFed {
                        Text("The need fed most: \(need)")
                    }
                    if summary.nightsKnown > 0 {
                        Text("\(summary.nightsInTime) of \(summary.nightsKnown) nights asleep in time")
                    }
                }
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
            }
        }
    }

    private func stat(_ value: Int, _ label: Text) -> some View {
        VStack(spacing: 2) {
            Text(value, format: .number)
                .font(.notebookTitle(.title2))
                .foregroundStyle(Theme.moss)
            label
                .font(.caption)
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.cardBorder))
    }
}

private struct MonthTile: View {
    let month: YearSummary.Month

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: month.id.firstDay().formatted(.dateTime.month(.abbreviated)))
                    .specimen()
                Spacer(minLength: 0)
                if month.plant {
                    Image(Herb.monthHerb(month.id).imageName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                }
            }
            Text(verbatim: month.intention.isEmpty ? "–" : month.intention)
                .font(.caption)
                .foregroundStyle(Theme.ink)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
        .padding(8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.cardBorder))
    }
}
