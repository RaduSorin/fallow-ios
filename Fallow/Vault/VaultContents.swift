import Foundation

/// Everything private that Fallow keeps. Stored only as one encrypted file.
/// Fields added in later versions decode as empty from older files.
struct VaultContents: Codable, Equatable, Sendable {
    var version = 1
    var createdAt: Date
    var settings: VaultSettings
    var months: [MonthPlan] = []
    var notes: [Note] = []
    var rhythms: [Rhythm] = []
    /// Day ("2026-11-13") to the ids of the rhythms kept that day.
    var rhythmLog: [String: [String]] = [:]
    var exercises: [Exercise] = []
    /// The herbarium (nil until it starts, on the first save or unlock).
    var herbarium: HerbBook?
    /// Claude: the conversation, the note and the settings (nil until first used).
    var coach: CoachState?
    /// The private half of the inbox key (X25519). Widgets and Siri seal entries with the public half.
    var inboxKey: Data?
    /// The key that seals photo files (256-bit), made with the first photo.
    var photoKey: Data?
    /// A note that was being written when Fallow locked. It opens again after Face ID.
    var draft: Note?
    /// "Two minutes" of breathing, and how each went.
    var pauses: [PauseLog] = []
    /// Night (the evening's day, "2026-12-01") to when sleep began, in minutes after that
    /// evening's midnight (past midnight goes over 1440). Read from Apple Health.
    var sleepLog: [String: Int] = [:]
    /// The letter Claude wrote about a year, by year ("2026").
    var yearLetters: [String: String] = [:]
    /// Day to how it felt, in one tap: 0 hard, 1 so-so, 2 good.
    var moods: [String: Int] = [:]
    /// Claude's Sunday letter about the week, by that Sunday ("2026-12-06").
    var weekLetters: [String: String] = [:]
    /// The weekly letters already opened from their envelope, by Sunday.
    var openedLetters: [String] = []
    /// Needs, gifts to yourself, series, promises and the box for a hard day (nil until first used).
    var needs: NeedsBook?
    /// The anger wheel's slices, in order. Nil: the starter ones in the app's language.
    /// Mirrored to the widget snapshot, because the wheel opens without Face ID and on the watch.
    var wheel: [String]?
    /// The link with Apple Health's moods: days that came from there, and what Fallow wrote.
    var moodHealth: MoodHealthState?
    /// Day to its step on Health's scale, 1 (very unpleasant) to 7 (very pleasant), when one was chosen.
    var dayLevels: [String: Int] = [:]

    init(createdAt: Date, settings: VaultSettings) {
        self.createdAt = createdAt
        self.settings = settings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        settings = try c.decodeIfPresent(VaultSettings.self, forKey: .settings) ?? VaultSettings()
        months = try c.decodeIfPresent([MonthPlan].self, forKey: .months) ?? []
        notes = try c.decodeIfPresent([Note].self, forKey: .notes) ?? []
        rhythms = try c.decodeIfPresent([Rhythm].self, forKey: .rhythms) ?? []
        rhythmLog = try c.decodeIfPresent([String: [String]].self, forKey: .rhythmLog) ?? [:]
        exercises = try c.decodeIfPresent([Exercise].self, forKey: .exercises) ?? []
        herbarium = try c.decodeIfPresent(HerbBook.self, forKey: .herbarium)
        coach = try c.decodeIfPresent(CoachState.self, forKey: .coach)
        inboxKey = try c.decodeIfPresent(Data.self, forKey: .inboxKey)
        photoKey = try c.decodeIfPresent(Data.self, forKey: .photoKey)
        draft = try c.decodeIfPresent(Note.self, forKey: .draft)
        pauses = try c.decodeIfPresent([PauseLog].self, forKey: .pauses) ?? []
        sleepLog = try c.decodeIfPresent([String: Int].self, forKey: .sleepLog) ?? [:]
        yearLetters = try c.decodeIfPresent([String: String].self, forKey: .yearLetters) ?? [:]
        moods = try c.decodeIfPresent([String: Int].self, forKey: .moods) ?? [:]
        weekLetters = try c.decodeIfPresent([String: String].self, forKey: .weekLetters) ?? [:]
        openedLetters = try c.decodeIfPresent([String].self, forKey: .openedLetters) ?? []
        needs = try c.decodeIfPresent(NeedsBook.self, forKey: .needs)
        wheel = try c.decodeIfPresent([String].self, forKey: .wheel)
        moodHealth = try c.decodeIfPresent(MoodHealthState.self, forKey: .moodHealth)
        dayLevels = try c.decodeIfPresent([String: Int].self, forKey: .dayLevels) ?? [:]
    }

    func plan(for month: MonthID) -> MonthPlan? {
        months.first { $0.id == month }
    }

    mutating func save(_ plan: MonthPlan) {
        if let index = months.firstIndex(where: { $0.id == plan.id }) {
            months[index] = plan
        } else {
            months.append(plan)
            months.sort { $0.id < $1.id }
        }
    }

    func notes(in month: MonthID) -> [Note] {
        notes.filter { $0.month == month }.sorted { $0.date > $1.date }
    }

    func reflection(for month: MonthID) -> Note? {
        notes.first { $0.month == month && $0.kind == .reflection }
    }

    mutating func save(_ note: Note) {
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            notes[index] = note
        } else {
            notes.append(note)
        }
    }
}

struct VaultSettings: Codable, Equatable, Sendable {
    /// Minutes after midnight, or nil when that reminder is off.
    var morningReminder: Int? = 8 * 60 + 30
    var eveningReminder: Int? = 21 * 60
    /// Encrypted copy in the person's own iCloud. On by default.
    var iCloudBackup = true
    /// Friday 20:00 on planned Fridays.
    var fridayReminder = true
    /// Monday 8:30, the weekly worry list.
    var worryReminder = true
    /// First Monday of the month, 20:00, the monthly reflection.
    var reflectionReminder = true
    /// Show the month's intention on widgets (kept unencrypted outside the vault). Off by default.
    var widgetIntention = false
    /// Show rhythm titles on widgets and tick them there (titles kept unencrypted). Off by default.
    var widgetRhythms = false
    /// Save each guided exercise's length to Apple Health as mindful minutes. Off by default.
    var healthMindful = false
    /// Send the exercise's step text to the Apple Watch while it runs. Off by default.
    var watchExerciseSteps = false
    /// Read sleep times from Apple Health to tick a sleep rhythm. Off until a rhythm asks for it.
    var healthSleep = false
    /// The first Saturday of a month, 10:00, while a promise to yourself is not kept that month.
    var promiseReminder = true
    /// Cards once taken off Today. No longer used (Today now picks its tiles by itself); kept so
    /// older vaults decode and nothing is lost.
    var todayHidden: [String] = []
    /// Write how the day felt to Apple Health (State of Mind) and read the days logged there.
    /// Off until the person turns it on from Today or Me.
    var healthMood = false
    /// The weekly letter is written by itself on Sunday morning, without asking each time.
    /// Turned on the first time the person asks for one and agrees.
    var letterByItself = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        morningReminder = try c.decodeIfPresent(Int.self, forKey: .morningReminder)
        eveningReminder = try c.decodeIfPresent(Int.self, forKey: .eveningReminder)
        iCloudBackup = try c.decodeIfPresent(Bool.self, forKey: .iCloudBackup) ?? true
        fridayReminder = try c.decodeIfPresent(Bool.self, forKey: .fridayReminder) ?? true
        worryReminder = try c.decodeIfPresent(Bool.self, forKey: .worryReminder) ?? true
        reflectionReminder = try c.decodeIfPresent(Bool.self, forKey: .reflectionReminder) ?? true
        widgetIntention = try c.decodeIfPresent(Bool.self, forKey: .widgetIntention) ?? false
        widgetRhythms = try c.decodeIfPresent(Bool.self, forKey: .widgetRhythms) ?? false
        healthMindful = try c.decodeIfPresent(Bool.self, forKey: .healthMindful) ?? false
        watchExerciseSteps = try c.decodeIfPresent(Bool.self, forKey: .watchExerciseSteps) ?? false
        healthSleep = try c.decodeIfPresent(Bool.self, forKey: .healthSleep) ?? false
        promiseReminder = try c.decodeIfPresent(Bool.self, forKey: .promiseReminder) ?? true
        todayHidden = try c.decodeIfPresent([String].self, forKey: .todayHidden) ?? []
        healthMood = try c.decodeIfPresent(Bool.self, forKey: .healthMood) ?? false
        letterByItself = try c.decodeIfPresent(Bool.self, forKey: .letterByItself) ?? false
    }

    static func minutes(from date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    static func date(fromMinutes minutes: Int, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .minute, value: minutes, to: start) ?? start
    }
}
