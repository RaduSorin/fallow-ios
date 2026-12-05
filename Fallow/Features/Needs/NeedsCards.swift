import SwiftUI

/// On Today: the gift of each series that falls on today.
struct SeriesTodayCards: View {
    @Environment(Vault.self) private var vault

    private var todayKey: String { DayKey.string(.now) }

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        ForEach(book.seriesGifts(on: todayKey)) { item in
            NotebookCard {
                Group {
                    switch item.series.cadence {
                    case .daily: Text("\(item.series.title) · day \(item.index + 1) of \(item.series.giftIds.count)")
                    case .weekly: Text("\(item.series.title) · this week")
                    case .monthly: Text("\(item.series.title) · this month")
                    }
                }
                .font(.specimenLabel)
                .textCase(.uppercase)
                .foregroundStyle(Theme.inkMuted)
                if let need = book.need(item.gift.needId) {
                    Text(need.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.moss)
                }
                Text(item.gift.title)
                    .font(.notebookTitle(.title3))
                if book.wasGiven(item.gift.id, on: todayKey) {
                    Label { Text("Given to myself today") } icon: { Image(systemName: "checkmark.circle.fill") }
                        .font(.footnote)
                        .foregroundStyle(Theme.moss)
                }
                NavigationLink {
                    GiftDetail(giftID: item.gift.id)
                } label: {
                    Label { Text("Open the gift") } icon: { Image(systemName: "gift") }
                }
                .buttonStyle(.fallowRow)
            }
        }
    }
}

/// On Today, after tapping Hard: the box prepared for a day like this, if there is one.
struct CareBoxOffer: View {
    @Environment(Vault.self) private var vault
    @State private var opening = false

    var body: some View {
        let todayKey = DayKey.string(.now)
        if let contents = vault.contents, contents.mood(on: todayKey) == .hard,
           let box = contents.needsBook.box, !box.isEmpty {
            NotebookCard {
                SpecimenLabel(text: "A box for a hard day")
                Text("You prepared something for a day like this.")
                    .font(.notebookTitle(.title3))
                Button {
                    opening = true
                } label: {
                    Label { Text("Open the box") } icon: { Image(systemName: "shippingbox") }
                }
                .buttonStyle(.fallowPrimary)
            }
            .sheet(isPresented: $opening) {
                CareBoxView()
            }
        }
    }
}

/// On Sundays: which need went hungry this week. One tap; tap again to take it off.
struct HungryNeedCard: View {
    @Environment(Vault.self) private var vault
    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let sunday = NeedsBook.sunday(of: .now)
        let chosen = book.hungry[sunday]
        NotebookCard {
            SpecimenLabel(text: "This week")
            Text("Which need went hungry this week?")
                .font(.notebookTitle(.title3))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(book.allNeeds) { need in
                    let isChosen = chosen == need.id
                    Button {
                        try? vault.updateNeeds { $0.tapHungry(need.id, week: sunday) }
                    } label: {
                        Text(need.title)
                            .font(.subheadline.weight(isChosen ? .semibold : .regular))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(isChosen ? Theme.moss : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, 6)
                            .background(isChosen ? Theme.moss.opacity(0.13) : Color.clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(isChosen ? Theme.moss : Theme.cardBorder))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: chosen)
            if let need = book.need(chosen), let gift = book.gifts(for: need.id).first {
                NavigationLink {
                    GiftDetail(giftID: gift.id)
                } label: {
                    Label { Text("A gift for it: \(gift.title)") } icon: { Image(systemName: "gift") }
                }
                .buttonStyle(.fallowRow)
            }
            NavigationLink {
                NeedsView()
            } label: {
                Label { Text("My needs") } icon: { Image(systemName: "leaf") }
            }
            .buttonStyle(.fallowRow)
        }
    }
}

/// On Month: the month's need, its gifts and the promises to keep this month.
struct MonthNeedCard: View {
    @Environment(Vault.self) private var vault
    let month: MonthID

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let promises = book.promises(in: month)
        let todayKey = DayKey.string(.now)
        NotebookCard {
            HStack(alignment: .firstTextBaseline) {
                SpecimenLabel(text: "Need of the month")
                Spacer()
                Menu {
                    Button {
                        try? vault.updateNeeds { $0.setMonthNeed(nil, for: month) }
                    } label: { Text("None") }
                    ForEach(book.allNeeds) { need in
                        Button {
                            try? vault.updateNeeds { $0.setMonthNeed(need.id, for: month) }
                        } label: { Text(need.title) }
                    }
                } label: {
                    Text("Choose").font(.footnote.weight(.semibold))
                }
                .accessibilityLabel(Text("Choose the need of the month"))
            }
            if let need = book.monthNeed(month) {
                Text(need.title).font(.notebookTitle(.title3))
                if let feels = need.feels, !feels.isEmpty {
                    Text(feels)
                        .font(.notebookTitle(.body).italic())
                        .foregroundStyle(Theme.moss)
                }
                ForEach(book.gifts(for: need.id).prefix(3)) { gift in
                    NavigationLink {
                        GiftDetail(giftID: gift.id)
                    } label: {
                        Label {
                            Text(gift.title)
                        } icon: {
                            Image(systemName: book.given.contains { $0.giftId == gift.id && $0.day.hasPrefix(month.description) } ? "checkmark.circle.fill" : "gift")
                        }
                    }
                    .buttonStyle(.fallowRow)
                }
            } else {
                Text("Choose a need to take care of this month. Its gifts show here.")
                    .foregroundStyle(Theme.inkMuted)
                if let proposed = book.proposedNeed() {
                    Button {
                        try? vault.updateNeeds { $0.setMonthNeed(proposed.id, for: month) }
                    } label: {
                        Label { Text("Hungriest lately: \(proposed.title)") } icon: { Image(systemName: "leaf") }
                    }
                    .buttonStyle(.fallowSecondary)
                }
            }
            if !promises.isEmpty {
                Divider()
                SpecimenLabel(text: "Promises to myself")
                ForEach(promises) { promise in
                    let kept = promise.kept[month.description] != nil
                    Button {
                        try? vault.updateNeeds { $0.toggleKept(promise.id, month: month, day: todayKey) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: kept ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(kept ? Theme.moss : Theme.inkMuted)
                            Text(promise.title)
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(kept ? Text("Kept") : Text("Not yet"))
                }
            }
            NavigationLink {
                NeedsView()
            } label: {
                Label { Text("My needs") } icon: { Image(systemName: "leaf") }
            }
            .buttonStyle(.fallowRow)
        }
    }
}
