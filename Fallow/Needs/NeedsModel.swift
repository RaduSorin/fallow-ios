import Foundation

/// A basic need, such as rest or autonomy. The starter ones come with Fallow (in the app's
/// language, see `Starter`); the person can rename them, hide them or add their own.
struct Need: Codable, Equatable, Sendable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    /// How it feels when the need is met, one or two sentences.
    var feels: String?
}

/// A gift the person gives themselves for a need: something to do or to offer themselves,
/// what it really says, and a question to answer in the journal.
struct Gift: Codable, Equatable, Sendable, Identifiable {
    var id: String = UUID().uuidString
    var needId: String?
    var title: String
    /// What to give yourself, as plain text.
    var text: String = ""
    /// What you really give yourself with it ("my needs count too").
    var message: String?
    /// A question to end with; the answer becomes a journal note.
    var question: String?
    /// Where it came from: a series pasted from emails, or a gift file. Nil: written here.
    var source: String?
}

/// A list of gifts with a rhythm: one a day (like twelve days in December), a week or a month.
struct GiftSeries: Codable, Equatable, Sendable, Identifiable {
    enum Cadence: String, Codable, CaseIterable, Sendable, Identifiable {
        case daily, weekly, monthly
        var id: String { rawValue }

        var label: LocalizedStringResource {
            switch self {
            case .daily: "One a day"
            case .weekly: "One a week"
            case .monthly: "One a month"
            }
        }
    }

    var id: String = UUID().uuidString
    var title: String
    var cadence: Cadence = .daily
    /// The day of the first gift ("2026-12-13"). Nil: not started yet.
    var start: String?
    var giftIds: [String] = []
    /// A reminder on each gift's day, minutes after midnight. Nil: no reminder.
    var reminder: Int? = 8 * 60

    /// The day each gift of the series falls on.
    func days(calendar: Calendar = .current) -> [String] {
        guard let start, let first = DayKey.date(start, calendar: calendar) else { return [] }
        return giftIds.indices.compactMap { index in
            let date: Date?
            switch cadence {
            case .daily: date = calendar.date(byAdding: .day, value: index, to: first)
            case .weekly: date = calendar.date(byAdding: .day, value: 7 * index, to: first)
            case .monthly: date = calendar.date(byAdding: .month, value: index, to: first)
            }
            return date.map { DayKey.string($0, calendar: calendar) }
        }
    }

    /// The gift that is current on a day: the one of that day, or for a weekly or monthly
    /// series the last one already started. Nil before the start and after the last gift's time.
    func current(on day: String, calendar: Calendar = .current) -> (index: Int, giftId: String)? {
        let days = days(calendar: calendar)
        guard let index = days.lastIndex(where: { $0 <= day }) else { return nil }
        if cadence == .daily, days[index] != day { return nil }
        // A weekly or monthly gift lasts until the next one; the last one lasts one period.
        if index == days.count - 1, cadence != .daily,
           let first = DayKey.date(days[index], calendar: calendar),
           let end = calendar.date(byAdding: cadence == .weekly ? .day : .month, value: cadence == .weekly ? 7 : 1, to: first),
           day >= DayKey.string(end, calendar: calendar) {
            return nil
        }
        return (index, giftIds[index])
    }
}

/// A promise to yourself for every month of a stretch, like a day a month that is only yours.
struct GiftPromise: Codable, Equatable, Sendable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    var needId: String?
    var from: MonthID
    var months: Int = 12
    /// Month ("2027-01") to the day it was kept.
    var kept: [String: String] = [:]

    var monthIDs: [MonthID] {
        (0..<max(1, months)).map { MonthID(year: from.year, month: from.month + $0) }
    }

    func covers(_ month: MonthID) -> Bool { month >= from && monthIDs.contains(month) }
}

/// A gift given: which one, on what day, for which need. It feeds the needs map.
struct GiftGiven: Codable, Equatable, Sendable, Identifiable {
    var id: String = UUID().uuidString
    var giftId: String
    var needId: String?
    var day: String
}

/// "A box for a hard day": things that help, prepared on a good day, offered on a hard one.
struct CareBox: Codable, Equatable, Sendable {
    /// One thing per line: a tea, a song, a place, a person to call.
    var items: [String] = []
    /// A link to keep with it, such as a playlist.
    var link: String?
    /// A few lines written to yourself for that day.
    var letter: String = ""
    var updatedAt: Date = .now
    /// Days it was opened.
    var opened: [String] = []

    var isEmpty: Bool {
        items.isEmpty && (link ?? "").isEmpty && letter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Everything about needs and gifts. Starter needs and gifts are not stored: only the person's
/// own, their changes to starter ones (same id), and which starter ones they hid.
struct NeedsBook: Codable, Equatable, Sendable {
    var needs: [Need] = []
    var hiddenNeeds: [String] = []
    var gifts: [Gift] = []
    var hiddenGifts: [String] = []
    var series: [GiftSeries] = []
    var promises: [GiftPromise] = []
    var given: [GiftGiven] = []
    /// Sunday ("2026-12-06") to the need that went hungry that week.
    var hungry: [String: String] = [:]
    /// Month ("2026-12") to the month's need.
    var monthNeeds: [String: String] = [:]
    var box: CareBox?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        needs = try c.decodeIfPresent([Need].self, forKey: .needs) ?? []
        hiddenNeeds = try c.decodeIfPresent([String].self, forKey: .hiddenNeeds) ?? []
        gifts = try c.decodeIfPresent([Gift].self, forKey: .gifts) ?? []
        hiddenGifts = try c.decodeIfPresent([String].self, forKey: .hiddenGifts) ?? []
        series = try c.decodeIfPresent([GiftSeries].self, forKey: .series) ?? []
        promises = try c.decodeIfPresent([GiftPromise].self, forKey: .promises) ?? []
        given = try c.decodeIfPresent([GiftGiven].self, forKey: .given) ?? []
        hungry = try c.decodeIfPresent([String: String].self, forKey: .hungry) ?? [:]
        monthNeeds = try c.decodeIfPresent([String: String].self, forKey: .monthNeeds) ?? [:]
        box = try c.decodeIfPresent(CareBox.self, forKey: .box)
    }

    // MARK: Needs and gifts, starter ones included

    /// The needs to show: starter ones (changed or not) unless hidden, then the person's own.
    var allNeeds: [Need] {
        let own = Dictionary(needs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let starter = Starter.needs.filter { !hiddenNeeds.contains($0.id) }.map { own[$0.id] ?? $0 }
        let starterIDs = Set(Starter.needs.map(\.id))
        return starter + needs.filter { !starterIDs.contains($0.id) }
    }

    func need(_ id: String?) -> Need? {
        guard let id else { return nil }
        return allNeeds.first { $0.id == id }
    }

    var allGifts: [Gift] {
        let own = Dictionary(gifts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let starter = Starter.gifts.filter { !hiddenGifts.contains($0.id) }.map { own[$0.id] ?? $0 }
        let starterIDs = Set(Starter.gifts.map(\.id))
        return starter + gifts.filter { !starterIDs.contains($0.id) }
    }

    func gift(_ id: String?) -> Gift? {
        guard let id else { return nil }
        return allGifts.first { $0.id == id }
    }

    func gifts(for need: String) -> [Gift] {
        allGifts.filter { $0.needId == need }
    }

    static func isStarter(_ id: String) -> Bool {
        Starter.needs.contains { $0.id == id } || Starter.gifts.contains { $0.id == id }
    }

    mutating func save(_ need: Need) {
        if let index = needs.firstIndex(where: { $0.id == need.id }) {
            needs[index] = need
        } else {
            needs.append(need)
        }
    }

    mutating func deleteNeed(_ id: String) {
        needs.removeAll { $0.id == id }
        if Starter.needs.contains(where: { $0.id == id }), !hiddenNeeds.contains(id) { hiddenNeeds.append(id) }
        // Gifts and promises keep their text; they are no longer under a need.
        for index in gifts.indices where gifts[index].needId == id { gifts[index].needId = nil }
        for index in promises.indices where promises[index].needId == id { promises[index].needId = nil }
        monthNeeds = monthNeeds.filter { $0.value != id }
    }

    mutating func save(_ gift: Gift) {
        if let index = gifts.firstIndex(where: { $0.id == gift.id }) {
            gifts[index] = gift
        } else {
            gifts.append(gift)
        }
    }

    mutating func deleteGift(_ id: String) {
        gifts.removeAll { $0.id == id }
        if Starter.gifts.contains(where: { $0.id == id }), !hiddenGifts.contains(id) { hiddenGifts.append(id) }
        for index in series.indices { series[index].giftIds.removeAll { $0 == id } }
    }

    /// Brings back the starter needs and gifts that were hidden.
    mutating func restoreStarter() {
        hiddenNeeds = []
        hiddenGifts = []
    }

    // MARK: Series

    mutating func save(_ series: GiftSeries) {
        if let index = self.series.firstIndex(where: { $0.id == series.id }) {
            self.series[index] = series
        } else {
            self.series.append(series)
        }
    }

    mutating func deleteSeries(_ id: String) {
        series.removeAll { $0.id == id }
    }

    struct SeriesGift: Equatable, Sendable, Identifiable {
        var series: GiftSeries
        var index: Int
        var gift: Gift
        var id: String { series.id }
    }

    /// The gifts of every series that fall on a day.
    func seriesGifts(on day: String, calendar: Calendar = .current) -> [SeriesGift] {
        series.compactMap { series in
            guard let current = series.current(on: day, calendar: calendar), let gift = gift(current.giftId) else { return nil }
            return SeriesGift(series: series, index: current.index, gift: gift)
        }
    }

    // MARK: Giving

    func wasGiven(_ giftId: String, on day: String) -> Bool {
        given.contains { $0.giftId == giftId && $0.day == day }
    }

    /// Marks a gift given on a day, or takes the mark off when it was already there.
    mutating func toggleGiven(_ gift: Gift, on day: String) {
        if let index = given.firstIndex(where: { $0.giftId == gift.id && $0.day == day }) {
            given.remove(at: index)
        } else {
            given.append(GiftGiven(giftId: gift.id, needId: gift.needId, day: day))
        }
    }

    // MARK: Promises

    mutating func save(_ promise: GiftPromise) {
        if let index = promises.firstIndex(where: { $0.id == promise.id }) {
            promises[index] = promise
        } else {
            promises.append(promise)
        }
    }

    mutating func deletePromise(_ id: String) {
        promises.removeAll { $0.id == id }
    }

    func promises(in month: MonthID) -> [GiftPromise] {
        promises.filter { $0.covers(month) }
    }

    mutating func toggleKept(_ promiseId: String, month: MonthID, day: String) {
        guard let index = promises.firstIndex(where: { $0.id == promiseId }) else { return }
        let key = month.description
        if promises[index].kept[key] != nil {
            promises[index].kept[key] = nil
        } else {
            promises[index].kept[key] = day
        }
    }

    // MARK: The month's need and the Sunday tap

    func monthNeed(_ month: MonthID) -> Need? {
        need(monthNeeds[month.description])
    }

    mutating func setMonthNeed(_ id: String?, for month: MonthID) {
        monthNeeds[month.description] = id
    }

    /// The Sunday that closes the week of a day ("2026-12-06" for any day from Monday 30 Nov).
    static func sunday(of date: Date, calendar: Calendar = .current) -> String {
        let weekday = calendar.component(.weekday, from: date)
        let ahead = (8 - weekday) % 7
        return DayKey.string(calendar.date(byAdding: .day, value: ahead, to: date) ?? date, calendar: calendar)
    }

    /// Sets the week's hungry need, or takes it off when the same one is tapped again.
    mutating func tapHungry(_ needId: String, week sunday: String) {
        hungry[sunday] = hungry[sunday] == needId ? nil : needId
    }

    // MARK: The map

    struct MapRow: Equatable, Sendable, Identifiable {
        var need: Need
        /// Gifts given and promises kept for this need.
        var fed: Int
        /// Weeks it was tapped as the hungry one.
        var hungry: Int
        var id: String { need.id }

        /// How fed it was, 0 to 1: fed against fed and hungry together. Nil with no data.
        var share: Double? {
            fed + hungry == 0 ? nil : Double(fed) / Double(fed + hungry)
        }
    }

    /// Each need over the days from `since` to `until` (both "2026-09-05" keys, inclusive).
    func map(since: String, until: String) -> [MapRow] {
        allNeeds.map { need in
            let gifts = given.filter { $0.needId == need.id && $0.day >= since && $0.day <= until }.count
            let kept = promises.filter { $0.needId == need.id }.flatMap { $0.kept.values }.filter { $0 >= since && $0 <= until }.count
            let weeks = hungry.filter { $0.value == need.id && $0.key >= since && $0.key <= until }.count
            return MapRow(need: need, fed: gifts + kept, hungry: weeks)
        }
    }

    /// The last three months of the map, today included.
    func recentMap(now: Date = .now, calendar: Calendar = .current) -> [MapRow] {
        let start = calendar.date(byAdding: .month, value: -3, to: now) ?? now
        return map(since: DayKey.string(start, calendar: calendar), until: DayKey.string(now, calendar: calendar))
    }

    /// The need that went hungry most against how often it was fed, if any was tapped.
    static func hungriest(_ rows: [MapRow]) -> Need? {
        rows.filter { $0.hungry > 0 }
            .max { ($0.hungry - $0.fed, $0.hungry) < ($1.hungry - $1.fed, $1.hungry) }?
            .need
    }

    /// For planning a month: the need least fed lately. With no data, nil.
    func proposedNeed(now: Date = .now, calendar: Calendar = .current) -> Need? {
        Self.hungriest(recentMap(now: now, calendar: calendar))
    }

    // MARK: Care box

    mutating func openBox(on day: String) {
        guard box != nil, box?.opened.contains(day) == false else { return }
        box?.opened.append(day)
    }
}

extension VaultContents {
    /// The needs book, or an empty one (starter needs and gifts only).
    var needsBook: NeedsBook { needs ?? NeedsBook() }

    /// Changes the needs book, creating it on first use.
    mutating func updateNeeds(_ change: (inout NeedsBook) -> Void) {
        var book = needs ?? NeedsBook()
        change(&book)
        needs = book
    }
}
