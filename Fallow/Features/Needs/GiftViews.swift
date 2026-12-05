import SwiftUI

/// A gift being written, with what a pasted email suggested around it.
struct GiftDraft: Identifiable {
    var gift: Gift
    /// A need named in a pasted email that is not in the book yet.
    var newNeed: String?
    var newNeedFeels: String?
    /// The series a pasted day goes into, by title (the person can change it).
    var seriesTitle: String?
    var id: String { gift.id }
}

/// One gift to yourself: what to do, what it really gives you, and its question.
struct GiftDetail: View {
    @Environment(Vault.self) private var vault
    let giftID: String
    @State private var editing: GiftDraft?
    @State private var answering: Note?
    @State private var promising: GiftPromise?

    private var todayKey: String { DayKey.string(.now) }

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        NotebookPage {
            if let gift = book.gift(giftID) {
                if let need = book.need(gift.needId) {
                    Text(need.title).specimen()
                }
                Text(gift.title).font(.notebookTitle())
                if !gift.text.isEmpty {
                    ForEach(Array(gift.text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let message = gift.message, !message.isEmpty {
                    IntentionLine(text: message)
                }

                let given = book.wasGiven(gift.id, on: todayKey)
                Button {
                    try? vault.updateNeeds { $0.toggleGiven(gift, on: todayKey) }
                } label: {
                    if given {
                        Label { Text("Given to myself today") } icon: { Image(systemName: "checkmark.circle.fill") }
                    } else {
                        Label { Text("I gave this to myself") } icon: { Image(systemName: "gift") }
                    }
                }
                .buttonStyle(.fallowPrimary)
                .sensoryFeedback(.success, trigger: given)

                if let question = gift.question, !question.isEmpty {
                    NotebookCard {
                        SpecimenLabel(text: "The question")
                        Text(question).font(.notebookTitle(.title3))
                        Button {
                            answering = Note(
                                date: todayKey, month: .current(), kind: .gift,
                                exerciseId: gift.id, title: question
                            )
                        } label: {
                            Label { Text("Answer in the journal") } icon: { Image(systemName: "square.and.pencil") }
                        }
                        .buttonStyle(.fallowSecondary)
                    }
                }

                Button {
                    promising = GiftPromise(title: gift.title, needId: gift.needId, from: .current())
                } label: {
                    Label { Text("Make it a monthly promise") } icon: { Image(systemName: "envelope") }
                }
                .buttonStyle(.fallowRow)

                if let source = gift.source {
                    Text("From \(source)").specimen()
                }
            } else {
                Text("This gift is no longer in your list.")
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .toolbar {
            if let gift = book.gift(giftID) {
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = GiftDraft(gift: gift) } label: { Text("Edit") }
                }
            }
        }
        .sheet(item: $editing) { draft in
            GiftEditor(draft: draft, isNew: false)
        }
        .sheet(item: $answering) { note in
            NoteEditor(note: note, isNew: true)
        }
        .sheet(item: $promising) { promise in
            PromiseEditor(promise: promise)
        }
    }
}

/// Writes or changes a gift. For a pasted day it also offers the email's need and a series.
struct GiftEditor: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var draft: GiftDraft
    @State private var needChoice: String
    @State private var seriesChoice: String
    @State private var confirmDelete = false
    private let isNew: Bool

    private static let newNeedTag = "new-need"
    private static let newSeriesTag = "new-series"

    init(draft: GiftDraft, isNew: Bool = true) {
        _draft = State(initialValue: draft)
        _needChoice = State(initialValue: draft.gift.needId ?? (draft.newNeed == nil ? "" : Self.newNeedTag))
        _seriesChoice = State(initialValue: draft.seriesTitle == nil ? "" : Self.newSeriesTag)
        self.isNew = isNew
    }

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        NavigationStack {
            Form {
                Section {
                    TextField(text: $draft.gift.title) { Text("Title") }
                    Picker(selection: $needChoice) {
                        Text("No need").tag("")
                        ForEach(book.allNeeds) { need in
                            Text(need.title).tag(need.id)
                        }
                        if let newNeed = draft.newNeed {
                            Text("New: \(newNeed)").tag(Self.newNeedTag)
                        }
                    } label: {
                        Text("Need")
                    }
                }
                Section {
                    TextField(text: $draft.gift.text, axis: .vertical) {
                        Text("What you give yourself. Leave an empty line between paragraphs.")
                    }
                    .lineLimit(4...20)
                } header: {
                    Text("The gift")
                }
                Section {
                    TextField(text: Binding(
                        get: { draft.gift.message ?? "" },
                        set: { draft.gift.message = $0.isEmpty ? nil : $0 }
                    ), axis: .vertical) {
                        Text("e.g. My needs count too.")
                    }
                    .lineLimit(1...6)
                } header: {
                    Text("What you really give yourself")
                }
                Section {
                    TextField(text: Binding(
                        get: { draft.gift.question ?? "" },
                        set: { draft.gift.question = $0.isEmpty ? nil : $0 }
                    ), axis: .vertical) {
                        Text("A question to answer in the journal")
                    }
                    .lineLimit(1...6)
                } header: {
                    Text("The question")
                }
                if isNew {
                    Section {
                        Picker(selection: $seriesChoice) {
                            Text("None").tag("")
                            ForEach(book.series) { series in
                                Text(series.title).tag(series.id)
                            }
                            if let title = draft.seriesTitle {
                                Text("New: \(title)").tag(Self.newSeriesTag)
                            }
                        } label: {
                            Text("Add to a series")
                        }
                        if seriesChoice == Self.newSeriesTag {
                            TextField(text: Binding(
                                get: { draft.seriesTitle ?? "" },
                                set: { draft.seriesTitle = $0 }
                            )) { Text("Series name") }
                        }
                    } footer: {
                        Text("A series shows its gift on Today, one a day, a week or a month.")
                    }
                } else {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: { Text("Delete gift") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(isNew ? Text("New gift") : Text("Edit gift"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Text("Save") }
                        .disabled(draft.gift.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(Text("Delete this gift?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(role: .destructive) {
                    try? vault.updateNeeds { $0.deleteGift(draft.gift.id) }
                    dismiss()
                } label: { Text("Delete gift") }
            }
        }
    }

    private func save() {
        var gift = draft.gift
        gift.title = gift.title.trimmingCharacters(in: .whitespacesAndNewlines)
        gift.text = gift.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let choice = needChoice
        let series = seriesChoice
        let newNeed = draft.newNeed
        let feels = draft.newNeedFeels
        let seriesTitle = (draft.seriesTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        try? vault.updateNeeds { book in
            switch choice {
            case "": gift.needId = nil
            case Self.newNeedTag: gift.needId = newNeed.flatMap { book.needID(named: $0, feels: feels) }
            default: gift.needId = choice
            }
            if gift.source == nil, series == Self.newSeriesTag, !seriesTitle.isEmpty { gift.source = seriesTitle }
            book.save(gift)
            if series == Self.newSeriesTag, !seriesTitle.isEmpty {
                if let index = book.series.firstIndex(where: { $0.title == seriesTitle }) {
                    if !book.series[index].giftIds.contains(gift.id) { book.series[index].giftIds.append(gift.id) }
                } else {
                    book.save(GiftSeries(title: seriesTitle, start: DayKey.string(.now), giftIds: [gift.id]))
                }
            } else if !series.isEmpty, let index = book.series.firstIndex(where: { $0.id == series }),
                      !book.series[index].giftIds.contains(gift.id) {
                book.series[index].giftIds.append(gift.id)
            }
        }
        dismiss()
    }
}

/// Paste one day of a gift series from an email. Fallow keeps only the parts about you,
/// on this iPhone, and shows them in the editor before anything is saved.
struct PasteGiftView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var seriesTitle = ""
    @State private var keepLinks = false
    @State private var result: GiftDraft?
    @State private var duplicate: Gift?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $text, axis: .vertical) {
                        Text("Paste the whole email here")
                    }
                    .lineLimit(6...16)
                } footer: {
                    Text("Fallow reads it here, on this iPhone. It keeps the need, how it feels, the version for you, what you really give yourself and the question. The rest of the email is not saved.")
                }
                Section {
                    TextField(text: $seriesTitle) { Text("e.g. Twelve days of gifts") }
                    Toggle(isOn: $keepLinks) { Text("Keep links") }
                } header: {
                    Text("Which series")
                } footer: {
                    Text("Days pasted with the same series name join the same series.")
                }
                if let duplicate {
                    Section {
                        Text("“\(duplicate.title)” is already in your gifts.")
                            .foregroundStyle(Theme.inkMuted)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(Text("Paste a day"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { read() } label: { Text("Read it") }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if seriesTitle.isEmpty, let last = vault.contents?.needsBook.series.last(where: { $0.start != nil }) {
                    seriesTitle = last.title
                }
            }
            .sheet(item: $result, onDismiss: {
                // Saved: the paste is done. Cancelled: stay, to fix the text.
                if let id = savedID, vault.contents?.needsBook.gift(id) != nil { dismiss() }
            }) { draft in
                GiftEditor(draft: draft)
            }
        }
    }

    @State private var savedID: String?

    private func read() {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let parsed = GiftParser.parse(text, keepLinks: keepLinks, needs: book.allNeeds)
        let series = seriesTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if let title = parsed.title, let existing = book.hasGift(titled: title, source: series.isEmpty ? nil : series) {
            duplicate = existing
            return
        }
        duplicate = nil
        var gift = Gift(
            needId: parsed.matchedNeed,
            title: parsed.title ?? "",
            text: parsed.isEmpty ? GiftParser.tidy(keepLinks ? text : GiftParser.removeLinks(text)) : (parsed.forYou ?? ""),
            message: parsed.message,
            question: parsed.question,
            source: series.isEmpty ? nil : series
        )
        if gift.title.isEmpty, let need = parsed.need { gift.title = need }
        savedID = gift.id
        result = GiftDraft(
            gift: gift,
            newNeed: parsed.matchedNeed == nil ? parsed.need : nil,
            newNeedFeels: parsed.feels,
            seriesTitle: series.isEmpty ? nil : series
        )
    }
}

/// A series: its name, rhythm, first day, reminder and gifts in order.
struct SeriesEditor: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var draft: GiftSeries
    @State private var confirmDelete = false
    private let isNew: Bool

    init(series: GiftSeries) {
        _draft = State(initialValue: series)
        isNew = series.title.isEmpty
    }

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        NavigationStack {
            Form {
                Section {
                    TextField(text: $draft.title) { Text("Series name") }
                    Picker(selection: $draft.cadence) {
                        ForEach(GiftSeries.Cadence.allCases) { cadence in
                            Text(cadence.label).tag(cadence)
                        }
                    } label: {
                        Text("Rhythm")
                    }
                    Toggle(isOn: Binding(
                        get: { draft.start != nil },
                        set: { draft.start = $0 ? (draft.start ?? DayKey.string(.now)) : nil }
                    )) {
                        Text("Started")
                    }
                    if let start = draft.start {
                        DatePicker(
                            selection: Binding(
                                get: { DayKey.date(start) ?? .now },
                                set: { draft.start = DayKey.string($0) }
                            ),
                            displayedComponents: .date
                        ) {
                            Text("First gift")
                        }
                    }
                    Toggle(isOn: Binding(
                        get: { draft.reminder != nil },
                        set: { draft.reminder = $0 ? 8 * 60 : nil }
                    )) {
                        Text("Reminder on each gift's day")
                    }
                    if let minutes = draft.reminder {
                        DatePicker(
                            selection: Binding(
                                get: { VaultSettings.date(fromMinutes: minutes) },
                                set: { draft.reminder = VaultSettings.minutes(from: $0) }
                            ),
                            displayedComponents: .hourAndMinute
                        ) {
                            Text("Time")
                        }
                    }
                }
                Section {
                    ForEach(draft.giftIds, id: \.self) { id in
                        Text(book.gift(id)?.title ?? String(localized: "A deleted gift"))
                    }
                    .onDelete { draft.giftIds.remove(atOffsets: $0) }
                    .onMove { draft.giftIds.move(fromOffsets: $0, toOffset: $1) }
                    Menu {
                        ForEach(book.allGifts.filter { !draft.giftIds.contains($0.id) }) { gift in
                            Button { draft.giftIds.append(gift.id) } label: { Text(gift.title) }
                        }
                    } label: {
                        Label { Text("Add a gift") } icon: { Image(systemName: "plus") }
                    }
                } header: {
                    Text("Gifts, in order")
                }
                if !isNew {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: { Text("Delete series") }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(isNew ? Text("New series") : Text("Edit series"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        var series = draft
                        series.title = series.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? vault.updateNeeds { $0.save(series) }
                        dismiss()
                    } label: { Text("Save") }
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(Text("Delete this series?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(role: .destructive) {
                    try? vault.updateNeeds { $0.deleteSeries(draft.id) }
                    dismiss()
                } label: { Text("Delete series") }
            } message: {
                Text("Its gifts stay in your list.")
            }
        }
    }
}

/// A promise to yourself, kept month by month.
struct PromiseEditor: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var draft: GiftPromise
    @State private var confirmDelete = false

    init(promise: GiftPromise) {
        _draft = State(initialValue: promise)
    }

    var body: some View {
        let book = vault.contents?.needsBook ?? NeedsBook()
        let stored = book.promises.contains { $0.id == draft.id }
        NavigationStack {
            Form {
                Section {
                    TextField(text: $draft.title, axis: .vertical) { Text("e.g. A day that is only mine") }
                        .lineLimit(1...4)
                    Picker(selection: Binding(
                        get: { draft.needId ?? "" },
                        set: { draft.needId = $0.isEmpty ? nil : $0 }
                    )) {
                        Text("No need").tag("")
                        ForEach(book.allNeeds) { need in
                            Text(need.title).tag(need.id)
                        }
                    } label: {
                        Text("Need")
                    }
                    Picker(selection: $draft.from) {
                        ForEach(startMonths) { month in
                            Text(month.nameWithYear).tag(month)
                        }
                    } label: {
                        Text("From")
                    }
                    Stepper(value: $draft.months, in: 1...24) {
                        Text("For \(draft.months) months")
                    }
                } footer: {
                    Text("On the first Saturday of each month, a reminder that does not show what you wrote.")
                }
                Section {
                    ForEach(draft.monthIDs) { month in
                        Toggle(isOn: Binding(
                            get: { draft.kept[month.description] != nil },
                            set: { on in draft.kept[month.description] = on ? DayKey.string(.now) : nil }
                        )) {
                            Text(month.nameWithYear)
                        }
                    }
                } header: {
                    Text("Kept")
                }
                if stored {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: { Text("Delete promise") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(stored ? Text("Edit promise") : Text("New promise"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        var promise = draft
                        promise.title = promise.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? vault.updateNeeds { $0.save(promise) }
                        dismiss()
                    } label: { Text("Save") }
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(Text("Delete this promise?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(role: .destructive) {
                    try? vault.updateNeeds { $0.deletePromise(draft.id) }
                    dismiss()
                } label: { Text("Delete promise") }
            }
        }
    }

    /// This month, the next twelve, and the promise's own start if it is earlier.
    private var startMonths: [MonthID] {
        let now = MonthID.current()
        var months = (0..<13).map { MonthID(year: now.year, month: now.month + $0) }
        if !months.contains(draft.from) { months.insert(draft.from, at: 0) }
        return months
    }
}

/// The box for a hard day: its things, a link and a letter to yourself.
struct CareBoxEditor: View {
    @Environment(Vault.self) private var vault
    @State private var box = CareBox()
    @State private var newItem = ""
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                ForEach(box.items.indices, id: \.self) { index in
                    TextField(text: Binding(
                        get: { index < box.items.count ? box.items[index] : "" },
                        set: { if index < box.items.count { box.items[index] = $0 } }
                    )) { Text("Something that helps") }
                }
                .onDelete { box.items.remove(atOffsets: $0) }
                HStack {
                    TextField(text: $newItem) { Text("e.g. Linden tea with honey") }
                        .onSubmit(add)
                    Button(action: add) { Image(systemName: "plus.circle.fill") }
                        .accessibilityLabel(Text("Add"))
                        .disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("In the box")
            } footer: {
                Text("A tea, a song, a place, a person to call, a film. Whatever helps you on a hard day.")
            }
            Section {
                TextField(text: Binding(
                    get: { box.link ?? "" },
                    set: { box.link = $0.isEmpty ? nil : $0 }
                )) { Text("A playlist or a photo album link") }
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Link")
            }
            Section {
                TextField(text: $box.letter, axis: .vertical) {
                    Text("A few lines from you today, for you on a hard day")
                }
                .lineLimit(4...14)
            } header: {
                Text("A letter to yourself")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(Text("A box for a hard day"))
        .onAppear {
            guard !loaded else { return }
            loaded = true
            box = vault.contents?.needsBook.box ?? CareBox()
        }
        .onDisappear(perform: save)
    }

    private func add() {
        let clean = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        box.items.append(clean)
        newItem = ""
        save()
    }

    private func save() {
        var next = box
        next.items = next.items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        next.letter = next.letter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard next != vault.contents?.needsBook.box else { return }
        next.updatedAt = .now
        try? vault.updateNeeds { $0.box = next }
    }
}

/// The box opened on a hard day.
struct CareBoxView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        let box = vault.contents?.needsBook.box ?? CareBox()
        NavigationStack {
            NotebookPage {
                Text("You prepared this for a day like today.")
                    .font(.notebookTitle(.title2).italic())
                    .foregroundStyle(Theme.moss)
                if !box.items.isEmpty {
                    NotebookCard {
                        SpecimenLabel(text: "In the box")
                        ForEach(box.items.indices, id: \.self) { index in
                            Label { Text(box.items[index]) } icon: { Image(systemName: "leaf") }
                                .foregroundStyle(Theme.ink)
                        }
                    }
                }
                if let link = box.link, let url = URL(string: link), url.scheme?.hasPrefix("http") == true {
                    Button {
                        openURL(url)
                    } label: {
                        Label { Text("Open the link") } icon: { Image(systemName: "music.note") }
                    }
                    .buttonStyle(.fallowSecondary)
                }
                if !box.letter.isEmpty {
                    NotebookCard {
                        SpecimenLabel(text: "From you")
                        Text(box.letter)
                            .font(.notebookTitle(.body))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Written \(box.updatedAt.formatted(.dateTime.day().month(.wide).year()))")
                            .font(.footnote)
                            .foregroundStyle(Theme.inkMuted)
                    }
                }
                Button {
                    dismiss()
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        PauseCenter.shared.isShowing = true
                    }
                } label: {
                    Label { Text("Breathe for two minutes") } icon: { Image(systemName: "wind") }
                }
                .buttonStyle(.fallowRow)
            }
            .navigationTitle(Text("A box for a hard day"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
            }
        }
        .onAppear {
            try? vault.updateNeeds { $0.openBox(on: DayKey.string(.now)) }
        }
    }
}
