import Foundation

/// A year in Fallow, worked out on the phone from the vault. Never the journal's text.
struct YearSummary: Equatable, Sendable {
    struct Month: Equatable, Sendable, Identifiable {
        var id: MonthID
        var intention: String
        var fridaysDone: Int
        /// The month's plant was pressed (its reflection was written).
        var plant: Bool
    }

    struct Helped: Equatable, Sendable, Identifiable {
        var title: String
        var yes: Int
        var id: String { title }
    }

    var year: Int
    /// Every month of the year that had a plan, in order.
    var months: [Month]
    var fridaysDone: Int
    var notes: Int
    var plants: Int
    var pauses: Int
    /// The exercises rated "it fitted" most often, best first (up to three).
    var helped: [Helped]
    /// The month with the most Fridays done, if any Friday was done.
    var fullest: Month?
    /// Nights in time for the sleep rhythm, and nights read from Health.
    var nightsInTime: Int
    var nightsKnown: Int
    /// Gifts given to yourself and promises to yourself kept, and the need fed most.
    var giftsGiven: Int
    var promisesKept: Int
    var mostFed: String?

    init(_ contents: VaultContents, year: Int, calendar: Calendar = .current) {
        self.year = year
        let prefix = String(format: "%04d-", year)
        let yearNotes = contents.notes.filter { $0.date.hasPrefix(prefix) }
        let plants = contents.herbarium?.earned ?? [:]

        months = contents.months
            .filter { $0.id.year == year }
            .sorted { $0.id < $1.id }
            .map { plan in
                Month(
                    id: plan.id,
                    intention: plan.intention.trimmingCharacters(in: .whitespacesAndNewlines),
                    fridaysDone: MonthSummary(plan: plan, notes: contents.notes(in: plan.id)).fridaysDone,
                    plant: plants[Herb.monthID(plan.id)] != nil
                )
            }
        fridaysDone = months.reduce(0) { $0 + $1.fridaysDone }
        notes = yearNotes.filter { $0.kind != .reflection }.count
        self.plants = plants.values.filter { calendar.component(.year, from: $0) == year }.count
        pauses = contents.pauses.filter { $0.day.hasPrefix(prefix) }.count
        let book = contents.needsBook
        giftsGiven = book.given.filter { $0.day.hasPrefix(prefix) }.count
            + book.yearly.filter { $0.kept[String(year)] != nil }.count
        promisesKept = book.promises.flatMap { $0.kept.values }.filter { $0.hasPrefix(prefix) }.count
        let fed = book.map(since: "\(prefix)01-01", until: "\(prefix)12-31").filter { $0.fed > 0 }
        mostFed = fed.max { ($0.fed, $1.need.title) < ($1.fed, $0.need.title) }?.need.title

        var counts: [String: Int] = [:]
        for note in yearNotes where note.kind == .friday && note.fit == .yes {
            let title = contents.exercise(note.exerciseId)?.title ?? note.title ?? ""
            let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { continue }
            counts[clean, default: 0] += 1
        }
        helped = counts
            .map { Helped(title: $0.key, yes: $0.value) }
            .sorted { ($0.yes, $1.title) > ($1.yes, $0.title) }
            .prefix(3)
            .map { $0 }
        fullest = months.filter { $0.fridaysDone > 0 }.max { ($0.fridaysDone, $1.id) < ($1.fridaysDone, $0.id) }

        if let before = contents.sleepRhythm?.sleepBefore {
            let nights = contents.sleepLog.filter { $0.key.hasPrefix(prefix) }
            nightsKnown = nights.count
            nightsInTime = nights.values.filter { $0 < SleepNight.limit(before) }.count
        } else {
            nightsKnown = 0
            nightsInTime = 0
        }
    }

    var isEmpty: Bool { months.isEmpty && notes == 0 }

    /// What Claude reads for the year's letter: intentions and numbers only, never notes.
    var digest: String {
        var lines = ["Year: \(year)"]
        for month in months {
            let intention = month.intention.isEmpty ? "(no intention)" : String(month.intention.prefix(200))
            lines.append("\(month.id): intention \"\(intention)\", Fridays done: \(month.fridaysDone)")
        }
        lines.append("Fridays done in the year: \(fridaysDone)")
        lines.append("Notes written: \(notes)")
        lines.append("Herbarium plants earned: \(plants)")
        if pauses > 0 { lines.append("Two-minute breathing pauses taken: \(pauses)") }
        if giftsGiven > 0 { lines.append("Gifts given to oneself: \(giftsGiven)") }
        if promisesKept > 0 { lines.append("Monthly promises to oneself kept: \(promisesKept)") }
        if !helped.isEmpty {
            lines.append("Exercises that fitted most often: " + helped.map { "\($0.title) (\($0.yes)×)" }.joined(separator: ", "))
        }
        if nightsKnown > 0 { lines.append("Nights asleep in time: \(nightsInTime) of \(nightsKnown)") }
        return lines.joined(separator: "\n")
    }

    /// The year shown on the Month page: from 15 December the year ending, in January the one
    /// that just ended; otherwise nil.
    static func featured(now: Date = .now, calendar: Calendar = .current) -> Int? {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        if month == 12 && day >= 15 { return year }
        if month == 1 { return year - 1 }
        return nil
    }
}
