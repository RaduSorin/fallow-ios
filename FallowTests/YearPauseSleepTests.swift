import Foundation
import Testing
@testable import Fallow

struct YearPauseSleepTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // MARK: Two minutes

    @Test func pauseFromTheInboxIsCountedAndItsLineGoesToTheJournal() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.apply(.pause(feeling: 1, text: "Pyjamas again", day: "2026-12-02"))
        c.apply(.pause(feeling: nil, text: nil, day: "2026-12-02"))
        #expect(c.pauses.count == 2)
        #expect(c.pauses.first?.feeling == .littleBetter)
        #expect(c.notes.count == 1)
        #expect(c.notes.first?.text == "Pyjamas again")
        #expect(c.notes.first?.kind == .free)
    }

    @Test func pausesThisWeekLooksBackSevenDays() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.addPause(feeling: .calmer, trigger: nil, day: "2026-11-25")
        c.addPause(feeling: .calmer, trigger: nil, day: "2026-11-26")
        c.addPause(feeling: .stillHard, trigger: nil, day: "2026-12-02")
        let week = c.pausesThisWeek(now: date(2026, 12, 2), calendar: calendar)
        #expect(week.map(\.day) == ["2026-11-26", "2026-12-02"])
    }

    @Test func oldInboxEntriesStillDecode() throws {
        let json = #"{"kind":"note","day":"2026-12-02","createdAt":"2026-12-02T10:00:00Z","text":"Hi"}"#
        let entry = try JSONDecoder.shared.decode(InboxEntry.self, from: Data(json.utf8))
        #expect(entry.feeling == nil && entry.kind == .note)
    }

    // MARK: Sleep

    @Test func sleepAfterMidnightBelongsToTheEveningBefore() {
        let late = date(2026, 12, 2, 0, 30)
        #expect(SleepNight.key(for: late, calendar: calendar) == "2026-12-01")
        #expect(SleepNight.minutes(for: late, night: "2026-12-01", calendar: calendar) == 24 * 60 + 30)
        let early = date(2026, 12, 1, 22, 41)
        let nights = SleepNight.nights(from: [late, early], calendar: calendar)
        #expect(nights == ["2026-12-01": 22 * 60 + 41])
        #expect(SleepNight.clock(22 * 60 + 41) == "22:41")
        #expect(SleepNight.clock(24 * 60 + 30) == "00:30")
        #expect(SleepNight.limit(23 * 60) == 23 * 60)
        #expect(SleepNight.limit(30) == 24 * 60 + 30)
    }

    @Test func aNewNightInTimeTicksTheSleepRhythmOnce() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.rhythms = [Rhythm(id: "sleep", title: "In bed by 11", sleepBefore: 23 * 60), Rhythm(id: "walk", title: "Walk")]
        c.applySleep(["2026-12-01": 22 * 60 + 41, "2026-11-30": 23 * 60 + 20])
        #expect(c.rhythmsDone(on: "2026-12-01") == ["sleep"])
        #expect(c.rhythmsDone(on: "2026-11-30").isEmpty)
        // The person takes the tick off: reading the same night again does not put it back.
        c.toggleRhythm("sleep", on: "2026-12-01")
        #expect(c.applySleep(["2026-12-01": 22 * 60 + 41]) == false)
        #expect(c.rhythmsDone(on: "2026-12-01").isEmpty)
        #expect(c.nightsInTime(in: MonthID(year: 2026, month: 12), now: date(2026, 12, 3), calendar: calendar)?.inTime == 1)
    }

    @Test func monthNightsStopBeforeToday() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.sleepLog = ["2026-12-01": 1360]
        let nights = c.nights(in: MonthID(year: 2026, month: 12), now: date(2026, 12, 3), calendar: calendar)
        #expect(nights.map { $0.day } == ["2026-12-01", "2026-12-02"])
        #expect(nights.map { $0.minutes } == [1360, nil])
    }

    // MARK: Year

    @Test func yearSummaryCountsMonthsFridaysAndWhatHelped() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        let walk = Exercise(title: "Walk without the phone")
        c.exercises = [walk]
        var nov = MonthPlan.blank(MonthID(year: 2026, month: 11), calendar: calendar)
        nov.intention = "Rest"
        let friday = nov.fridays[0].date
        c.save(nov)
        c.save(MonthPlan.blank(MonthID(year: 2025, month: 12), calendar: calendar))
        c.save(Note(date: friday, month: nov.id, kind: .friday, exerciseId: walk.id, fit: .yes))
        c.save(Note(date: "2026-11-20", month: nov.id, kind: .free, text: "private words"))
        c.addPause(feeling: .calmer, trigger: nil, day: "2026-11-21")

        let year = YearSummary(c, year: 2026, calendar: calendar)
        #expect(year.months.map(\.id) == [MonthID(year: 2026, month: 11)])
        #expect(year.fridaysDone == 1)
        #expect(year.notes == 2)
        #expect(year.pauses == 1)
        #expect(year.helped == [.init(title: "Walk without the phone", yes: 1)])
        #expect(year.fullest?.intention == "Rest")
        #expect(!year.digest.contains("private words"))
        #expect(year.digest.contains("Rest"))
    }

    @Test func theYearIsFeaturedFromMidDecemberThroughJanuary() {
        #expect(YearSummary.featured(now: date(2026, 12, 14), calendar: calendar) == nil)
        #expect(YearSummary.featured(now: date(2026, 12, 15), calendar: calendar) == 2026)
        #expect(YearSummary.featured(now: date(2027, 1, 20), calendar: calendar) == 2026)
        #expect(YearSummary.featured(now: date(2027, 2, 1), calendar: calendar) == nil)
    }

    @Test func newFieldsKeepOldVaultsReadable() throws {
        let c = VaultContents(createdAt: Date(timeIntervalSince1970: 0), settings: VaultSettings())
        var json = try JSONSerialization.jsonObject(with: JSONEncoder.shared.encode(c)) as! [String: Any]
        json["pauses"] = nil
        json["sleepLog"] = nil
        json["yearLetters"] = nil
        let back = try JSONDecoder.shared.decode(VaultContents.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(back.pauses.isEmpty && back.sleepLog.isEmpty && back.yearLetters.isEmpty)
    }

    // MARK: Mood, Sunday letter, on this day, .fallow photos

    @MainActor
    @Test func moodTapsAndTheWidgetEntry() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.setMood(.good, on: "2026-12-02")
        #expect(c.mood(on: "2026-12-02") == .good)
        c.setMood(.good, on: "2026-12-02")
        #expect(c.mood(on: "2026-12-02") == nil)
        c.apply(.mood(0, day: "2026-12-01"))
        c.apply(.mood(7, day: "2026-12-03"))
        #expect(c.moods == ["2026-12-01": 0])
        let days = c.moodDays(in: MonthID(year: 2026, month: 12), now: date(2026, 12, 2), calendar: calendar)
        #expect(days.map { $0.mood } == [.hard, nil])
        let snapshot = SharedBridge.snapshot(from: c, now: date(2026, 12, 1), calendar: calendar)
        #expect(snapshot.mood(on: "2026-12-01") == 0)
        #expect(snapshot.mood(on: "2026-12-02") == nil)
    }

    @Test func weekDigestHasCountsButNoNotes() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.rhythms = [Rhythm(id: "r", title: "Walk")]
        c.toggleRhythm("r", on: "2026-12-05")
        c.save(Note(date: "2026-12-04", month: MonthID(year: 2026, month: 12), kind: .free, text: "very private"))
        c.setMood(.hard, on: "2026-12-04")
        let digest = c.weekDigest(level: .chat, english: true, now: date(2026, 12, 6), calendar: calendar)
        #expect(digest.contains("Rhythms kept this week: 1 of 7"))
        #expect(digest.contains("hard 1"))
        #expect(!digest.contains("very private"))
    }

    @Test func onThisDayFindsAMonthAndAYearAgo() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.save(Note(date: "2026-11-02", month: MonthID(year: 2026, month: 11), kind: .free, text: "a"))
        c.save(Note(date: "2025-12-02", month: MonthID(year: 2025, month: 12), kind: .free, text: "b"))
        let past = c.onThisDay(date(2026, 12, 2), calendar: calendar)
        #expect(past.map { $0.when } == [.monthAgo, .yearAgo])
        #expect(past.map { $0.notes.first?.text } == ["a", "b"])
    }

    @Test func claudeRouteOpensTheClaudeTab() {
        #expect(AppRoute(rawValue: "claude")?.tab == .claude)
    }

    @Test func fallowFileCarriesPhotos() throws {
        let c = VaultContents(createdAt: Date(timeIntervalSince1970: 0), settings: VaultSettings())
        let file = try TransferFile.seal(c, photos: ["p1": Data([1, 2, 3])], passphrase: "quiet forest walk", rounds: 1_000)
        let opened = try TransferFile.openWithPhotos(file, passphrase: "quiet forest walk")
        #expect(opened.photos == ["p1": Data([1, 2, 3])])
        let plain = try TransferFile.seal(c, passphrase: "quiet forest walk", rounds: 1_000)
        #expect(try TransferFile.openWithPhotos(plain, passphrase: "quiet forest walk").photos.isEmpty)
    }
}
