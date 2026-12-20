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

    /// The face for one of Health's seven steps: the two unpleasant ones are hard, the two
    /// pleasant ones good, the three in the middle so-so.
    init(level: Int) {
        switch level {
        case ...2: self = .hard
        case 3...5: self = .soSo
        default: self = .good
        }
    }

    /// The step a face alone stands for: unpleasant, neutral or pleasant.
    var level: Int {
        switch self {
        case .hard: 2
        case .soSo: 4
        case .good: 6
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

    /// The day's step on Health's scale, 1 (very unpleasant) to 7 (very pleasant), when one was chosen.
    func level(on day: String) -> Int? {
        dayLevels[day]
    }

    /// Taps the same mood again to take it off. A step that no longer fits the face goes.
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
        if let level = dayLevels[day], mood.map({ DayMood(level: level) != $0 }) ?? true { dayLevels[day] = nil }
        moodHealth?.fromHealth.remove(day)
    }

    /// Gives the day one of Health's seven steps; the face follows it. The same step again takes
    /// it off (the face stays).
    mutating func chooseLevel(_ level: Int, on day: String) {
        let level = min(7, max(1, level))
        if dayLevels[day] == level {
            dayLevels[day] = nil
        } else {
            dayLevels[day] = level
            moods[day] = DayMood(level: level).rawValue
        }
        moodHealth?.fromHealth.remove(day)
    }

    /// What goes to Health for the day: its step when there is one, else its face.
    func moodValence(on day: String) -> Double? {
        if let level = dayLevels[day] { return MoodScale.valence(level: level) }
        return mood(on: day).map(MoodScale.valence(mood:))
    }

    /// Brings in the moods other apps logged in Health (day to Health's valence, -1 to 1). A day
    /// with nothing in Fallow takes Health's mood; a day that came from Health follows it when it
    /// changes there; a day set in Fallow stays. True when something changed.
    @discardableResult
    mutating func syncMoods(fromHealth others: [String: Double]) -> Bool {
        let before = (moods, dayLevels, moodHealth)
        var state = moodHealth ?? MoodHealthState()
        for (day, valence) in others {
            let level = MoodScale.level(valence: valence)
            let mood = DayMood(level: level)
            if moods[day] == nil || state.fromHealth.contains(day) {
                moods[day] = mood.rawValue
                dayLevels[day] = level
                state.fromHealth.insert(day)
            } else if state.written[day] == nil, dayLevels[day] == nil, moods[day] == mood.rawValue {
                // Filled from Health before Fallow kept track: it is Health's, not a copy to send.
                dayLevels[day] = level
                state.fromHealth.insert(day)
            }
        }
        moodHealth = state
        return before.0 != moods || before.1 != dayLevels || before.2 != moodHealth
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

/// Health's State of Mind valence (-1 very unpleasant to 1 very pleasant) in the seven steps
/// the Health app shows. A step is sent as the middle of its band, so Health shows the same step.
enum MoodScale {
    static let steps = 7

    static func valence(level: Int) -> Double {
        -1 + 2 * (Double(min(steps, max(1, level))) - 0.5) / Double(steps)
    }

    static func level(valence: Double) -> Int {
        let band = Int(((min(1, max(-1, valence)) + 1) * Double(steps) / 2).rounded(.down))
        return min(steps, max(1, band + 1))
    }

    /// A face alone: unpleasant, neutral or pleasant.
    static func valence(mood: DayMood) -> Double {
        valence(level: mood.level)
    }

    /// Health's own words for the steps, unpleasant first.
    static func label(level: Int) -> LocalizedStringResource {
        switch level {
        case ...1: "Very unpleasant"
        case 2: "Unpleasant"
        case 3: "Slightly unpleasant"
        case 4: "Neutral"
        case 5: "Slightly pleasant"
        case 6: "Pleasant"
        default: "Very pleasant"
        }
    }
}
