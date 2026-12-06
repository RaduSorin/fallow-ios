import SwiftUI

/// The cards of Today the person can take off. The intention, tonight's Friday, the gifts of the
/// day and the notes always stay.
enum TodayCard: String, CaseIterable, Identifiable, Sendable {
    case fridays, mood, sunday, rhythms, tools, worry, onThisDay

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .fridays: "My Fridays"
        case .mood: "How is today?"
        case .sunday: "Sunday letter and the week's need"
        case .rhythms: "Rhythms"
        case .tools: "Two minutes and the anger wheel"
        case .worry: "Worry list"
        case .onThisDay: "On this day"
        }
    }

    var systemImage: String {
        switch self {
        case .fridays: "calendar"
        case .mood: "face.smiling"
        case .sunday: "envelope"
        case .rhythms: "circle.dotted"
        case .tools: "wind"
        case .worry: "list.bullet"
        case .onThisDay: "clock.arrow.circlepath"
        }
    }
}

extension VaultSettings {
    func shows(_ card: TodayCard) -> Bool {
        !todayHidden.contains(card.rawValue)
    }

    mutating func setShows(_ card: TodayCard, _ show: Bool) {
        todayHidden.removeAll { $0 == card.rawValue }
        if !show { todayHidden.append(card.rawValue) }
    }
}

/// Me › Today, and the row at the bottom of Today: which cards show there.
struct TodayCardsSettings: View {
    @Environment(Vault.self) private var vault

    var body: some View {
        Form {
            Section {
                ForEach(TodayCard.allCases) { card in
                    Toggle(isOn: Binding(
                        get: { vault.contents?.settings.shows(card) ?? true },
                        set: { show in try? vault.update { $0.settings.setShows(card, show) } }
                    )) {
                        Label { Text(card.title) } icon: { Image(systemName: card.systemImage) }
                    }
                }
            } footer: {
                Text("The month's intention, tonight's Friday, the day's gifts and your notes always show. Nothing is deleted when a card is off, and reminders stay as they are.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(Text("Choose what Today shows"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
