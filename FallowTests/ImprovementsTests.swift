import Foundation
import Testing
@testable import Fallow

/// Yearly gifts, Today's cards, the lock delay, Claude's draft and changes saved after a lock.
struct YearlyGiftTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }()

    func date(_ text: String, hour: Int = 12, minute: Int = 0) -> Date {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: minute))!
    }

    @Test func the29thOfFebruaryFallsOnThe28thInOtherYears() {
        let gift = YearlyGift(title: "Leap", month: 2, day: 29)
        #expect(gift.dayKey(in: 2027, calendar: calendar) == "2027-02-28")
        #expect(gift.dayKey(in: 2028, calendar: calendar) == "2028-02-29")
    }

    @Test func nextIsThisYearUntilTheDayThenNextYear() {
        let gift = YearlyGift(title: "Sea", month: 12, day: 10)
        #expect(gift.daysUntil(from: date("2026-12-05"), calendar: calendar) == 5)
        #expect(gift.daysUntil(from: date("2026-12-10", hour: 23), calendar: calendar) == 0)
        #expect(gift.daysUntil(from: date("2026-12-11"), calendar: calendar) == 364)
    }

    @Test func todayShowsItFromTheNoticeUntilTheDay() {
        var book = NeedsBook()
        var gift = YearlyGift(title: "Sea", month: 12, day: 10)
        gift.ahead = 7
        book.save(gift)
        #expect(book.yearlyComing(now: date("2026-12-02"), calendar: calendar).isEmpty)
        #expect(book.yearlyComing(now: date("2026-12-03"), calendar: calendar).first?.days == 7)
        // Given early: it no longer shows before the day, but on the day it shows with its tick.
        book.toggleKept(yearly: gift.id, year: 2026, day: "2026-12-05")
        #expect(book.yearlyComing(now: date("2026-12-06"), calendar: calendar).isEmpty)
        #expect(book.yearlyComing(now: date("2026-12-10"), calendar: calendar).first?.kept == true)
    }

    @Test func aShortNoticeStillShowsThreeDaysBefore() {
        var book = NeedsBook()
        var gift = YearlyGift(title: "Sea", month: 12, day: 10)
        gift.ahead = 0
        book.save(gift)
        #expect(book.yearlyComing(now: date("2026-12-07"), calendar: calendar).count == 1)
        #expect(book.yearlyComing(now: date("2026-12-06"), calendar: calendar).isEmpty)
    }

    @Test func aGivenYearlyGiftFeedsItsNeedOnTheMap() {
        var book = NeedsBook()
        var gift = YearlyGift(title: "Sea", needId: "need.rest", month: 12, day: 10)
        gift.kept["2026"] = "2026-12-10"
        book.save(gift)
        let row = book.map(since: "2026-12-01", until: "2026-12-31").first { $0.id == "need.rest" }
        #expect(row?.fed == 1)
    }

    @Test func deletingTheNeedKeepsTheYearlyGift() {
        var book = NeedsBook()
        book.save(YearlyGift(title: "Sea", needId: "need.rest", month: 12, day: 10))
        book.deleteNeed("need.rest")
        #expect(book.yearly.first?.needId == nil)
    }

    @Test func remindersComeOnTheDayAndBeforeWhileNotGiven() {
        var contents = VaultContents(createdAt: .now, settings: VaultSettings())
        var gift = YearlyGift(title: "Sea", month: 12, day: 20)
        gift.ahead = 7
        gift.reminder = 9 * 60
        contents.updateNeeds { $0.save(gift) }
        let now = date("2026-12-05")
        var ids = ReminderPlan.reminders(for: contents, now: now, calendar: calendar).map(\.id)
        #expect(ids.contains("yearly-\(gift.id)-2026"))
        #expect(ids.contains("yearly-ahead-\(gift.id)-2026"))
        #expect(ids.contains("yearly-\(gift.id)-2027"))

        contents.updateNeeds { $0.toggleKept(yearly: gift.id, year: 2026, day: "2026-12-05") }
        ids = ReminderPlan.reminders(for: contents, now: now, calendar: calendar).map(\.id)
        #expect(!ids.contains("yearly-\(gift.id)-2026"))
        #expect(!ids.contains("yearly-ahead-\(gift.id)-2026"))
        #expect(ids.contains("yearly-\(gift.id)-2027"))

        contents.updateNeeds { $0.yearly[0].reminder = nil }
        ids = ReminderPlan.reminders(for: contents, now: now, calendar: calendar).map(\.id)
        #expect(!ids.contains { $0.hasPrefix("yearly") })
    }

    @Test func aBookWithoutYearlyGiftsStillOpens() throws {
        let json = #"{"needs":[],"gifts":[]}"#
        let book = try JSONDecoder().decode(NeedsBook.self, from: Data(json.utf8))
        #expect(book.yearly.isEmpty)
    }
}

struct TodayAndLockTests {
    @Test func cardsShowUntilTurnedOff() throws {
        var settings = VaultSettings()
        #expect(TodayCard.allCases.allSatisfy { settings.shows($0) })
        settings.setShows(.rhythms, false)
        settings.setShows(.rhythms, false)
        #expect(settings.todayHidden == ["rhythms"])
        #expect(!settings.shows(.rhythms))
        settings.setShows(.rhythms, true)
        #expect(settings.shows(.rhythms))
        // Older vaults have no list: everything shows.
        let old = try JSONDecoder().decode(VaultSettings.self, from: Data("{}".utf8))
        #expect(old.todayHidden.isEmpty)
    }

    @Test func lockDelayCountsFromLeaving() {
        let left = Date(timeIntervalSince1970: 1_000)
        #expect(LockDelay.immediately.shouldLock(leftAt: left, now: left))
        #expect(!LockDelay.oneMinute.shouldLock(leftAt: left, now: left.addingTimeInterval(59)))
        #expect(LockDelay.oneMinute.shouldLock(leftAt: left, now: left.addingTimeInterval(60)))
        #expect(!LockDelay.fiveMinutes.shouldLock(leftAt: nil))
    }

    @Test func claudeDraftIsKeptAndOlderVaultsHaveNone() throws {
        var state = CoachState()
        state.draft = "Half a thought"
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(CoachState.self, from: data).draft == "Half a thought")
        let old = try JSONDecoder().decode(CoachState.self, from: Data(#"{"consent":true}"#.utf8))
        #expect(old.draft == nil)
    }
}

@MainActor
struct WaitingChangeTests {
    let file = URL.temporaryDirectory.appending(path: "test-\(UUID().uuidString).fallow")

    @Test func aChangeAfterTheLockIsSavedAtTheNextUnlock() async throws {
        let keys = InMemoryKeyStore()
        let vault = Vault(keyStore: keys, fileURL: file)
        try vault.setUp(settings: VaultSettings())
        vault.lock()

        vault.updateWhenOpen { contents in
            var coach = contents.coach ?? CoachState()
            coach.append(.init(role: .assistant, text: "The answer"))
            contents.coach = coach
        }
        #expect(vault.waitingChanges == 1)

        await vault.unlock(reason: "test")
        #expect(vault.waitingChanges == 0)
        #expect(vault.contents?.coach?.messages.last?.text == "The answer")

        // It was written to disk too, not only kept in memory.
        vault.lock()
        await vault.unlock(reason: "test")
        #expect(vault.contents?.coach?.messages.last?.text == "The answer")
    }

    @Test func anOpenVaultSavesAtOnce() throws {
        let vault = Vault(keyStore: InMemoryKeyStore(), fileURL: file)
        try vault.setUp(settings: VaultSettings())
        vault.updateWhenOpen { $0.settings.iCloudBackup = false }
        #expect(vault.waitingChanges == 0)
        #expect(vault.contents?.settings.iCloudBackup == false)
    }
}
