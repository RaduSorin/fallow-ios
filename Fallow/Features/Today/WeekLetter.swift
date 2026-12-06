import SwiftUI

// The weekly letter: on Sundays Claude writes a few lines about the week, from what the person
// lets Claude see and the week's counts. It arrives in an envelope on Today, opens with a small
// animation, and every letter stays in "My letters".

extension String {
    /// Claude's text with its Markdown (bold, italics) shown, not its asterisks. Line breaks stay.
    var markdownText: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: self, options: options)) ?? AttributedString(self)
    }

    /// The same text with the Markdown marks taken out, for a plain note.
    var withoutMarkdown: String {
        String(markdownText.characters)
    }
}

extension VaultContents {
    /// The Sundays with a letter, newest first.
    var letterSundays: [String] {
        weekLetters.keys.sorted(by: >)
    }

    /// The newest letter up to today, if any.
    func latestLetter(upTo today: String) -> String? {
        letterSundays.first { $0 <= today }
    }

    func isOpened(_ sunday: String) -> Bool {
        openedLetters.contains(sunday)
    }

    mutating func markOpened(_ sunday: String) {
        if !openedLetters.contains(sunday) { openedLetters.append(sunday) }
    }

    /// Letters kept in the journal before the asterisks were fixed: plain text from now on.
    /// True when a note changed.
    @discardableResult
    mutating func cleanKeptLetters() -> Bool {
        let titles: Set<String> = ["Sunday letter", "Scrisoarea de duminică", "Weekly letter", "Scrisoarea săptămânii"]
        var changed = false
        for index in notes.indices where notes[index].kind == .free && titles.contains(notes[index].title ?? "") {
            let plain = notes[index].text.withoutMarkdown
            if plain != notes[index].text {
                notes[index].text = plain
                changed = true
            }
        }
        return changed
    }
}

/// Asks Claude for this week's letter and keeps it in the vault.
@MainActor
enum LetterWriter {
    static func isReady(_ vault: Vault, client: CoachClient) -> Bool {
        client.isConfigured && client.signedInEmail != nil && vault.contents?.coach?.consent == true
    }

    static func write(_ vault: Vault, client: CoachClient, english: Bool) async -> LocalizedStringResource? {
        guard let contents = vault.contents else { return nil }
        let level = contents.coach?.level ?? .intention
        let facts = contents.weekDigest(level: level, english: english)
        let ask = english
            ? "It is Sunday. Write me a short, warm letter about my week (under 120 words), from the facts in the context only. Notice one thing I did for myself, be kind about what was hard, and end with one small, gentle idea for the week ahead or for Friday. No lists, no Markdown, plain text only."
            : "E duminică. Scrie-mi o scrisoare scurtă și caldă despre săptămâna mea (sub 120 de cuvinte), doar din faptele din context. Observă un lucru pe care l-am făcut pentru mine, fii blând cu ce a fost greu și încheie cu o idee mică și blândă pentru săptămâna care vine sau pentru vineri. Fără liste, fără Markdown, doar text simplu."
        do {
            let text = try await client.chat([.init(role: .user, text: ask)], note: contents.coach?.note ?? "", context: facts, english: english)
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw CoachError.server("") }
            let day = DayKey.string(.now)
            try? vault.update { $0.weekLetters[day] = clean }
            return nil
        } catch {
            switch error as? CoachError {
            case .offline: return "No connection. Try again when you are online."
            case .signedOut: return "Sign in to Claude again in Me, then try again."
            default: return "Claude cannot answer right now. Try again in a moment."
            }
        }
    }
}

/// The letter's tile on Today: a sealed envelope when a letter waits, the button to ask for one on
/// Sunday, else the way to the letters already read.
struct LetterTile: View {
    @Environment(Vault.self) private var vault
    @Environment(\.locale) private var locale
    var client: CoachClient = .live()

    @State private var opening: String?
    @State private var archive = false
    @State private var confirming = false
    @State private var writing = false
    @State private var problem: LocalizedStringResource?

    private var todayKey: String { DayKey.string(.now) }
    private var isSunday: Bool { Calendar.current.component(.weekday, from: .now) == 1 }
    private var english: Bool { AppLanguage.current(locale) == .english }
    private var ready: Bool { LetterWriter.isReady(vault, client: client) }

    /// Whether the tile has anything to show.
    static func shows(_ vault: Vault, client: CoachClient = .live()) -> Bool {
        !(vault.contents?.weekLetters.isEmpty ?? true) || LetterWriter.isReady(vault, client: client)
    }

    var body: some View {
        let latest = vault.contents?.latestLetter(upTo: todayKey)
        let waiting = latest.map { !(vault.contents?.isOpened($0) ?? true) } ?? false
        let canAsk = isSunday && ready && vault.contents?.weekLetters[todayKey] == nil
        Button {
            if waiting, let latest {
                opening = latest
            } else if canAsk {
                if vault.contents?.settings.letterByItself == true {
                    Task { await write() }
                } else {
                    confirming = true
                }
            } else {
                archive = true
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    Envelope(sealed: waiting || canAsk)
                        .frame(width: 58, height: 40)
                    Spacer()
                    if waiting {
                        Text("New")
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Letter.seal, in: Capsule())
                    } else if writing {
                        ProgressView()
                    }
                }
                Spacer(minLength: 0)
                Text("Weekly letter")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Letter.ink)
                Group {
                    if let problem {
                        Text(problem)
                    } else if waiting {
                        Text("Tap to open it")
                    } else if canAsk {
                        Text("Ask Claude for this week's")
                    } else {
                        Text("Your letters")
                    }
                }
                .font(.caption)
                .foregroundStyle(Letter.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            }
            .tileStyle(background: Letter.tile, border: Letter.tileBorder)
        }
        .buttonStyle(.plain)
        .disabled(writing)
        .contextMenu {
            Button {
                archive = true
            } label: {
                Label { Text("My letters") } icon: { Image(systemName: "tray.full") }
            }
        }
        .accessibilityIdentifier("today.letter")
        .task {
            // Sunday, once agreed: the letter writes itself.
            if canAsk, vault.contents?.settings.letterByItself == true, !writing {
                await write()
            }
        }
        .confirmationDialog(Text("Ask Claude for this week's letter?"), isPresented: $confirming, titleVisibility: .visible) {
            Button {
                try? vault.update { $0.settings.letterByItself = true }
                Task { await write() }
            } label: { Text("Yes, and every Sunday by itself") }
            Button { Task { await write() } } label: { Text("Only this week") }
            Button(role: .cancel) { } label: { Text("Cancel") }
        } message: {
            Text("Claude gets what you let it see in the Claude tab and this week's counts (rhythms, Fridays, days, pauses), never your notes. Nothing is kept on the server.")
        }
        .sheet(item: Binding(get: { opening.map(SundayID.init) }, set: { opening = $0?.id })) { item in
            LetterEnvelopeSheet(sunday: item.id)
        }
        .sheet(isPresented: $archive) {
            NavigationStack { LettersView() }
        }
    }

    private func write() async {
        writing = true
        problem = nil
        problem = await LetterWriter.write(vault, client: client, english: english)
        writing = false
        if problem == nil, vault.contents?.weekLetters[todayKey] != nil {
            opening = todayKey
        }
    }
}

private struct SundayID: Identifiable {
    let id: String
}

/// The letter's colours: paper, sealing wax and brown ink.
enum Letter {
    static let tile = Color(red: 0xF3 / 255, green: 0xE9 / 255, blue: 0xD7 / 255)
    static let tileBorder = Color(red: 0xE2 / 255, green: 0xD3 / 255, blue: 0xB8 / 255)
    static let paper = Color(red: 0xFB / 255, green: 0xF7 / 255, blue: 0xEE / 255)
    static let flap = Color(red: 0xE6 / 255, green: 0xD5 / 255, blue: 0xB6 / 255)
    static let pocket = Color(red: 0xEA / 255, green: 0xDC / 255, blue: 0xC2 / 255)
    static let line = Color(red: 0x8C / 255, green: 0x6A / 255, blue: 0x43 / 255)
    static let seal = Color(red: 0xA8 / 255, green: 0x3A / 255, blue: 0x33 / 255)
    static let ink = Color(red: 0x2E / 255, green: 0x2A / 255, blue: 0x22 / 255)
    static let inkSoft = Color(red: 0x5E / 255, green: 0x4A / 255, blue: 0x30 / 255)
}

/// A small envelope, sealed or open, for the tile and the letters list.
struct Envelope: View {
    var sealed: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Letter.paper)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Letter.line, lineWidth: 1.3))
                Path { path in
                    path.move(to: CGPoint(x: 2, y: 3))
                    path.addLine(to: CGPoint(x: w / 2, y: sealed ? h * 0.58 : 3))
                    path.addLine(to: CGPoint(x: w - 2, y: 3))
                }
                .stroke(Letter.line, lineWidth: 1.3)
                if sealed {
                    Circle()
                        .fill(Letter.seal)
                        .frame(width: h * 0.34, height: h * 0.34)
                        .position(x: w / 2, y: h * 0.58)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The envelope, big: tap the seal and it opens, the letter slides out and unfolds to read.
struct LetterEnvelopeSheet: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let sunday: String

    @State private var open = false
    @State private var reading = false

    var body: some View {
        NavigationStack {
            ZStack {
                if reading {
                    LetterPaper(sunday: sunday)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else {
                    closed
                }
            }
            .background(reading ? Theme.paper : Season.plainGround)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var closed: some View {
        VStack(spacing: 28) {
            Spacer()
            Text("Weekly letter")
                .font(.notebookTitle(.title2).italic())
                .foregroundStyle(Color(red: 0.86, green: 0.9, blue: 0.81))
            Button(action: openIt) {
                BigEnvelope(open: open)
                    .frame(width: 300, height: 206)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Open the envelope"))
            .accessibilityIdentifier("letter.seal")
            .sensoryFeedback(.impact(weight: .medium), trigger: open)
            Text("Tap the seal")
                .font(.subheadline)
                .foregroundStyle(Color(red: 0.79, green: 0.85, blue: 0.71))
                .opacity(open ? 0 : 1)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func openIt() {
        guard !open else { return }
        try? vault.update { $0.markOpened(sunday) }
        if reduceMotion {
            open = true
            reading = true
            return
        }
        withAnimation(.easeInOut(duration: 0.8)) { open = true }
        Task {
            try? await Task.sleep(for: .milliseconds(1300))
            withAnimation(.easeOut(duration: 0.45)) { reading = true }
        }
    }
}

/// The drawn envelope: the flap turns back around its top edge and the letter rises out.
private struct BigEnvelope: View {
    var open: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 8).fill(Letter.tile)
                // The letter inside, rising once the flap is back.
                RoundedRectangle(cornerRadius: 4)
                    .fill(Letter.paper)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(0..<4, id: \.self) { line in
                                Capsule().fill(Letter.line.opacity(0.25)).frame(width: line == 0 ? 80 : w * 0.62, height: 4)
                            }
                        }
                        .padding(16)
                    }
                    .frame(width: w - 28, height: h - 20)
                    .offset(y: open ? -h * 0.72 : 10)
                    .animation(.easeOut(duration: 0.7).delay(0.45), value: open)
                // The pocket in front of the letter.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.38))
                    path.addLine(to: CGPoint(x: w / 2, y: h * 0.62))
                    path.addLine(to: CGPoint(x: w, y: h * 0.38))
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.addLine(to: CGPoint(x: 0, y: h))
                    path.closeSubpath()
                }
                .fill(Letter.pocket)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                // The flap, folded down over the pocket until it opens.
                FlapShape()
                    .fill(Letter.flap)
                    .overlay(FlapShape().stroke(Letter.tileBorder))
                    .frame(width: w, height: h * 0.6)
                    .rotation3DEffect(.degrees(open ? 180 : 0), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.6)
                    .zIndex(open ? -1 : 1)
                // The seal.
                ZStack {
                    Circle().fill(Letter.seal)
                    Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 2).padding(5)
                    Image(systemName: "star.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color(red: 0.95, green: 0.7, blue: 0.66))
                }
                .frame(width: 50, height: 50)
                .offset(y: h * 0.6 - 25)
                .opacity(open ? 0 : 1)
                .scaleEffect(open ? 1.3 : 1)
                .zIndex(2)
            }
            .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
        }
    }
}

private struct FlapShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// One letter on paper, to read, keep in the journal or put back.
struct LetterPaper: View {
    @Environment(Vault.self) private var vault
    let sunday: String

    @State private var kept = false

    var body: some View {
        let text = vault.contents?.weekLetters[sunday] ?? ""
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(DayKey.date(sunday) ?? .now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.specimenLabel)
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(Letter.inkSoft)
                Text(text.markdownText)
                    .font(.notebookTitle(.body))
                    .lineSpacing(5)
                    .foregroundStyle(Letter.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: "Claude")
                    .font(.notebookTitle(.body).italic())
                    .foregroundStyle(Letter.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Button(action: keep) {
                    Label {
                        if kept { Text("Kept in your journal") } else { Text("Keep the letter in my journal") }
                    } icon: {
                        Image(systemName: kept ? "checkmark" : "book.closed")
                    }
                }
                .buttonStyle(.fallowSecondary)
                .disabled(kept)
                .padding(.top, 8)
            }
            .padding(26)
            .background(Letter.paper, in: RoundedRectangle(cornerRadius: 6))
            .shadow(color: Letter.ink.opacity(0.12), radius: 12, y: 4)
            .padding(18)
        }
        .onAppear {
            kept = vault.contents?.notes.contains { $0.kind == .free && $0.date == sunday && $0.text == text.withoutMarkdown } ?? false
        }
    }

    private func keep() {
        let plain = (vault.contents?.weekLetters[sunday] ?? "").withoutMarkdown
        guard !plain.isEmpty else { return }
        let day = sunday
        let month = DayKey.date(day).map { MonthID($0) } ?? .current()
        try? vault.update { contents in
            contents.save(Note(date: day, month: month, kind: .free, title: String(localized: "Weekly letter"), text: plain))
        }
        kept = true
    }
}

/// Every weekly letter, newest first. The sealed ones open from their envelope.
struct LettersView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var opening: String?

    var body: some View {
        let sundays = vault.contents?.letterSundays ?? []
        List {
            if sundays.isEmpty {
                Text("No letters yet. On Sundays Claude can write you a few lines about your week.")
                    .foregroundStyle(Theme.inkMuted)
                    .listRowBackground(Theme.card)
            }
            ForEach(sundays, id: \.self) { sunday in
                let sealed = !(vault.contents?.isOpened(sunday) ?? true)
                Group {
                    if sealed {
                        Button {
                            opening = sunday
                        } label: {
                            row(sunday, sealed: true)
                        }
                    } else {
                        NavigationLink {
                            LetterPaper(sunday: sunday)
                                .background(Theme.paper)
                                .navigationTitle(Text("Weekly letter"))
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            row(sunday, sealed: false)
                        }
                    }
                }
                .listRowBackground(sealed ? Letter.tile : Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(Text("My letters"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("Close") }
            }
        }
        .sheet(item: Binding(get: { opening.map(SundayID.init) }, set: { opening = $0?.id })) { item in
            LetterEnvelopeSheet(sunday: item.id)
        }
    }

    private func row(_ sunday: String, sealed: Bool) -> some View {
        let text = (vault.contents?.weekLetters[sunday] ?? "").withoutMarkdown
        let start = DayKey.date(sunday).flatMap { Calendar.current.date(byAdding: .day, value: -6, to: $0) }
        return HStack(spacing: 12) {
            Envelope(sealed: sealed)
                .frame(width: 44, height: 31)
            VStack(alignment: .leading, spacing: 2) {
                if let start, let end = DayKey.date(sunday) {
                    Text(start.formatted(.dateTime.day().month(.abbreviated)) + " – " + end.formatted(.dateTime.day().month(.abbreviated)))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
                Group {
                    if sealed {
                        Text("Sealed")
                    } else {
                        Text(verbatim: String(text.prefix(70)) + (text.count > 70 ? "…" : ""))
                    }
                }
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

extension View {
    /// The look of a Today tile: a rounded block, at least as tall as its neighbours.
    func tileStyle(background: Color, border: Color) -> some View {
        self
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(border))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
