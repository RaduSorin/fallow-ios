import Foundation

/// How far the month's Fridays have come, and the help to fill them from the bank.
/// Pure, so it can be tested; the screens only read it.
extension VaultContents {
    /// The note written after a Friday's exercise (the newest, if there are several).
    func fridayNote(on day: String) -> Note? {
        notes
            .filter { $0.kind == .friday && $0.date == day }
            .max { $0.createdAt < $1.createdAt }
    }

    /// The plan's Fridays that have a note, so they get a check mark.
    func fridaysDone(_ plan: MonthPlan) -> Set<String> {
        let dates = Set(plan.fridays.map(\.date))
        return Set(notes.filter { $0.kind == .friday && dates.contains($0.date) }.map(\.date))
    }

    /// The exercises planned in the two months before this one, to leave them for later.
    func recentlyUsedExercises(before month: MonthID) -> Set<String> {
        let earlier = [month.previous, month.previous.previous]
        return Set(earlier.flatMap { plan(for: $0)?.fridays.compactMap(\.exerciseId) ?? [] })
    }
}

extension MonthPlan {
    /// Fills the empty Fridays from `today` on with exercises from the bank, in the bank's order
    /// (a program keeps its sequence), the ones not used recently first, like Răgaz did.
    /// Fridays already chosen or written by hand, and Fridays already past, stay as they are.
    func proposing(from bank: [Exercise], recentlyUsed: Set<String>, today: String) -> MonthPlan {
        let chosen = Set(fridays.compactMap(\.exerciseId))
        let fresh = bank.filter { !recentlyUsed.contains($0.id) && !chosen.contains($0.id) }
        let again = bank.filter { recentlyUsed.contains($0.id) && !chosen.contains($0.id) }
        let pool = fresh + again
        guard !pool.isEmpty else { return self }
        var next = self
        var index = 0
        for f in next.fridays.indices {
            let friday = next.fridays[f]
            guard friday.date >= today, friday.exerciseId == nil,
                  friday.title.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let exercise = pool[index % pool.count]
            next.fridays[f].exerciseId = exercise.id
            next.fridays[f].title = exercise.title
            index += 1
        }
        return next
    }
}

/// One exercise across a month's Friday notes: how often, how much the feeling eased, how it fitted.
struct ToolStat: Equatable, Sendable, Identifiable {
    var title: String
    var times: Int
    /// The average of before minus after, when at least one note has both.
    var averageDrop: Double?
    var fits: [NoteFit: Int]

    var id: String { title }
}

extension LookBack {
    /// Each exercise of the month's Friday notes, in the order first used.
    static func tools(_ notes: [Note]) -> [ToolStat] {
        var order: [String] = []
        var stats: [String: (times: Int, drops: [Int], fits: [NoteFit: Int])] = [:]
        let fridays = notes
            .filter { $0.kind == .friday }
            .sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
        for note in fridays {
            guard let key = note.title ?? note.exerciseId, !key.isEmpty else { continue }
            if stats[key] == nil { order.append(key) }
            var stat = stats[key] ?? (times: 0, drops: [Int](), fits: [NoteFit: Int]())
            stat.times += 1
            if let before = note.before, let after = note.after { stat.drops.append(before - after) }
            if let fit = note.fit { stat.fits[fit, default: 0] += 1 }
            stats[key] = stat
        }
        return order.compactMap { key in
            guard let stat = stats[key] else { return nil }
            let average = stat.drops.isEmpty ? nil : Double(stat.drops.reduce(0, +)) / Double(stat.drops.count)
            return ToolStat(title: key, times: stat.times, averageDrop: average, fits: stat.fits)
        }
    }

    /// What helped most: the feeling eased on average, biggest first, at most three.
    static func helped(_ notes: [Note]) -> [ToolStat] {
        Array(
            tools(notes)
                .filter { ($0.averageDrop ?? 0) > 0 }
                .sorted { ($0.averageDrop ?? 0) > ($1.averageDrop ?? 0) }
                .prefix(3)
        )
    }

    /// What did not fit at least once.
    static func poorFit(_ notes: [Note]) -> [ToolStat] {
        tools(notes).filter { ($0.fits[.no] ?? 0) > 0 }
    }
}
