import Foundation

/// How "Two minutes" went, in one tap. No score and no streak.
enum PauseFeeling: Int, Codable, CaseIterable, Sendable, Identifiable {
    case stillHard = 0
    case littleBetter = 1
    case calmer = 2

    var id: Int { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .stillHard: "Still hard"
        case .littleBetter: "A little better"
        case .calmer: "Calmer"
        }
    }

    /// The drawn face's mouth (one colour, see PauseFace).
    var mouth: PauseMouth {
        switch self {
        case .stillHard: .down
        case .littleBetter: .flat
        case .calmer: .up
        }
    }
}

enum PauseMouth: Sendable {
    case down, flat, up
}

/// One "Two minutes": when it was and how it went. What set it off, if written, is a note.
struct PauseLog: Codable, Equatable, Sendable, Identifiable {
    var id: String = UUID().uuidString
    /// "2026-12-02"
    var day: String
    var at: Date
    var feeling: PauseFeeling?
}

extension VaultContents {
    /// Saves a pause. A line about what set it off goes to the journal as a note of that day.
    mutating func addPause(feeling: PauseFeeling?, trigger: String?, day: String, at date: Date = .now) {
        pauses.append(PauseLog(day: day, at: date, feeling: feeling))
        if pauses.count > 2000 { pauses.removeFirst(pauses.count - 2000) }
        let text = (trigger ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let when = DayKey.date(day) else { return }
        save(Note(date: day, month: MonthID(when), kind: .free, title: String(localized: "Two minutes"), text: text, createdAt: date))
    }

    /// Pauses in the last seven days, today included.
    func pausesThisWeek(now: Date = .now, calendar: Calendar = .current) -> [PauseLog] {
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) else { return [] }
        let first = DayKey.string(start, calendar: calendar)
        return pauses.filter { $0.day >= first }
    }
}
