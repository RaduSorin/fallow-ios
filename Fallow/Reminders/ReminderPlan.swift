import Foundation

/// One reminder Fallow wants on the phone. Texts never include anything the person wrote,
/// because notifications show on the lock screen.
struct PlannedReminder: Equatable, Sendable {
    enum Kind: String, Sendable {
        /// `freeFriday`: a planned month's Friday left free (no exercise, no theme).
        /// `gift`: a series' gift day. `promise`: a month whose promise to yourself is not kept yet.
        /// `yearly`: the day of a gift that comes every year; `yearlyAhead`: a few days before it.
        case morning, evening, friday, freeFriday, worry, reflection, gift, promise, yearly, yearlyAhead
    }

    var id: String
    var kind: Kind
    var components: DateComponents
    var repeats: Bool
}

/// Works out the reminders from the settings and the month plans. Pure, so it can be tested.
enum ReminderPlan {
    static let fridayMinutes = 20 * 60
    static let mondayMinutes = 8 * 60 + 30
    /// The month's reflection: the evening of the first Monday, so it does not arrive together
    /// with the worry list at 8:30.
    static let reflectionMinutes = 20 * 60
    /// Promises to yourself: the first Saturday of the month, in the morning.
    static let promiseMinutes = 10 * 60
    /// At most this many series reminders wait at once (iOS keeps 64 of all kinds).
    static let giftReminderLimit = 14

    static func reminders(for contents: VaultContents, now: Date, calendar: Calendar = .current) -> [PlannedReminder] {
        let settings = contents.settings
        var out: [PlannedReminder] = []

        if let minutes = settings.morningReminder {
            out.append(.init(id: "morning", kind: .morning, components: time(minutes), repeats: true))
        }
        if let minutes = settings.eveningReminder {
            out.append(.init(id: "evening", kind: .evening, components: time(minutes), repeats: true))
        }
        if settings.worryReminder {
            var monday = time(mondayMinutes)
            monday.weekday = 2
            out.append(.init(id: "worry", kind: .worry, components: monday, repeats: true))
        }

        let thisMonth = MonthID(now, calendar: calendar)
        let todayKey = DayKey.string(now, calendar: calendar)
        let nowMinutes = VaultSettings.minutes(from: now, calendar: calendar)

        if settings.fridayReminder {
            // Planned Fridays of this month and the next one that are still ahead.
            for month in [thisMonth, thisMonth.next] {
                for friday in contents.plan(for: month)?.fridays ?? [] {
                    guard friday.date > todayKey || (friday.date == todayKey && nowMinutes < fridayMinutes),
                          let parts = dayParts(friday.date) else { continue }
                    var components = parts
                    components.hour = fridayMinutes / 60
                    components.minute = fridayMinutes % 60
                    let free = friday.exerciseId == nil && friday.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    out.append(.init(id: "friday-\(friday.date)", kind: free ? .freeFriday : .friday, components: components, repeats: false))
                }
            }
        }

        if settings.reflectionReminder {
            // The first Monday of the next three months (and this one, if still ahead).
            for month in [thisMonth, thisMonth.next, thisMonth.next.next] {
                guard let monday = firstMonday(of: month, calendar: calendar) else { continue }
                let key = DayKey.string(monday, calendar: calendar)
                guard key > todayKey || (key == todayKey && nowMinutes < reflectionMinutes),
                      var components = dayParts(key) else { continue }
                components.hour = reflectionMinutes / 60
                components.minute = reflectionMinutes % 60
                out.append(.init(id: "reflection-\(month)", kind: .reflection, components: components, repeats: false))
            }
        }
        // A series' gift days still ahead, the nearest first.
        var gifts: [(day: String, reminder: PlannedReminder)] = []
        for series in contents.needs?.series ?? [] {
            guard let minutes = series.reminder else { continue }
            for day in series.days(calendar: calendar) {
                guard day > todayKey || (day == todayKey && nowMinutes < minutes), var components = dayParts(day) else { continue }
                components.hour = minutes / 60
                components.minute = minutes % 60
                gifts.append((day, .init(id: "gift-\(series.id)-\(day)", kind: .gift, components: components, repeats: false)))
            }
        }
        out += gifts.sorted { $0.day < $1.day }.prefix(giftReminderLimit).map { $0.reminder }

        if settings.promiseReminder, let promises = contents.needs?.promises, !promises.isEmpty {
            for month in [thisMonth, thisMonth.next, thisMonth.next.next] {
                let open = promises.filter { $0.covers(month) && $0.kept[month.description] == nil }
                guard !open.isEmpty, let saturday = firstWeekday(7, of: month, calendar: calendar) else { continue }
                let key = DayKey.string(saturday, calendar: calendar)
                guard key > todayKey || (key == todayKey && nowMinutes < promiseMinutes),
                      var components = dayParts(key) else { continue }
                components.hour = promiseMinutes / 60
                components.minute = promiseMinutes % 60
                out.append(.init(id: "promise-\(month)", kind: .promise, components: components, repeats: false))
            }
        }

        // Gifts that come every year: on the day, and the chosen days before, while not given yet.
        for gift in contents.needs?.yearly ?? [] {
            guard let minutes = gift.reminder else { continue }
            for year in [thisMonth.year, thisMonth.year + 1] {
                guard !gift.wasKept(in: year), let key = gift.dayKey(in: year, calendar: calendar),
                      let date = gift.date(in: year, calendar: calendar) else { continue }
                var days: [(id: String, kind: PlannedReminder.Kind, key: String)] = [("yearly-\(gift.id)-\(year)", .yearly, key)]
                if gift.ahead > 0, let before = calendar.date(byAdding: .day, value: -gift.ahead, to: date) {
                    days.append(("yearly-ahead-\(gift.id)-\(year)", .yearlyAhead, DayKey.string(before, calendar: calendar)))
                }
                for day in days {
                    guard day.key > todayKey || (day.key == todayKey && nowMinutes < minutes),
                          var components = dayParts(day.key) else { continue }
                    components.hour = minutes / 60
                    components.minute = minutes % 60
                    out.append(.init(id: day.id, kind: day.kind, components: components, repeats: false))
                }
            }
        }
        return out
    }

    /// The first day of a month that falls on a weekday (1 Sunday … 7 Saturday).
    static func firstWeekday(_ weekday: Int, of month: MonthID, calendar: Calendar = .current) -> Date? {
        let start = month.firstDay(calendar: calendar)
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            if calendar.component(.weekday, from: day) == weekday { return day }
        }
        return nil
    }

    static func firstMonday(of month: MonthID, calendar: Calendar = .current) -> Date? {
        let start = month.firstDay(calendar: calendar)
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            if calendar.component(.weekday, from: day) == 2 { return day }
        }
        return nil
    }

    private static func time(_ minutes: Int) -> DateComponents {
        DateComponents(hour: minutes / 60, minute: minutes % 60)
    }

    private static func dayParts(_ key: String) -> DateComponents? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return DateComponents(year: parts[0], month: parts[1], day: parts[2])
    }
}
