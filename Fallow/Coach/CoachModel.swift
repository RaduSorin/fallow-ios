import Foundation

/// Claude in Fallow: the conversation, the "What Claude knows about me" note and the settings.
/// All of it stays in the encrypted vault. Each message goes to Claude with only what the person
/// allowed (the context level); the server keeps nothing.
struct CoachState: Codable, Equatable, Sendable {
    /// What Claude gets besides the conversation.
    enum Level: String, Codable, CaseIterable, Sendable {
        /// Only the conversation.
        case chat
        /// The month's intention and its sign (default).
        case intention
        /// The intention and the month's numbers (Fridays done, what helped).
        case month
    }

    struct Message: Codable, Equatable, Sendable, Identifiable {
        enum Role: String, Codable, Sendable { case user, assistant }
        var id: String = UUID().uuidString
        var role: Role
        var text: String
        var at: Date = .now
    }

    /// An earlier conversation, kept on the phone until the person deletes it.
    struct Conversation: Codable, Equatable, Sendable, Identifiable {
        var id: String = UUID().uuidString
        var messages: [Message]

        var started: Date { messages.first?.at ?? .distantPast }
        var lastAt: Date { messages.last?.at ?? started }
        /// The first thing the person wrote, as the conversation's name.
        var title: String {
            let first = messages.first { $0.role == .user }?.text ?? messages.first?.text ?? ""
            return first.split(whereSeparator: \.isNewline).first.map(String.init) ?? first
        }
    }

    /// The person said yes to what is sent, on the first visit.
    var consent = false
    var level: Level = .intention
    var note = ""
    /// The conversation in progress.
    var messages: [Message] = []
    /// Earlier conversations, newest first.
    var past: [Conversation] = []
    /// What was being written to Claude when Fallow locked. It comes back after Face ID.
    var draft: String?

    /// Messages kept on the phone, and how many recent ones go with each message.
    static let keep = 300
    static let send = 24
    static let maxNote = 6000
    static let keepPast = 100

    mutating func append(_ message: Message) {
        messages.append(message)
        if messages.count > Self.keep { messages.removeFirst(messages.count - Self.keep) }
    }

    /// Puts the conversation in progress with the earlier ones and starts an empty one.
    mutating func startNew() {
        guard !messages.isEmpty else { return }
        past.insert(Conversation(messages: messages), at: 0)
        if past.count > Self.keepPast { past.removeLast(past.count - Self.keepPast) }
        messages = []
    }

    /// Continues an earlier conversation; the one in progress joins the earlier ones.
    mutating func open(_ id: Conversation.ID) {
        guard let index = past.firstIndex(where: { $0.id == id }) else { return }
        let chosen = past.remove(at: index)
        startNew()
        messages = chosen.messages
    }

    mutating func deletePast(_ id: Conversation.ID) {
        past.removeAll { $0.id == id }
    }
}

extension CoachState {
    enum CodingKeys: String, CodingKey { case consent, level, note, messages, past, draft }

    /// Vaults written before the conversation list have no `past`.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        consent = try c.decodeIfPresent(Bool.self, forKey: .consent) ?? false
        level = try c.decodeIfPresent(Level.self, forKey: .level) ?? .intention
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        messages = try c.decodeIfPresent([Message].self, forKey: .messages) ?? []
        past = try c.decodeIfPresent([Conversation].self, forKey: .past) ?? []
        draft = try c.decodeIfPresent(String.self, forKey: .draft)
    }
}

extension VaultContents {
    /// What Claude may know about this month, for the chosen level. Never the journal's text.
    func coachContext(_ level: CoachState.Level, english: Bool, today: Date = .now, calendar: Calendar = .current) -> String {
        guard level != .chat else { return "" }
        let month = MonthID(today, calendar: calendar)
        let plan = plan(for: month)
        var lines: [String] = []
        if let plan, !plan.intention.trimmingCharacters(in: .whitespaces).isEmpty {
            let sign = (plan.success ?? "").isEmpty ? "" : (english ? " (the sign: \(plan.success!))" : " (semnul: \(plan.success!))")
            lines.append(english ? "Intention for \(month.nameWithYear): \(plan.intention)\(sign)" : "Intenția pentru \(month.nameWithYear): \(plan.intention)\(sign)")
        } else {
            lines.append(english ? "No intention chosen yet for \(month.nameWithYear)." : "Intenția pentru \(month.nameWithYear) nu e aleasă încă.")
        }
        if level == .month {
            let summary = MonthSummary(plan: plan, notes: notes(in: month))
            lines.append(english
                ? "Fridays with the exercise done: \(summary.fridaysDone) of \(summary.fridays)."
                : "Vineri cu exercițiul făcut: \(summary.fridaysDone) din \(summary.fridays).")
            // Only counts: never the times, never what was written.
            let pauses = pausesThisWeek(now: today, calendar: calendar)
            if !pauses.isEmpty {
                let better = pauses.filter { ($0.feeling?.rawValue ?? 0) > 0 }.count
                lines.append(english
                    ? "\"Two minutes\" breathing pauses in the last 7 days: \(pauses.count) (felt better after \(better))."
                    : "Pauze „Două minute” în ultimele 7 zile: \(pauses.count) (mai bine după \(better)).")
            }
            let felt = moodDays(in: month, now: today, calendar: calendar).compactMap { $0.mood }
            if !felt.isEmpty {
                let good = felt.filter { $0 == .good }.count, hard = felt.filter { $0 == .hard }.count
                lines.append(english
                    ? "Days this month: good \(good), so-so \(felt.count - good - hard), hard \(hard)."
                    : "Zilele lunii: bune \(good), așa și așa \(felt.count - good - hard), grele \(hard).")
            }
            if let nights = nightsInTime(in: month, now: today, calendar: calendar), nights.known > 0,
               let before = sleepRhythm?.sleepBefore {
                lines.append(english
                    ? "Nights asleep before \(SleepNight.clock(before)) this month: \(nights.inTime) of \(nights.known)."
                    : "Nopți cu somn început înainte de \(SleepNight.clock(before)) luna aceasta: \(nights.inTime) din \(nights.known).")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// For the herbarium's "I asked": a message to Claude written after it started.
    var askedClaude: Bool {
        guard let since = herbarium?.since else { return false }
        guard let coach else { return false }
        return (coach.messages + coach.past.flatMap(\.messages)).contains { $0.role == .user && $0.at >= since }
    }
}
