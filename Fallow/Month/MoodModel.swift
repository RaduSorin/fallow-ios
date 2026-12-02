import Foundation

/// How a day feels, in one tap. Three steps only, no score to chase.
enum DayMood: Int, Codable, CaseIterable, Sendable, Identifiable {
    case hard = 0
    case soSo = 1
    case good = 2

    var id: Int { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .hard: "Hard"
        case .soSo: "So-so"
        case .good: "Good"
        }
    }

    var mouth: PauseMouth {
        switch self {
        case .hard: .down
        case .soSo: .flat
        case .good: .up
        }
    }
}

extension VaultContents {
    func mood(on day: String) -> DayMood? {
        moods[day].flatMap(DayMood.init(rawValue:))
    }

    /// Taps the same mood again to take it off.
    mutating func setMood(_ mood: DayMood, on day: String) {
        moods[day] = moods[day] == mood.rawValue ? nil : mood.rawValue
    }

    /// The month's days up to today, oldest first, with their mood if one was tapped.
    func moodDays(in month: MonthID, now: Date = .now, calendar: Calendar = .current) -> [(day: String, mood: DayMood?)] {
        let start = month.firstDay(calendar: calendar)
        guard let range = calendar.range(of: .day, in: .month, for: start) else { return [] }
        let today = DayKey.string(now, calendar: calendar)
        return range.compactMap { day -> (day: String, mood: DayMood?)? in
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: start) else { return nil }
            let key = DayKey.string(date, calendar: calendar)
            guard key <= today else { return nil }
            return (key, mood(on: key))
        }
    }

    /// Notes written on this day a month ago and a year ago (reflections left out).
    func onThisDay(_ now: Date = .now, calendar: Calendar = .current) -> [(when: OnThisDay, notes: [Note])] {
        OnThisDay.allCases.compactMap { when in
            guard let date = calendar.date(byAdding: when.component, value: -1, to: now) else { return nil }
            let found = notes(on: DayKey.string(date, calendar: calendar))
            return found.isEmpty ? nil : (when, found)
        }
    }
}

enum OnThisDay: CaseIterable, Sendable {
    case monthAgo, yearAgo

    var component: Calendar.Component {
        switch self {
        case .monthAgo: .month
        case .yearAgo: .year
        }
    }

    var label: LocalizedStringResource {
        switch self {
        case .monthAgo: "A month ago"
        case .yearAgo: "A year ago"
        }
    }
}

extension VaultContents {
    /// The Sunday letter's facts: what the person lets Claude see (the level), plus this week's
    /// counts. Never notes or times.
    func weekDigest(level: CoachState.Level, english: Bool, now: Date = .now, calendar: Calendar = .current) -> String {
        var lines: [String] = []
        let context = coachContext(level, english: english, today: now, calendar: calendar)
        if !context.isEmpty { lines.append(context) }
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: now) }.map { DayKey.string($0, calendar: calendar) }
        let week = Set(days)
        if !rhythms.isEmpty {
            let ids = Set(rhythms.map(\.id))
            let kept = days.reduce(0) { total, day in total + rhythmsDone(on: day).intersection(ids).count }
            lines.append("Rhythms kept this week: \(kept) of \(rhythms.count * 7) possible ticks (\(rhythms.count) rhythms).")
        }
        let fridayNotes = notes.filter { $0.kind == .friday && week.contains($0.date) }
        lines.append("Friday exercise done this week: \(fridayNotes.isEmpty ? "no" : "yes")")
        let moodsThisWeek = days.compactMap { mood(on: $0) }
        if !moodsThisWeek.isEmpty {
            lines.append("Days this week: good \(moodsThisWeek.filter { $0 == .good }.count), so-so \(moodsThisWeek.filter { $0 == .soSo }.count), hard \(moodsThisWeek.filter { $0 == .hard }.count).")
        }
        let weekPauses = pauses.filter { week.contains($0.day) }
        if !weekPauses.isEmpty { lines.append("Two-minute breathing pauses this week: \(weekPauses.count).") }
        if let before = sleepRhythm?.sleepBefore {
            let nights = days.compactMap { sleepLog[$0] }
            if !nights.isEmpty {
                lines.append("Nights asleep before \(SleepNight.clock(before)) this week: \(nights.filter { $0 < SleepNight.limit(before) }.count) of \(nights.count).")
            }
        }
        if let next = plan(for: MonthID(now, calendar: calendar))?.fridays.first(where: { $0.date > DayKey.string(now, calendar: calendar) }) {
            let title = exercise(next.exerciseId)?.title ?? next.title
            if level != .chat, !title.isEmpty { lines.append("Next Friday's exercise: \(title)") }
        }
        return lines.joined(separator: "\n")
    }
}
