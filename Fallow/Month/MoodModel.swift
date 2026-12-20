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

    /// The face for a score: 1–3 good, 4–7 so-so, 8–10 hard.
    init(score: Int) {
        switch score {
        case ...3: self = .good
        case 4...7: self = .soSo
        default: self = .hard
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

    /// How hard the day was, 1 (very easy) to 10 (impossibly hard), when one was given.
    func score(on day: String) -> Int? {
        dayScores[day]
    }

    /// Taps the same mood again to take it off. A score that no longer fits the face goes.
    mutating func setMood(_ mood: DayMood, on day: String) {
        chooseMood(moods[day] == mood.rawValue ? nil : mood, on: day)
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

/// What Fallow knows about its link with Apple Health's moods: the days whose mood came from
/// another app (shown, never changed here) and what Fallow itself last wrote there.
struct MoodHealthState: Codable, Equatable, Sendable {
    /// Days filled from Health, written by another app (the Health app, the watch).
    var fromHealth: Set<String> = []
    /// Day to the valence Fallow last wrote to Health for it.
    var written: [String: Double] = [:]
}

extension VaultContents {
    /// Whether the day's mood came from another app in Apple Health (then it only shows here).
    func moodIsFromHealth(_ day: String) -> Bool {
        moodHealth?.fromHealth.contains(day) ?? false
    }

    /// Sets the day's mood exactly (nil takes it off in Fallow only). The day is Fallow's own
    /// from now on, so it is the one sent to Health.
    mutating func chooseMood(_ mood: DayMood?, on day: String) {
        moods[day] = mood?.rawValue
        if let score = dayScores[day], mood.map({ DayMood(score: score) != $0 }) ?? true { dayScores[day] = nil }
        moodHealth?.fromHealth.remove(day)
    }

    /// Gives the day a score from 1 to 10; the face follows it. The same score again takes it off
    /// (the face stays).
    mutating func chooseScore(_ score: Int, on day: String) {
        let score = min(10, max(1, score))
        if dayScores[day] == score {
            dayScores[day] = nil
        } else {
            dayScores[day] = score
            moods[day] = DayMood(score: score).rawValue
        }
        moodHealth?.fromHealth.remove(day)
    }

    /// What goes to Health for the day: its score when there is one, else its face.
    func moodValence(on day: String) -> Double? {
        if let score = dayScores[day] { return MoodScale.valence(score: score) }
        return mood(on: day).map(MoodScale.valence(mood:))
    }

    /// Brings in the moods other apps logged in Health (day to Health's valence, -1 to 1). A day
    /// with nothing in Fallow takes Health's mood; a day that came from Health follows it when it
    /// changes there; a day set in Fallow stays. True when something changed.
    @discardableResult
    mutating func syncMoods(fromHealth others: [String: Double]) -> Bool {
        let before = (moods, dayScores, moodHealth)
        var state = moodHealth ?? MoodHealthState()
        for (day, valence) in others {
            let score = MoodScale.score(valence: valence)
            let mood = DayMood(score: score)
            if moods[day] == nil || state.fromHealth.contains(day) {
                moods[day] = mood.rawValue
                dayScores[day] = score
                state.fromHealth.insert(day)
            } else if state.written[day] == nil, dayScores[day] == nil, moods[day] == mood.rawValue {
                // Filled from Health before Fallow kept track: it is Health's, not a copy to send.
                dayScores[day] = score
                state.fromHealth.insert(day)
            }
        }
        moodHealth = state
        return before.0 != moods || before.1 != dayScores || before.2 != moodHealth
    }

    /// Fallow's own days whose mood is not in Health yet, or not as it is now (day to valence).
    var moodsToWrite: [String: Double] {
        var result: [String: Double] = [:]
        for day in moods.keys where !moodIsFromHealth(day) {
            if let valence = moodValence(on: day), moodHealth?.written[day] != valence { result[day] = valence }
        }
        return result
    }

    mutating func markWritten(_ valence: Double, on day: String) {
        var state = moodHealth ?? MoodHealthState()
        state.written[day] = valence
        moodHealth = state
    }

    /// The years with at least one mood, and this year, newest last.
    func moodYears(now: Date = .now, calendar: Calendar = .current) -> [Int] {
        let current = calendar.component(.year, from: now)
        let years = Set(moods.keys.compactMap { Int($0.prefix(4)) } + [current])
        return years.filter { $0 <= current }.sorted()
    }
}

/// Fallow's scales on Health's State of Mind valence (-1 very unpleasant to 1 very pleasant).
/// The score runs the other way: 1 is very easy, 10 impossibly hard.
enum MoodScale {
    static func valence(score: Int) -> Double {
        1 - 2 * Double(min(10, max(1, score)) - 1) / 9
    }

    static func score(valence: Double) -> Int {
        let raw = 1 + (1 - min(1, max(-1, valence))) * 4.5
        return min(10, max(1, Int(raw.rounded())))
    }

    /// A face alone: good, so-so and hard as before.
    static func valence(mood: DayMood) -> Double {
        switch mood {
        case .hard: -0.6
        case .soSo: 0
        case .good: 0.6
        }
    }
}
