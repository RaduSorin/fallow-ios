import SwiftUI
import UniformTypeIdentifiers

extension Vault {
    /// Changes the needs book and saves the vault.
    func updateNeeds(_ change: (inout NeedsBook) -> Void) throws {
        try update { $0.updateNeeds(change) }
    }
}

/// "My needs": the map of which needs were fed and which went hungry, the needs with their
/// gifts, the series, the promises to yourself and the box for a hard day.
struct NeedsView: View {
    @Environment(Vault.self) private var vault
    @State private var editingGift: GiftDraft?
    @State private var editingNeed: Need?
    @State private var editingSeries: GiftSeries?
    @State private var editingPromise: GiftPromise?
    @State private var editingYearly: YearlyGift?
    @State private var pasting = false
    @State private var importing = false
    @State private var importMessage: LocalizedStringResource?

    private var book: NeedsBook { vault.contents?.needsBook ?? NeedsBook() }

    var body: some View {
        NotebookPage {
            Text("Gifts you give yourself, for the needs that matter to you. The map fills from the Sunday question on Today and from the gifts you give.")
                .foregroundStyle(Theme.inkMuted)

            NeedsMapCard()

            NotebookCard {
                SpecimenLabel(text: "Needs")
                ForEach(book.allNeeds) { need in
                    NavigationLink {
                        NeedDetail(needID: need.id)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(need.title)
                                Text("\(book.gifts(for: need.id).count) gifts")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.inkMuted)
                            }
                        } icon: {
                            Image(systemName: "leaf")
                        }
                    }
                    .buttonStyle(.fallowRow)
                }
                Button {
                    editingNeed = Need(title: "")
                } label: {
                    Label { Text("Add a need") } icon: { Image(systemName: "plus") }
                }
                .buttonStyle(.fallowSecondary)
            }

            seriesCard

            promisesCard

            YearlyCard(editing: $editingYearly)

            NotebookCard {
                SpecimenLabel(text: "A box for a hard day")
                Text("Things that help, gathered on a good day. When you tap Hard on Today, Fallow offers it.")
                    .foregroundStyle(Theme.inkMuted)
                NavigationLink {
                    CareBoxEditor()
                } label: {
                    if book.box?.isEmpty == false {
                        Label { Text("Open and change the box") } icon: { Image(systemName: "shippingbox") }
                    } else {
                        Label { Text("Prepare the box") } icon: { Image(systemName: "shippingbox") }
                    }
                }
                .buttonStyle(.fallowRow)
            }

            if !book.hiddenNeeds.isEmpty || !book.hiddenGifts.isEmpty {
                Button {
                    try? vault.updateNeeds { $0.restoreStarter() }
                } label: {
                    Label { Text("Bring back the needs and gifts Fallow started with") } icon: { Image(systemName: "arrow.uturn.backward") }
                }
                .buttonStyle(.fallowSecondary)
            }
        }
        .navigationTitle(Text("My needs"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        editingGift = GiftDraft(gift: Gift(title: ""))
                    } label: {
                        Label { Text("Write a gift") } icon: { Image(systemName: "square.and.pencil") }
                    }
                    Button {
                        pasting = true
                    } label: {
                        Label { Text("Paste a day from an email") } icon: { Image(systemName: "doc.on.clipboard") }
                    }
                    Button {
                        importing = true
                    } label: {
                        Label { Text("Import a gift file") } icon: { Image(systemName: "square.and.arrow.down") }
                    }
                    Button {
                        editingSeries = GiftSeries(title: "", start: DayKey.string(.now))
                    } label: {
                        Label { Text("New series") } icon: { Image(systemName: "calendar.day.timeline.left") }
                    }
                    Button {
                        editingPromise = GiftPromise(title: "", from: .current())
                    } label: {
                        Label { Text("New promise to myself") } icon: { Image(systemName: "envelope") }
                    }
                    Button {
                        editingYearly = YearlyEditor.blank()
                    } label: {
                        Label { Text("New yearly gift") } icon: { Image(systemName: "calendar.badge.clock") }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("Add"))
            }
        }
        .sheet(item: $editingGift) { draft in
            GiftEditor(draft: draft)
        }
        .sheet(item: $editingNeed) { need in
            NeedEditor(need: need)
        }
        .sheet(item: $editingSeries) { series in
            SeriesEditor(series: series)
        }
        .sheet(item: $editingPromise) { promise in
            PromiseEditor(promise: promise)
        }
        .sheet(item: $editingYearly) { gift in
            YearlyEditor(gift: gift)
        }
        .sheet(isPresented: $pasting) {
            PasteGiftView()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            handleImport(result)
        }
        .alert(
            Text(importMessage ?? ""),
            isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })
        ) {
            Button { } label: { Text("OK") }
        }
    }

    private var seriesCard: some View {
        NotebookCard {
            SpecimenLabel(text: "Series")
            if book.series.isEmpty {
                Text("A series brings one gift a day, a week or a month, like twelve days in December.")
                    .foregroundStyle(Theme.inkMuted)
            }
            ForEach(book.series) { series in
                Button {
                    editingSeries = series
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(series.title.isEmpty ? String(localized: "Untitled series") : series.title)
                        Group {
                            if let start = series.start, let day = DayKey.date(start) {
                                Text("\(series.giftIds.count) gifts · from \(day.formatted(.dateTime.day().month(.wide)))")
                            } else {
                                Text("\(series.giftIds.count) gifts · not started")
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                    }
                }
                .buttonStyle(.fallowRow)
            }
            Button {
                editingSeries = GiftSeries(title: "", start: DayKey.string(.now))
            } label: {
                Label { Text("New series") } icon: { Image(systemName: "plus") }
            }
            .buttonStyle(.fallowSecondary)
        }
    }

    private var promisesCard: some View {
        NotebookCard {
            SpecimenLabel(text: "Promises to myself")
            if book.promises.isEmpty {
                Text("Something you promise yourself every month, like a day that is only yours.")
                    .foregroundStyle(Theme.inkMuted)
            }
            ForEach(book.promises) { promise in
                Button {
                    editingPromise = promise
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(promise.title)
                        PromiseEnvelopes(promise: promise)
                    }
                }
                .buttonStyle(.fallowRow)
            }
            Button {
                editingPromise = GiftPromise(title: "", from: .current())
            } label: {
                Label { Text("New promise to myself") } icon: { Image(systemName: "plus") }
            }
            .buttonStyle(.fallowSecondary)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let pack = try GiftPack.decode(try Data(contentsOf: url))
            var added = 0
            try vault.updateNeeds { added = $0.importPack(pack) }
            importMessage = "Imported \(pack.title): \(added) new gifts. Start the series when you are ready."
        } catch GiftPack.PackError.empty {
            importMessage = "This file has no gifts."
        } catch {
            importMessage = "This file is not a gift file."
        }
    }
}

/// The map: each need with how fed it was over the last three months.
struct NeedsMapCard: View {
    @Environment(Vault.self) private var vault

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let rows = book.recentMap()
        let hungriest = NeedsBook.hungriest(rows)
        let next = MonthID.current().next
        NotebookCard {
            SpecimenLabel(text: "The map of my needs")
            Text("The last three months")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.need.title)
                        Spacer()
                        Text("fed \(row.fed) · hungry \(row.hungry)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.inkMuted)
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.cardBorder)
                            if let share = row.share {
                                Capsule().fill(Theme.moss).frame(width: max(6, proxy.size.width * share))
                            }
                        }
                    }
                    .frame(height: 6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(row.need.title))
                .accessibilityValue(Text("fed \(row.fed) · hungry \(row.hungry)"))
            }
            if let hungriest {
                Divider()
                Text("Hungriest lately: \(hungriest.title)")
                    .font(.notebookTitle(.headline))
                if book.monthNeeds[next.description] != hungriest.id {
                    Button {
                        try? vault.updateNeeds { $0.setMonthNeed(hungriest.id, for: next) }
                    } label: {
                        Label { Text("Make it next month's need") } icon: { Image(systemName: "calendar.badge.plus") }
                    }
                    .buttonStyle(.fallowSecondary)
                } else {
                    Text("It is \(next.name)'s need.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
        }
    }
}

/// One promise's months as small envelopes: filled when kept, outlined for this month.
struct PromiseEnvelopes: View {
    let promise: GiftPromise
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 6)

    var body: some View {
        let now = MonthID.current()
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(promise.monthIDs) { month in
                let kept = promise.kept[month.description] != nil
                Text(month.firstDay().formatted(.dateTime.month(.abbreviated)))
                    .font(.caption2.weight(month == now ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .foregroundStyle(kept ? Theme.onMoss : (month == now ? Theme.moss : Theme.inkMuted))
                    .background(kept ? Theme.moss : Color.clear, in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(month == now ? Theme.moss : Theme.cardBorder))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Kept \(promise.kept.count) of \(promise.monthIDs.count) months"))
    }
}

/// One need: how it feels when met, its gifts, and how it did on the map.
struct NeedDetail: View {
    @Environment(Vault.self) private var vault
    let needID: String
    @State private var editing = false
    @State private var writing: GiftDraft?

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        NotebookPage {
            if let need = book.need(needID) {
                Text(need.title).font(.notebookTitle())
                if let feels = need.feels, !feels.isEmpty {
                    Text(feels)
                        .font(.notebookTitle(.title3).italic())
                        .foregroundStyle(Theme.moss)
                }
                if let row = book.recentMap().first(where: { $0.id == needID }) {
                    Text("Last three months: fed \(row.fed) · hungry \(row.hungry)")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
                MonthNeedButtons(needID: needID)
                NotebookCard {
                    SpecimenLabel(text: "Gifts")
                    ForEach(book.gifts(for: needID)) { gift in
                        NavigationLink {
                            GiftDetail(giftID: gift.id)
                        } label: {
                            Text(gift.title)
                        }
                        .buttonStyle(.fallowRow)
                    }
                    Button {
                        writing = GiftDraft(gift: Gift(needId: needID, title: ""))
                    } label: {
                        Label { Text("Write a gift for this need") } icon: { Image(systemName: "square.and.pencil") }
                    }
                    .buttonStyle(.fallowSecondary)
                }
            } else {
                Text("This need is no longer in your list.")
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .toolbar {
            if book.need(needID) != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = true } label: { Text("Edit") }
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let need = book.need(needID) { NeedEditor(need: need) }
        }
        .sheet(item: $writing) { draft in
            GiftEditor(draft: draft)
        }
    }
}

/// "Make it this month's need" and "next month's", or what it already is.
struct MonthNeedButtons: View {
    @Environment(Vault.self) private var vault
    let needID: String

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let now = MonthID.current()
        HStack(spacing: 8) {
            ForEach([now, now.next]) { month in
                let isSet = book.monthNeeds[month.description] == needID
                Button {
                    try? vault.updateNeeds { $0.setMonthNeed(isSet ? nil : needID, for: month) }
                } label: {
                    Label {
                        Text(month.name)
                    } icon: {
                        Image(systemName: isSet ? "checkmark.circle.fill" : "calendar.badge.plus")
                    }
                }
                .buttonStyle(.fallowSecondary)
                .controlSize(.small)
                .accessibilityLabel(Text("Need of \(month.name)"))
                .accessibilityAddTraits(isSet ? .isSelected : [])
            }
        }
    }
}

/// Writes or changes a need.
struct NeedEditor: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Need
    @State private var confirmDelete = false
    private let isNew: Bool

    init(need: Need) {
        _draft = State(initialValue: need)
        isNew = need.title.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $draft.title) { Text("e.g. Rest") }
                } header: {
                    Text("Need")
                }
                Section {
                    TextField(text: Binding(
                        get: { draft.feels ?? "" },
                        set: { draft.feels = $0.isEmpty ? nil : $0 }
                    ), axis: .vertical) {
                        Text("e.g. I can stop without having to earn it.")
                    }
                    .lineLimit(2...6)
                } header: {
                    Text("How it feels when it is met")
                }
                if !isNew {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: { Text("Delete need") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(isNew ? Text("New need") : Text("Edit need"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        var need = draft
                        need.title = need.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? vault.updateNeeds { $0.save(need) }
                        dismiss()
                    } label: { Text("Save") }
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(Text("Delete this need?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(role: .destructive) {
                    try? vault.updateNeeds { $0.deleteNeed(draft.id) }
                    dismiss()
                } label: { Text("Delete need") }
            } message: {
                Text("Its gifts and promises stay, without a need.")
            }
        }
    }
}
