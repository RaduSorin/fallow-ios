import Foundation
import Testing
@testable import Fallow

struct NeedsBookTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }()

    func date(_ text: String, hour: Int = 12) -> Date {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour))!
    }

    @Test func starterNeedsAndGiftsShowUntilHidden() {
        var book = NeedsBook()
        #expect(book.allNeeds.count == 9)
        #expect(book.allGifts.count == 18)
        #expect(book.allGifts.allSatisfy { book.need($0.needId) != nil })
        book.deleteNeed("need.rest")
        #expect(book.need("need.rest") == nil)
        #expect(book.hiddenNeeds == ["need.rest"])
        // Its gifts stay, without a need (they are starter gifts, so they keep theirs until changed).
        book.restoreStarter()
        #expect(book.need("need.rest") != nil)
    }

    @Test func aChangedStarterGiftWinsAndKeepsItsId() {
        var book = NeedsBook()
        var gift = book.gift("gift.rest.quiet")!
        gift.title = "Five quiet minutes"
        book.save(gift)
        #expect(book.gift("gift.rest.quiet")?.title == "Five quiet minutes")
        #expect(book.allGifts.count == 18)
        book.deleteGift("gift.rest.quiet")
        #expect(book.gift("gift.rest.quiet") == nil)
        #expect(book.allGifts.count == 17)
    }

    @Test func aDailySeriesHasOneGiftPerDayAndEnds() {
        let series = GiftSeries(title: "Twelve", cadence: .daily, start: "2026-12-13", giftIds: ["a", "b", "c"])
        #expect(series.days(calendar: calendar) == ["2026-12-13", "2026-12-14", "2026-12-15"])
        #expect(series.current(on: "2026-12-12", calendar: calendar) == nil)
        #expect(series.current(on: "2026-12-14", calendar: calendar)?.giftId == "b")
        #expect(series.current(on: "2026-12-16", calendar: calendar) == nil)
    }

    @Test func aWeeklyGiftLastsTheWeek() {
        let series = GiftSeries(title: "Weekly", cadence: .weekly, start: "2026-12-07", giftIds: ["a", "b"])
        #expect(series.current(on: "2026-12-10", calendar: calendar)?.giftId == "a")
        #expect(series.current(on: "2026-12-14", calendar: calendar)?.giftId == "b")
        #expect(series.current(on: "2026-12-20", calendar: calendar)?.giftId == "b")
        #expect(series.current(on: "2026-12-21", calendar: calendar) == nil)
    }

    @Test func aSeriesNotStartedShowsNothing() {
        let series = GiftSeries(title: "Later", start: nil, giftIds: ["a"])
        #expect(series.days(calendar: calendar).isEmpty)
        #expect(series.current(on: "2026-12-14", calendar: calendar) == nil)
    }

    @Test func theWeekEndsOnSunday() {
        #expect(NeedsBook.sunday(of: date("2026-11-30"), calendar: calendar) == "2026-12-06")
        #expect(NeedsBook.sunday(of: date("2026-12-04"), calendar: calendar) == "2026-12-06")
        #expect(NeedsBook.sunday(of: date("2026-12-06"), calendar: calendar) == "2026-12-06")
    }

    @Test func theMapCountsGiftsPromisesAndHungryWeeks() {
        var book = NeedsBook()
        book.toggleGiven(book.gift("gift.rest.quiet")!, on: "2026-11-20")
        book.tapHungry("need.play", week: "2026-11-22")
        book.tapHungry("need.play", week: "2026-11-29")
        book.tapHungry("need.rest", week: "2026-12-06")
        var promise = GiftPromise(title: "A day for me", needId: "need.rest", from: MonthID(year: 2026, month: 11))
        promise.kept["2026-11"] = "2026-11-14"
        book.save(promise)

        let rows = book.map(since: "2026-09-01", until: "2026-12-06")
        #expect(rows.first { $0.id == "need.rest" }?.fed == 2)
        #expect(rows.first { $0.id == "need.rest" }?.hungry == 1)
        #expect(rows.first { $0.id == "need.play" }?.hungry == 2)
        #expect(NeedsBook.hungriest(rows)?.id == "need.play")
        #expect(NeedsBook.hungriest(NeedsBook().map(since: "2026-01-01", until: "2026-12-31")) == nil)
    }

    @Test func tappingTheSameNeedAgainTakesItOff() {
        var book = NeedsBook()
        book.tapHungry("need.play", week: "2026-12-06")
        book.tapHungry("need.play", week: "2026-12-06")
        #expect(book.hungry.isEmpty)
    }

    @Test func givingTwiceOnTheSameDayTakesItBack() {
        var book = NeedsBook()
        let gift = book.gift("gift.play.silly")!
        book.toggleGiven(gift, on: "2026-12-05")
        #expect(book.wasGiven(gift.id, on: "2026-12-05"))
        book.toggleGiven(gift, on: "2026-12-05")
        #expect(!book.wasGiven(gift.id, on: "2026-12-05"))
    }

    @Test func promisesCoverTheirMonths() {
        let promise = GiftPromise(title: "A day for me", from: MonthID(year: 2026, month: 12), months: 12)
        #expect(promise.covers(MonthID(year: 2027, month: 11)))
        #expect(!promise.covers(MonthID(year: 2027, month: 12)))
        #expect(!promise.covers(MonthID(year: 2026, month: 11)))
    }

    @Test func anOldVaultOpensWithoutNeeds() throws {
        let c = VaultContents(createdAt: Date(timeIntervalSince1970: 1_790_000_000), settings: VaultSettings())
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(c)) as! [String: Any]
        json["needs"] = nil
        json["wheel"] = nil
        var settings = json["settings"] as! [String: Any]
        settings["promiseReminder"] = nil
        json["settings"] = settings
        let decoded = try JSONDecoder().decode(VaultContents.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.needs == nil)
        #expect(decoded.wheel == nil)
        #expect(decoded.settings.promiseReminder)
        #expect(decoded.needsBook.allNeeds.count == 9)
    }

    @Test func theNeedsBookSurvivesTheVault() throws {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.updateNeeds {
            $0.save(Need(id: "own", title: "Quiet"))
            $0.box = CareBox(items: ["Linden tea"], letter: "You did well.")
            $0.setMonthNeed("own", for: MonthID(year: 2026, month: 12))
        }
        c.wheel = ["Water"]
        let back = try JSONDecoder().decode(VaultContents.self, from: JSONEncoder().encode(c))
        #expect(back.needs == c.needs)
        #expect(back.wheel == ["Water"])
        #expect(back.needsBook.monthNeed(MonthID(year: 2026, month: 12))?.title == "Quiet")
    }
}

struct GiftParserTests {
    /// An email in the shape such series use, written for the test.
    let email = """
    Bună dimineața și bine te-am găsit în Ziua 7.

    🧡 Nevoia de azi: nevoia de odihnă, de a te opri fără vină.

    Uneori uităm că și oprirea e o nevoie.

    image.png Cum se simte când ne este împlinită această nevoie: pot să stau, fără să-mi cer socoteală.

    🎁 Darul de azi: O seară fără ecrane.
    image.png
    Pregătește pentru cineva drag o seară liniștită.

    🎁 Potrivit pentru: oricine e obosit.

    🎁 Varianta pentru tine: Alege o seară pe săptămână în care închizi telefonul la 9. Detalii la https://example.com/seara

    🪔 Dincolo de cadoul în sine, ceea ce dăruiești, de fapt, este liniștea. Iar pentru tine: e mesajul că ai voie să te oprești.

    📝 Întrebarea de final: Ce te ajută să te oprești?
    """

    @Test func keepsOnlyThePartsAboutYou() {
        let result = GiftParser.parse(email, needs: NeedsBook().allNeeds)
        #expect(result.need == "Odihnă")
        #expect(result.matchedNeed == "need.rest")
        #expect(result.feels == "pot să stau, fără să-mi cer socoteală.")
        #expect(result.title == "O seară fără ecrane")
        #expect(result.forYou == "Alege o seară pe săptămână în care închizi telefonul la 9. Detalii la")
        #expect(result.message == "e mesajul că ai voie să te oprești.")
        #expect(result.question == "Ce te ajută să te oprești?")
        // The gift for someone else and "suitable for" are not kept anywhere.
        #expect(result.forYou?.contains("cineva drag") == false)
    }

    @Test func linksStayOnlyWhenAsked() {
        let kept = GiftParser.parse(email, keepLinks: true)
        #expect(kept.forYou?.contains("https://example.com/seara") == true)
    }

    @Test func anEmailPastedTwiceStopsAtTheRepeat() {
        let result = GiftParser.parse(email + "\n\n" + email)
        #expect(result.question == "Ce te ajută să te oprești?")
        #expect(result.title == "O seară fără ecrane")
    }

    @Test func textWithoutHeadingsIsEmpty() {
        #expect(GiftParser.parse("Just a few words about a walk.").isEmpty)
    }

    @Test func needTitlesLoseTheirLeadIn() {
        #expect(GiftParser.needTitle("nevoia de competență, de a te simți bun") == "Competență")
        #expect(GiftParser.needTitle("siguranță și stabilitate în relații.") == "Siguranță și stabilitate în relații")
    }

    @Test func aRepeatedDayIsFoundByTitleAndSeries() {
        var book = NeedsBook()
        book.save(Gift(title: "O seară fără ecrane", source: "Twelve"))
        #expect(book.hasGift(titled: "o seara fara ecrane", source: "Twelve") != nil)
        #expect(book.hasGift(titled: "O seară fără ecrane", source: nil) == nil)
    }
}

struct GiftPackTests {
    @Test func importsGiftsNeedsAndASeriesNotStarted() throws {
        let json = """
        {"id": "p1", "title": "Winter", "needs": [{"title": "Warmth", "feels": "I am warm."}],
         "gifts": [{"need": "Warmth", "title": "Socks", "text": "Wear the soft ones."},
                   {"need": "Odihnă", "title": "Nap"}, {"title": " "}]}
        """
        let pack = try GiftPack.decode(Data(json.utf8))
        #expect(pack.gifts.count == 2)
        var book = NeedsBook()
        #expect(book.importPack(pack) == 2)
        #expect(book.importPack(pack) == 0)
        let warmth = book.allNeeds.first { $0.title == "Warmth" }
        #expect(warmth?.feels == "I am warm.")
        #expect(book.allGifts.first { $0.title == "Nap" }?.needId == "need.rest")
        #expect(book.series.count == 1)
        #expect(book.series.first?.start == nil)
        #expect(book.series.first?.giftIds.count == 2)
    }

    @Test func aFileWithoutGiftsIsRefused() {
        #expect(throws: GiftPack.PackError.empty) {
            try GiftPack.decode(Data(#"{"id": "p", "title": "T", "gifts": []}"#.utf8))
        }
        #expect(throws: GiftPack.PackError.unreadable) {
            try GiftPack.decode(Data("nope".utf8))
        }
    }
}

struct NeedsReminderTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    @Test func seriesDaysAheadGetAReminder() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.updateNeeds { $0.save(GiftSeries(id: "s", title: "Twelve", start: "2026-12-13", giftIds: (0..<20).map { "g\($0)" })) }
        let gifts = ReminderPlan.reminders(for: c, now: date(2026, 12, 13, 9), calendar: calendar).filter { $0.kind == .gift }
        // 13 December at 8:00 has passed; the limit keeps the list short.
        #expect(gifts.first?.id == "gift-s-2026-12-14")
        #expect(gifts.count == ReminderPlan.giftReminderLimit)
    }

    @Test func aPromiseIsRemindedOnTheFirstSaturdayUntilKept() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        var promise = GiftPromise(title: "A day for me", from: MonthID(year: 2027, month: 1))
        promise.kept["2027-02"] = "2027-02-03"
        c.updateNeeds { $0.save(promise) }
        let ids = ReminderPlan.reminders(for: c, now: date(2026, 12, 20, 9), calendar: calendar)
            .filter { $0.kind == .promise }.map(\.id)
        // December is not covered, January waits, February is kept.
        #expect(ids == ["promise-2027-01"])
        let january = ReminderPlan.reminders(for: c, now: date(2026, 12, 20, 9), calendar: calendar).first { $0.kind == .promise }
        #expect(january?.components.day == 2)
        #expect(january?.components.hour == 10)

        c.settings.promiseReminder = false
        #expect(!ReminderPlan.reminders(for: c, now: date(2026, 12, 20, 9), calendar: calendar).contains { $0.kind == .promise })
    }

    @Test func remindersOpenTheRightPlace() {
        #expect(AppRoute(reminder: .gift) == .today)
        #expect(AppRoute(reminder: .promise) == .promise)
        #expect(AppRoute.promise.tab == .month)
    }
}

@MainActor
struct AngerWheelTests {
    @Test func theStarterSlicesFillAnEmptyWheel() {
        #expect(AngerWheel.slices(nil) == AngerWheel.starter)
        #expect(AngerWheel.slices(["  ", ""]) == AngerWheel.starter)
        #expect(AngerWheel.slices([" Water "]) == ["Water"])
        #expect(AngerWheel.slices((0..<20).map { "\($0)" }).count == AngerWheel.maxSlices)
    }

    @Test func aSpinStopsWithTheChosenSliceUnderThePointer() {
        for count in [4, 10] {
            for pick in 0..<count {
                let result = AngerWheel.spin(from: 123, count: count, avoiding: nil) { _ in pick }
                #expect(result.index == pick)
                let slice = 360.0 / Double(count)
                // The slice's middle, turned by the wheel, comes back to the top (0°).
                let middle = (Double(pick) * slice + slice / 2 + result.angle).truncatingRemainder(dividingBy: 360)
                #expect(abs(middle) < 0.001 || abs(middle - 360) < 0.001)
                #expect(result.angle > 123 + 360 * 4)
            }
        }
    }

    @Test func aSpinDoesNotRepeatTheLastSlice() {
        let result = AngerWheel.spin(from: 0, count: 5, avoiding: 2) { _ in 2 }
        #expect(result.index == 3)
    }

    @Test func theWheelGoesToTheSnapshotOnlyWhenChanged() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        #expect(SharedBridge.snapshot(from: c).wheel == nil)
        c.wheel = ["Water", "Walk"]
        #expect(SharedBridge.snapshot(from: c).wheel == ["Water", "Walk"])
    }
}
