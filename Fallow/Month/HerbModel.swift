import Foundation

/// The herbarium: a pressed plant for showing up, never for how well it went. No streaks,
/// nothing is ever lost, and the feeling scales never count. Plants are worked out from what is
/// already in the vault, counting only what was made after the herbarium started. Ids match
/// Răgaz, so a herbarium brought over from Kitchen Tales keeps its plants.
struct HerbBook: Codable, Equatable, Sendable {
    /// When the herbarium started: only what is made from then on counts.
    var since: Date
    /// Months and exercises already in the vault at the start (never counted).
    var oldMonths: [String] = []
    var oldExercises: [String] = []
    /// Plant id to when it was earned. Month plants are "luna:2026-11".
    var earned: [String: Date] = [:]
    /// Plants already pressed into the herbarium.
    var seen: [String] = []
    /// The last day Fallow was opened ("2026-11-13"), for "Welcome back".
    var lastVisit: String?
    /// No moment when a plant comes: it waits in the herbarium instead.
    var quiet: Bool?
    /// The catalogue this book has looked through (nil: the first one, of 20 plants).
    var edition: Int?
    /// Plants of a new catalogue found in what was already written, shown together in one
    /// "Found in the notebook" moment instead of one by one.
    var found: [String]?
    /// A line written on a plant's page, by plant id.
    var lines: [String: String]?

    /// A new herbarium that sets aside what the vault already holds.
    static func starting(_ contents: VaultContents, now: Date, calendar: Calendar = .current) -> HerbBook {
        HerbBook(
            since: now,
            oldMonths: contents.months.map(\.id.description),
            oldExercises: contents.exercises.map(\.id),
            lastVisit: DayKey.string(now, calendar: calendar),
            edition: Herb.edition
        )
    }

    /// Earned and not yet pressed, oldest first.
    var pending: [String] {
        earned.keys.filter { !seen.contains($0) }.sorted { (earned[$0]!, $0) < (earned[$1]!, $1) }
    }

    /// Found in the notebook and not yet pressed.
    var foundPending: [String] {
        let found = Set(found ?? [])
        return pending.filter { found.contains($0) }
    }

    func line(_ id: String) -> String? {
        lines?[id].flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// A group of plants, and the herbarium's chapters (the program sits in the last one).
enum HerbGroup: String, CaseIterable, Sendable {
    case firstSteps, overTime, seasons, needs, hardMoments, surprises, program

    var title: LocalizedStringResource {
        switch self {
        case .firstSteps: "First steps"
        case .overTime: "Over time"
        case .seasons: "Seasons"
        case .needs: "My needs"
        case .hardMoments: "Hard moments"
        case .surprises: "Surprises"
        case .program: "Program"
        }
    }

    /// The line under a chapter's title.
    var intro: LocalizedStringResource {
        switch self {
        case .firstSteps: "The first time you did something for yourself here."
        case .overTime: "What grows slowly, from coming back again and again."
        case .seasons: "One plant for each month you closed with its reflection."
        case .needs: "For the gifts you give yourself, and the needs you keep fed."
        case .hardMoments: "Plants that grow on hard ground. They come when you stopped and took care of yourself."
        case .surprises, .program: "They come on their own, doing what you usually do in Fallow."
        }
    }

    static let chapters: [HerbGroup] = [.firstSteps, .overTime, .seasons, .needs, .hardMoments, .surprises]

    /// The groups whose plants are on this chapter's pages.
    var groups: [HerbGroup] { self == .surprises ? [.surprises, .program] : [self] }

    var roman: String {
        ["I", "II", "III", "IV", "V", "VI"][Self.chapters.firstIndex(of: self) ?? 0]
    }
}

struct Herb: Identifiable, Sendable {
    let id: String
    let group: HerbGroup
    let name: LocalizedStringResource
    /// What brings it, as a fact.
    let how: LocalizedStringResource
    /// The drawing ("plant-<art>" in the asset catalog) and the plant's own name.
    let art: String
    let plant: LocalizedStringResource
    /// The number written next to the plant, for a series.
    var level: Int?
    /// Shown as a sketch with "Surprise" until it comes.
    var secret = false
    /// From the second catalogue: counts everything in the vault, also from before the
    /// herbarium started, so what was already done is found in the notebook.
    var wholeHistory = false

    /// The catalogue's edition. A book from an older one looks through what was written once.
    static let edition = 2

    var imageName: String { "plant-\(art)" }

    static let catalogue: [Herb] = [
        Herb(id: "intentie", group: .firstSteps, name: "First intention", how: "Your first month planned, with its intention.", art: "trifoi", plant: "clover"),
        Herb(id: "vineri", group: .firstSteps, name: "First Friday", how: "Your first note after a Friday exercise.", art: "lavanda", plant: "lavender"),
        Herb(id: "griji", group: .firstSteps, name: "Stone and clay", how: "Your first worry list taken to the end.", art: "feriga", plant: "fern"),
        Herb(id: "reflectie", group: .firstSteps, name: "Looking back", how: "Your first month's reflection.", art: "ginkgo", plant: "ginkgo"),
        Herb(id: "randuri", group: .firstSteps, name: "My own lines", how: "Your first free note in the journal.", art: "numauita", plant: "forget-me-not"),
        Herb(id: "exercitiu", group: .firstSteps, name: "My exercise", how: "The first exercise you wrote or changed in your bank.", art: "margareta", plant: "daisy"),
        Herb(id: "zi", group: .firstSteps, name: "The first day noted", how: "The first day you told Fallow how it felt.", art: "cimbru", plant: "thyme", wholeHistory: true),
        Herb(id: "obicei", group: .firstSteps, name: "A small habit", how: "The first time you lit up a small habit.", art: "busuioc", plant: "basil", wholeHistory: true),
        Herb(id: "seri5", group: .overTime, name: "5 evenings for me", how: "5 notes after exercises, any time.", art: "spic", plant: "wheat", level: 5),
        Herb(id: "seri15", group: .overTime, name: "15 evenings for me", how: "15 notes after exercises, any time.", art: "spic", plant: "wheat", level: 15),
        Herb(id: "seri30", group: .overTime, name: "30 evenings for me", how: "30 notes after exercises, any time.", art: "spic", plant: "wheat", level: 30),
        Herb(id: "griji5", group: .overTime, name: "Lighter", how: "5 worry lists, in any weeks.", art: "coada", plant: "horsetail", level: 5),
        Herb(id: "griji12", group: .overTime, name: "Clear water", how: "12 worry lists, in any weeks.", art: "coada", plant: "horsetail", level: 12),
        Herb(id: "luni3", group: .overTime, name: "Three seasons", how: "3 months planned, any of them.", art: "mesteacan", plant: "birch", level: 3),
        Herb(id: "banca5", group: .overTime, name: "My bank", how: "5 of your own exercises in the bank, written or changed.", art: "rozmarin", plant: "rosemary", level: 5),
        Herb(id: "semn", group: .overTime, name: "The month's sign", how: "You said in the month's reflection that you saw the sign you chose.", art: "macese", plant: "wild rose"),
        Herb(id: "dar", group: .needs, name: "The first gift", how: "The first gift you gave yourself for a need.", art: "menta", plant: "mint", wholeHistory: true),
        Herb(id: "dar10", group: .needs, name: "Ten gifts", how: "10 gifts given to yourself, any time.", art: "salvie", plant: "sage", level: 10, wholeHistory: true),
        Herb(id: "harta", group: .needs, name: "The whole map", how: "Every need on your map got at least one gift.", art: "galbenele", plant: "marigold", wholeHistory: true),
        Herb(id: "serie", group: .needs, name: "A series to the end", how: "Every gift of a series, given.", art: "melisa", plant: "lemon balm", wholeHistory: true),
        Herb(id: "promisiune", group: .needs, name: "A promise kept", how: "A promise to yourself kept three months.", art: "sanziene", plant: "lady's bedstraw", wholeHistory: true),
        Herb(id: "anual", group: .needs, name: "The gift of the year", how: "A yearly gift given in its year.", art: "iasomie", plant: "jasmine", wholeHistory: true),
        Herb(id: "pauza", group: .hardMoments, name: "Two minutes", how: "Your first Two minutes of breathing.", art: "pelin", plant: "wormwood", wholeHistory: true),
        Herb(id: "pauze10", group: .hardMoments, name: "Ten pauses", how: "10 times Two minutes, any time.", art: "pelin", plant: "wormwood", level: 10, wholeHistory: true),
        Herb(id: "pornit", group: .hardMoments, name: "What set it off", how: "A line about what set off a hard moment, written after Two minutes.", art: "patlagina", plant: "plantain", wholeHistory: true),
        Herb(id: "roata", group: .hardMoments, name: "My wheel", how: "The wheel's slices changed into your own words.", art: "coadasoricelului", plant: "yarrow", wholeHistory: true),
        Herb(id: "cutie", group: .hardMoments, name: "The box", how: "The box for a hard day, opened.", art: "valeriana", plant: "valerian", wholeHistory: true),
        Herb(id: "scrisoare", group: .hardMoments, name: "A letter for later", how: "A letter to yourself left in the box for a hard day.", art: "tataneasa", plant: "comfrey", wholeHistory: true),
        Herb(id: "libera", group: .surprises, name: "A free evening", how: "A Friday left free. Rest is an exercise too.", art: "mac", plant: "poppy", secret: true),
        Herb(id: "pas", group: .surprises, name: "The small step", how: "A small step chosen in the worry list.", art: "fraga", plant: "wild strawberry", secret: true),
        Herb(id: "parinte", group: .surprises, name: "The good parent", how: "The three gentle questions, answered.", art: "musetel", plant: "chamomile", secret: true),
        Herb(id: "revenit", group: .surprises, name: "Welcome back", how: "You came back to Fallow after a pause of more than three weeks.", art: "papadie", plant: "dandelion", secret: true),
        Herb(id: "claude", group: .surprises, name: "I asked", how: "Your first conversation with Claude.", art: "clopotel", plant: "bellflower", secret: true),
        Herb(id: "program", group: .program, name: "The 28 days", how: "A note for each exercise of the 28-day program, in any order and at your own pace.", art: "cununa", plant: "wreath"),
    ]

    static func find(_ id: String) -> Herb? {
        if let month = monthOf(id) { return monthHerb(month) }
        return catalogue.first { $0.id == id }
    }

    /// "luna:2026-11" to its month.
    static func monthOf(_ id: String) -> MonthID? {
        guard id.hasPrefix("luna:") else { return nil }
        return MonthID(string: String(id.dropFirst(5)))
    }

    static func monthID(_ month: MonthID) -> String { "luna:\(month)" }

    /// The plant of each month of the year, by season.
    static func monthHerb(_ month: MonthID) -> Herb {
        let (art, plant): (String, LocalizedStringResource) = switch month.month {
        case 1: ("brad", "fir")
        case 2: ("ghiocel", "snowdrop")
        case 3: ("viorea", "squill")
        case 4: ("lalea", "tulip")
        case 5: ("lacramioara", "lily of the valley")
        case 6: ("tei", "linden")
        case 7: ("sunatoare", "St John's wort")
        case 8: ("floarea", "sunflower")
        case 9: ("vita", "grapevine")
        case 10: ("artar", "maple")
        case 11: ("stejar", "oak")
        default: ("vasc", "mistletoe")
        }
        let title = month.name.prefix(1).uppercased() + month.name.dropFirst()
        return Herb(
            id: monthID(month), group: .seasons,
            name: "\(title)",
            how: "\(month.nameWithYear), closed with the month's reflection.",
            art: art, plant: plant
        )
    }

    /// The catalogue plants a person can see: the program only when its pack is in the bank.
    static func visible(hasProgram: Bool) -> [Herb] {
        catalogue.filter { $0.id != "program" || hasProgram }
    }
}

/// What the rules look at, beyond the vault itself.
struct HerbFacts: Sendable {
    /// A message to Claude written after the start (the coach comes in a later version).
    var asked = false
    /// Fallow opened today after more than three weeks away.
    var returned = false
    /// Today, "2026-11-13".
    var today: String
}

/// The counts the rules need, from what was made after the start only.
struct HerbTally: Equatable, Sendable {
    var intention = 0
    var evenings = 0
    var worries = 0
    var reflections: [MonthID] = []
    var free = 0
    var own = 0
    var months = 0
    var sign = false
    var rest = false
    var step = false
    var parent = false
    /// [done, all] for the 28-day program, when its pack is in the bank.
    var program: (done: Int, all: Int)?
    // The second catalogue, from everything in the vault.
    var moodDays = 0
    var habitDays = 0
    var gifts = 0
    var wholeMap = false
    var seriesDone = false
    var promiseKept = false
    var yearlyKept = false
    var pauses = 0
    var pauseNote = false
    var ownWheel = false
    var boxOpened = false
    var boxLetter = false

    static func == (a: HerbTally, b: HerbTally) -> Bool {
        a.intention == b.intention && a.evenings == b.evenings && a.worries == b.worries
            && a.reflections == b.reflections && a.free == b.free && a.own == b.own && a.months == b.months
            && a.sign == b.sign && a.rest == b.rest && a.step == b.step && a.parent == b.parent
            && a.program?.done == b.program?.done && a.program?.all == b.program?.all
            && a.moodDays == b.moodDays && a.habitDays == b.habitDays && a.gifts == b.gifts
            && a.wholeMap == b.wholeMap && a.seriesDone == b.seriesDone && a.promiseKept == b.promiseKept
            && a.yearlyKept == b.yearlyKept && a.pauses == b.pauses && a.pauseNote == b.pauseNote
            && a.ownWheel == b.ownWheel && a.boxOpened == b.boxOpened && a.boxLetter == b.boxLetter
    }
}

enum Herbarium {
    /// A pause long enough for "Welcome back".
    static let awayDays = 21

    /// The 28-day program: a pack in the bank with "28" in its name (only on the phones that have it).
    static func isProgramPack(_ title: String?) -> Bool {
        guard let title else { return false }
        return title.contains(/\b28\b/)
    }

    static func hasProgram(_ contents: VaultContents) -> Bool {
        contents.exercises.contains { isProgramPack($0.packTitle) }
    }

    private static func filled(_ text: String?) -> Bool {
        !(text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func tally(_ book: HerbBook, _ contents: VaultContents, today: String, calendar: Calendar = .current) -> HerbTally {
        let notes = contents.notes.filter { $0.createdAt >= book.since }
        let months = contents.months.filter { !book.oldMonths.contains($0.id.description) && $0.savedAt >= book.since }
        let own = contents.exercises.filter { !book.oldExercises.contains($0.id) && ($0.packId == nil || $0.edited == true) }
        let worries = notes.filter { $0.kind == .worry }
        let reflections = notes.filter { $0.kind == .reflection }
        let program = contents.exercises.filter { isProgramPack($0.packTitle) }
        let done = Set(notes.compactMap(\.exerciseId))

        var t = HerbTally()
        t.intention = months.filter { filled($0.intention) }.count
        t.evenings = notes.filter { $0.kind == .friday }.count
        t.worries = worries.count
        t.reflections = reflections.map(\.month)
        t.free = notes.filter { $0.kind == .free }.count
        t.own = own.count
        t.months = months.count
        t.sign = reflections.contains { ["yes", "da"].contains($0.answers?[ReflectionQuestion.signKey] ?? "") }
        // A Friday chosen free: left free when the month was planned, and only Fridays after
        // that day (planning on the 20th does not make the past Fridays "chosen").
        t.rest = months.contains { month in
            let planned = DayKey.string(month.plannedAt ?? month.savedAt, calendar: calendar)
            return month.fridays.contains {
                $0.exerciseId == nil && !filled($0.title) && $0.date > planned && $0.date <= today
            }
        }
        t.step = worries.contains { filled($0.worry?.step) }
        t.parent = worries.contains {
            let p = $0.worry?.parent
            return filled(p?.what) && filled(p?.hardest) && filled(p?.need)
        }
        if !program.isEmpty {
            t.program = (program.filter { done.contains($0.id) }.count, program.count)
        }

        // The second catalogue counts everything, also from before the herbarium started.
        t.moodDays = contents.moods.count
        t.habitDays = contents.rhythmLog.values.filter { !$0.isEmpty }.count
        let needs = contents.needsBook
        t.gifts = needs.given.count
        let shown = needs.allNeeds.map(\.id).filter { !needs.hiddenNeeds.contains($0) }
        let fed = Set(needs.given.compactMap(\.needId))
        t.wholeMap = shown.count >= 3 && shown.allSatisfy { fed.contains($0) }
        let given = Set(needs.given.map(\.giftId))
        t.seriesDone = needs.series.contains { !$0.giftIds.isEmpty && $0.giftIds.allSatisfy { given.contains($0) } }
        t.promiseKept = needs.promises.contains { $0.kept.count >= 3 }
        t.yearlyKept = needs.yearly.contains { !$0.kept.isEmpty }
        t.pauses = contents.pauses.count
        let pauseTitle = String(localized: "Two minutes")
        t.pauseNote = contents.notes.contains { $0.kind == .free && $0.title == pauseTitle && filled($0.text) }
        t.ownWheel = contents.wheel != nil
        t.boxOpened = !(needs.box?.opened.isEmpty ?? true)
        t.boxLetter = filled(needs.box?.letter)
        return t
    }

    /// [done so far, needed] for a plant of the catalogue.
    static func progress(_ id: String, _ t: HerbTally, _ facts: HerbFacts) -> (Int, Int) {
        switch id {
        case "intentie": (t.intention, 1)
        case "vineri": (t.evenings, 1)
        case "griji": (t.worries, 1)
        case "reflectie": (t.reflections.count, 1)
        case "randuri": (t.free, 1)
        case "exercitiu": (t.own, 1)
        case "seri5": (t.evenings, 5)
        case "seri15": (t.evenings, 15)
        case "seri30": (t.evenings, 30)
        case "griji5": (t.worries, 5)
        case "griji12": (t.worries, 12)
        case "luni3": (t.months, 3)
        case "banca5": (t.own, 5)
        case "semn": (t.sign ? 1 : 0, 1)
        case "libera": (t.rest ? 1 : 0, 1)
        case "pas": (t.step ? 1 : 0, 1)
        case "parinte": (t.parent ? 1 : 0, 1)
        case "revenit": (facts.returned ? 1 : 0, 1)
        case "claude": (facts.asked ? 1 : 0, 1)
        case "program": t.program.map { ($0.done, $0.all) } ?? (0, 1)
        case "zi": (t.moodDays, 1)
        case "obicei": (t.habitDays, 1)
        case "dar": (t.gifts, 1)
        case "dar10": (t.gifts, 10)
        case "harta": (t.wholeMap ? 1 : 0, 1)
        case "serie": (t.seriesDone ? 1 : 0, 1)
        case "promisiune": (t.promiseKept ? 1 : 0, 1)
        case "anual": (t.yearlyKept ? 1 : 0, 1)
        case "pauza": (t.pauses, 1)
        case "pauze10": (t.pauses, 10)
        case "pornit": (t.pauseNote ? 1 : 0, 1)
        case "roata": (t.ownWheel ? 1 : 0, 1)
        case "cutie": (t.boxOpened ? 1 : 0, 1)
        case "scrisoare": (t.boxLetter ? 1 : 0, 1)
        default: (0, 1)
        }
    }

    /// Gives every plant now due. Returns the plants just earned.
    @discardableResult
    static func earn(_ book: inout HerbBook, _ contents: VaultContents, facts: HerbFacts, now: Date, calendar: Calendar = .current) -> [String] {
        let t = tally(book, contents, today: facts.today, calendar: calendar)
        var fresh: [String] = []
        for herb in Herb.catalogue where book.earned[herb.id] == nil {
            let (have, need) = progress(herb.id, t, facts)
            if have >= need, need > 0, herb.id != "program" || t.program != nil { fresh.append(herb.id) }
        }
        for month in t.reflections {
            let id = Herb.monthID(month)
            if book.earned[id] == nil, !fresh.contains(id) { fresh.append(id) }
        }
        for id in fresh { book.earned[id] = now }
        return fresh
    }

    /// Whole days from one "2026-11-13" to another.
    static func daysBetween(_ a: String, _ b: String, calendar: Calendar = .current) -> Int {
        guard let from = DayKey.date(a, calendar: calendar), let to = DayKey.date(b, calendar: calendar) else { return 0 }
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }
}

extension VaultContents {
    /// Starts the herbarium if needed and gives every plant now due. `visit`: Fallow was just
    /// opened (for "Welcome back"). Returns the plants just earned.
    @discardableResult
    mutating func checkHerbarium(visit: Bool = false, now: Date = .now, calendar: Calendar = .current) -> [String] {
        var book = herbarium ?? HerbBook.starting(self, now: now, calendar: calendar)
        let today = DayKey.string(now, calendar: calendar)
        let returned = visit && book.lastVisit.map { Herbarium.daysBetween($0, today, calendar: calendar) > Herbarium.awayDays } == true
        let fresh = Herbarium.earn(&book, self, facts: HerbFacts(asked: askedClaude, returned: returned, today: today), now: now, calendar: calendar)
        if (book.edition ?? 1) < Herb.edition {
            // A book from before the new plants: what was already done is found together, once.
            let added = Set(Herb.catalogue.filter(\.wholeHistory).map(\.id))
            let found = fresh.filter { added.contains($0) }
            if !found.isEmpty { book.found = (book.found ?? []) + found }
            book.edition = Herb.edition
        }
        if visit { book.lastVisit = today }
        if book != herbarium { herbarium = book }
        return fresh
    }

    /// The plant was pressed into the herbarium.
    mutating func pressPlant(_ id: String) {
        guard var book = herbarium, !book.seen.contains(id) else { return }
        book.seen.append(id)
        book.found?.removeAll { $0 == id }
        if book.found?.isEmpty == true { book.found = nil }
        herbarium = book
    }

    /// A line of your own on a plant's page (empty takes it off).
    mutating func setHerbLine(_ text: String, for id: String) {
        guard var book = herbarium else { return }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines = book.lines ?? [:]
        lines[id] = text.isEmpty ? nil : text
        book.lines = lines.isEmpty ? nil : lines
        herbarium = book
    }

    /// [have, need] for a plant not yet earned.
    func herbProgress(_ id: String, now: Date = .now) -> (Int, Int) {
        guard let book = herbarium else { return (0, 1) }
        let today = DayKey.string(now)
        return Herbarium.progress(id, Herbarium.tally(book, self, today: today), HerbFacts(asked: askedClaude, today: today))
    }
}
