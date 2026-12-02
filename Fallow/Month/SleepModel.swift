import Foundation

/// A night read from Apple Health: when sleep began, kept against the evening it started on.
enum SleepNight {
    /// The night a moment of sleep belongs to: before noon counts for the evening before.
    static func key(for start: Date, calendar: Calendar = .current) -> String {
        let shifted = calendar.date(byAdding: .hour, value: -12, to: start) ?? start
        return DayKey.string(shifted, calendar: calendar)
    }

    /// Minutes from that evening's midnight to `start` (00:30 the next day is 1470).
    static func minutes(for start: Date, night: String, calendar: Calendar = .current) -> Int? {
        guard let evening = DayKey.date(night, calendar: calendar) else { return nil }
        return Int(start.timeIntervalSince(calendar.startOfDay(for: evening)) / 60)
    }

    /// The earliest start of sleep for each night, from the starts of every asleep sample.
    static func nights(from starts: [Date], calendar: Calendar = .current) -> [String: Int] {
        var out: [String: Int] = [:]
        for start in starts {
            let night = key(for: start, calendar: calendar)
            guard let minutes = minutes(for: start, night: night, calendar: calendar) else { continue }
            out[night] = min(out[night] ?? .max, minutes)
        }
        return out
    }

    /// The limit as minutes after the evening's midnight: 23:00 is 1380, 00:30 is 1470.
    static func limit(_ sleepBefore: Int) -> Int {
        sleepBefore < 12 * 60 ? sleepBefore + 24 * 60 : sleepBefore
    }

    /// "22:41" for a night's minutes.
    static func clock(_ minutes: Int) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
}

extension VaultContents {
    /// The first rhythm ticked from Health, if any.
    var sleepRhythm: Rhythm? { rhythms.first { $0.sleepBefore != nil } }

    /// Takes in nights read from Health. A night seen for the first time ticks the sleep rhythm
    /// when sleep began in time; a night already known is never ticked again, so a tick the
    /// person took off stays off. Returns whether anything changed.
    @discardableResult
    mutating func applySleep(_ nights: [String: Int]) -> Bool {
        var changed = false
        for (night, minutes) in nights.sorted(by: { $0.key < $1.key }) {
            let known = sleepLog[night]
            if known == minutes { continue }
            sleepLog[night] = minutes
            changed = true
            guard known == nil else { continue }
            for rhythm in rhythms {
                guard let before = rhythm.sleepBefore, minutes < SleepNight.limit(before),
                      !rhythmsDone(on: night).contains(rhythm.id) else { continue }
                toggleRhythm(rhythm.id, on: night)
            }
        }
        // Keep about a year.
        if sleepLog.count > 400 {
            for key in sleepLog.keys.sorted().prefix(sleepLog.count - 400) { sleepLog[key] = nil }
        }
        return changed
    }

    /// The month's nights up to last night, oldest first: nil when Health had nothing.
    func nights(in month: MonthID, now: Date = .now, calendar: Calendar = .current) -> [(day: String, minutes: Int?)] {
        let start = month.firstDay(calendar: calendar)
        guard let range = calendar.range(of: .day, in: .month, for: start) else { return [] }
        let today = DayKey.string(now, calendar: calendar)
        return range.compactMap { day -> (day: String, minutes: Int?)? in
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: start) else { return nil }
            let key = DayKey.string(date, calendar: calendar)
            guard key < today else { return nil }
            return (key, sleepLog[key])
        }
    }

    /// Nights in the month with sleep before the rhythm's time, and nights with data.
    func nightsInTime(in month: MonthID, now: Date = .now, calendar: Calendar = .current) -> (inTime: Int, known: Int)? {
        guard let before = sleepRhythm?.sleepBefore else { return nil }
        let known = nights(in: month, now: now, calendar: calendar).compactMap { $0.minutes }
        return (known.filter { $0 < SleepNight.limit(before) }.count, known.count)
    }
}
