import SwiftUI

/// "What's new": shown once, the first time Fallow opens after an update that brings an edition
/// of it. A new edition is added at the top of `editions`, with the day it ships. People who
/// install Fallow after that day never see it: everything is new to them.
enum WhatsNew {
    struct Item: Identifiable, Sendable {
        let symbol: String
        let title: LocalizedStringResource
        let text: LocalizedStringResource
        var id: String { symbol }
    }

    struct Edition: Identifiable, Sendable {
        let id: String
        /// Vaults made on or after this day are new installs.
        let shipped: String
        let items: [Item]
    }

    static let editions: [Edition] = [
        Edition(id: "2026-12-g", shipped: "2026-12-21", items: [
            Item(symbol: "calendar", title: "How the days were", text: "In Month: every day you logged, a year at a time. Open a month and set a day you missed; it goes to Apple Health too."),
            Item(symbol: "heart", title: "Your whole Health history", text: "With the Health link on, every mood logged in Health comes into Fallow, not only the last month. Fallow never changes what other apps wrote."),
            Item(symbol: "book", title: "The herbarium is a book", text: "Turn its pages left and right: a contents page and six chapters. Each pressed plant has its page, with room for a line of your own."),
            Item(symbol: "leaf", title: "14 new plants", text: "New chapters for your needs and for hard moments. What you already did counts: Fallow looks through your notebook once and finds them for you."),
            Item(symbol: "slider.horizontal.3", title: "More exactly, as in Health", text: "After the face, you can pick one of the seven steps Apple Health uses, from very unpleasant to very pleasant. It is optional."),
        ]),
        Edition(id: "2026-12-f", shipped: "2026-12-18", items: [
            Item(symbol: "square.and.arrow.down", title: "Open a file without losing anything", text: "Opening a .fallow file now asks whether to add it to what you have or replace everything. Adding keeps all you wrote here and brings in only what is new."),
        ]),
        Edition(id: "2026-12-e", shipped: "2026-12-07", items: [
            Item(symbol: "eye", title: "5-4-3-2-1", text: "For a hard moment: five things you see, four you can touch, three you hear, two you smell, one you taste. One tap for each."),
            Item(symbol: "heart", title: "Hand on heart", text: "Thirty seconds with a slow beat you feel in the iPhone and a few kind words to yourself."),
        ]),
        Edition(id: "2026-12-d", shipped: "2026-12-06", items: [
            Item(symbol: "square.grid.2x2", title: "A simpler Today", text: "The intention on top, how the day feels, then a few tiles: the weekly letter, the weekly exercise, the need of the week and a hard moment. Nothing to choose: a tile shows on its day."),
            Item(symbol: "snowflake", title: "In the colours of the season", text: "Snow and a tree in December, petals in spring. Turn it off in Me if you prefer it still."),
            Item(symbol: "lightbulb", title: "Small habits", text: "Rhythms are now small habits: lights on the intention card that you switch on with a tap."),
            Item(symbol: "heart", title: "Apple Health", text: "How the day feels can go to Health as State of Mind, and moods logged there fill the days you did not tap."),
            Item(symbol: "envelope", title: "The weekly letter", text: "Claude's Sunday letter arrives sealed in an envelope. Open it with a tap, and find every letter in My letters, on Month."),
            Item(symbol: "drop", title: "What do you feel now?", text: "For a hard moment: pick anger, worry, too much or sadness and get one thing to do, or draw a card."),
            Item(symbol: "book.closed", title: "Notes moved to Month", text: "Write a note and the journal are on Month now; on this day is in the journal."),
        ]),
        Edition(id: "2026-12-c", shipped: "2026-12-05", items: [
            Item(symbol: "calendar.badge.clock", title: "Every year", text: "In My needs: a gift you give yourself once a year, on the same day, with a reminder on the day and, if you want, a few days before."),
            Item(symbol: "timer", title: "Lock after a while", text: "In Me you can let Fallow stay open for 1 or 5 minutes after you leave it, so a quick switch does not ask for Face ID again."),
            Item(symbol: "quote.bubble", title: "Claude keeps the thread", text: "If you leave Fallow while Claude is answering, the answer is saved after Face ID. What you were writing to Claude waits for you too."),
            Item(symbol: "textformat.size", title: "Larger text on the wheel", text: "The anger wheel's words follow the iPhone's text size."),
        ]),
        Edition(id: "2026-12-b", shipped: "2026-12-05", items: [
            Item(symbol: "leaf", title: "My needs", text: "Gifts you give yourself for the needs that matter to you, and a map of which ones went hungry. Find it in Me."),
            Item(symbol: "calendar", title: "Need of the month", text: "Next to the intention, a need to take care of, with its gifts and your promises to yourself."),
            Item(symbol: "questionmark.bubble", title: "The Sunday question", text: "On Sundays, one tap on Today: which need went hungry this week?"),
            Item(symbol: "doc.on.clipboard", title: "Paste a day from an email", text: "Fallow keeps only the parts about you, read on this iPhone, and shows them before saving."),
            Item(symbol: "shippingbox", title: "A box for a hard day", text: "Prepare it on a good day. When you tap Hard on Today, Fallow offers it."),
            Item(symbol: "circle.circle", title: "Anger wheel", text: "When it is all too much: spin and do one small thing. It opens without Face ID, from Today and on the Apple Watch."),
        ]),
        Edition(id: "2026-12-a", shipped: "2026-12-03", items: [
            Item(symbol: "wind", title: "Two minutes", text: "Two minutes of breathing for a hard moment, from Today, Control Center, the Lock Screen, Siri or the Apple Watch. It opens without Face ID."),
            Item(symbol: "face.smiling", title: "How today feels", text: "One tap on Today or in a widget. Month shows the days as small squares."),
            Item(symbol: "moon.zzz", title: "Sleep from Apple Health", text: "A rhythm can tick itself when you fell asleep in time. Fallow reads only when sleep began."),
            Item(symbol: "envelope.open", title: "Sunday letter", text: "On Sundays Claude can write a few lines about your week, from counts only, never your notes."),
            Item(symbol: "book", title: "My year in Fallow", text: "Every month on one page, with a letter from Claude if you want one, to keep or share as an image."),
            Item(symbol: "quote.bubble", title: "More with Claude", text: "Touch and hold an answer to keep it in your journal or in what Claude knows. Say “Talk to Claude in Fallow” to Siri."),
            Item(symbol: "clock.arrow.circlepath", title: "On this day", text: "Notes from a month and a year ago show on Today."),
            Item(symbol: "eye.slash", title: "Private in the App Switcher", text: "A leaf covers Fallow when you switch apps."),
            Item(symbol: "photo.on.rectangle", title: "Photos in the .fallow file", text: "Moving to a new iPhone now brings the notes' photos too."),
        ]),
    ]

    static var latest: Edition? { editions.first }

    private static let seenKey = "whatsNew.seen"

    /// The edition to show now, if any, and marks it as seen.
    @MainActor
    static func take(vaultCreated: Date) -> Edition? {
        guard !UITesting.isOn, let latest else { return nil }
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: seenKey) != latest.id else { return nil }
        defaults.set(latest.id, forKey: seenKey)
        // A fresh install: nothing here is new.
        guard DayKey.string(vaultCreated) < latest.shipped else { return nil }
        return latest
    }
}

/// The sheet with what came in an update.
struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    let edition: WhatsNew.Edition

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("What's new in Fallow")
                        .font(.notebookTitle(.largeTitle).italic())
                        .foregroundStyle(Theme.moss)
                        .padding(.bottom, 4)
                    ForEach(edition.items) { item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: item.symbol)
                                .font(.title3)
                                .foregroundStyle(Theme.moss)
                                .frame(width: 30)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundStyle(Theme.ink)
                                Text(item.text)
                                    .foregroundStyle(Theme.inkMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(24)
            }
            .background(Theme.paper)
            .safeAreaInset(edge: .bottom) {
                Button {
                    dismiss()
                } label: {
                    Text("Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.fallowPrimary)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .background(Theme.paper)
            }
        }
    }
}
