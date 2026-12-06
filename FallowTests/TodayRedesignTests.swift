import Foundation
import Testing
@testable import Fallow

/// The simpler Today: the week's need, Health moods, the weekly letter's text, the season.
struct TodayRedesignTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return calendar
    }()

    func date(_ text: String) -> Date {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))!
    }

    let december = MonthID(year: 2026, month: 12)

    @Test func noNeedIsSuggestedWithoutAnythingToGoOn() {
        let book = NeedsBook()
        #expect(book.suggestedNeeds(for: december, now: date("2026-12-06"), calendar: calendar).isEmpty)
    }

    @Test func theMonthsNeedComesFirst() {
        var book = NeedsBook()
        book.setMonthNeed("need.rest", for: december)
        #expect(book.suggestedNeeds(for: december, now: date("2026-12-06"), calendar: calendar).map(\.id) == ["need.rest"])
        book.tapHungry("need.play", week: "2026-11-22")
        book.tapHungry("need.play", week: "2026-11-29")
        #expect(book.suggestedNeeds(for: december, now: date("2026-12-06"), calendar: calendar).map(\.id) == ["need.rest", "need.play"])
    }

    @Test func oneNeedWhenTheMonthsNeedIsAlsoTheMostNeglected() {
        var book = NeedsBook()
        book.setMonthNeed("need.play", for: december)
        book.tapHungry("need.play", week: "2026-11-29")
        #expect(book.suggestedNeeds(for: december, now: date("2026-12-06"), calendar: calendar).map(\.id) == ["need.play"])
    }

    @Test func aFedNeedIsNotTheNeglectedOne() {
        var book = NeedsBook()
        book.toggleGiven(book.gift("gift.rest.quiet")!, on: "2026-12-01")
        let needs = book.suggestedNeeds(for: december, now: date("2026-12-06"), calendar: calendar)
        #expect(needs.count == 1)
        #expect(needs.first?.id != "need.rest")
    }

    @Test func healthValenceMapsToThreeFaces() {
        #expect(MoodHealth.mood(valence: MoodHealth.valence(.hard)) == .hard)
        #expect(MoodHealth.mood(valence: MoodHealth.valence(.soSo)) == .soSo)
        #expect(MoodHealth.mood(valence: MoodHealth.valence(.good)) == .good)
        #expect(MoodHealth.mood(valence: -0.1) == .soSo)
        #expect(MoodHealth.mood(valence: 0.9) == .good)
    }

    @Test func theDailyMoodWinsOverMoments() {
        let days = MoodHealth.days(from: [
            (day: "2026-12-01", daily: false, valence: 0.8),
            (day: "2026-12-01", daily: true, valence: -0.7),
            (day: "2026-12-02", daily: false, valence: 0.5),
            (day: "2026-12-02", daily: false, valence: -0.9),
        ])
        #expect(days["2026-12-01"] == .hard)
        #expect(days["2026-12-02"] == .soSo)
    }

    @Test func healthFillsOnlyDaysWithoutATap() {
        var contents = VaultContents(createdAt: .now, settings: VaultSettings())
        contents.setMood(.good, on: "2026-12-01")
        let changed = contents.applyHealthMoods(["2026-12-01": .hard, "2026-12-02": .soSo])
        #expect(changed)
        #expect(contents.mood(on: "2026-12-01") == .good)
        #expect(contents.mood(on: "2026-12-02") == .soSo)
        let again = contents.applyHealthMoods(["2026-12-02": .good])
        #expect(!again)
    }

    @Test func olderSettingsDecodeWithTheNewSwitchesOff() throws {
        let settings = try JSONDecoder().decode(VaultSettings.self, from: Data("{}".utf8))
        #expect(!settings.healthMood)
        #expect(!settings.letterByItself)
    }

    @Test func lettersLoseTheirAsterisks() {
        let text = "**Draga mea,**\n\nAi făcut *ceva* pentru tine."
        #expect(text.withoutMarkdown == "Draga mea,\n\nAi făcut ceva pentru tine.")
    }

    @Test func keptLettersAreCleanedOnce() {
        var contents = VaultContents(createdAt: .now, settings: VaultSettings())
        contents.save(Note(date: "2026-12-06", month: december, kind: .free, title: "Scrisoarea de duminică", text: "**Draga mea,**"))
        contents.save(Note(date: "2026-12-06", month: december, kind: .free, title: "Mine", text: "**keep**"))
        let cleaned = contents.cleanKeptLetters()
        #expect(cleaned)
        #expect(contents.notes.contains { $0.text == "Draga mea," })
        #expect(contents.notes.contains { $0.text == "**keep**" })
        let cleanedAgain = contents.cleanKeptLetters()
        #expect(!cleanedAgain)
    }

    @Test func theNewestLetterAndWhetherItWasOpened() {
        var contents = VaultContents(createdAt: .now, settings: VaultSettings())
        contents.weekLetters = ["2026-11-29": "a", "2026-12-06": "b"]
        #expect(contents.latestLetter(upTo: "2026-12-05") == "2026-11-29")
        #expect(contents.latestLetter(upTo: "2026-12-06") == "2026-12-06")
        #expect(!contents.isOpened("2026-12-06"))
        contents.markOpened("2026-12-06")
        contents.markOpened("2026-12-06")
        #expect(contents.openedLetters == ["2026-12-06"])
    }

    @Test func theSeasonFollowsTheDate() {
        #expect(Season.of(date("2026-12-06"), calendar: calendar) == .christmas)
        #expect(Season.of(date("2026-12-27"), calendar: calendar) == .winter)
        #expect(Season.of(date("2027-02-10"), calendar: calendar) == .winter)
        #expect(Season.of(date("2027-04-10"), calendar: calendar) == .spring)
        #expect(Season.of(date("2027-07-10"), calendar: calendar) == .summer)
        #expect(Season.of(date("2027-10-10"), calendar: calendar) == .autumn)
    }

    @Test func theDeckHasEachCardOnce() {
        let deck = HardMoment.cards(wheel: ["A glass of water", "", "A walk"], gifts: ["A walk", "Tea"])
        #expect(deck.filter { $0 == "A walk" }.count == 1)
        #expect(!deck.contains(""))
        #expect(deck.contains("Tea"))
    }
}
