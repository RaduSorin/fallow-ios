import Foundation
import Testing
@testable import Fallow

/// The whole mood history with Apple Health, earlier days and the 1–10 score.
struct MoodHistoryTests {
    func vault() -> VaultContents {
        VaultContents(createdAt: Date(timeIntervalSince1970: 1_790_000_000), settings: VaultSettings())
    }

    @Test func theScoreRunsAgainstHealthsScale() {
        #expect(MoodScale.valence(score: 1) == 1)
        #expect(MoodScale.valence(score: 10) == -1)
        for score in 1...10 {
            #expect(MoodScale.score(valence: MoodScale.valence(score: score)) == score)
        }
        #expect(MoodScale.score(valence: 0) == 6)
        #expect(DayMood(score: 3) == .good)
        #expect(DayMood(score: 4) == .soSo)
        #expect(DayMood(score: 7) == .soSo)
        #expect(DayMood(score: 8) == .hard)
        // A face alone keeps its face when it comes back from Health.
        for mood in DayMood.allCases {
            #expect(DayMood(score: MoodScale.score(valence: MoodScale.valence(mood: mood))) == mood)
        }
    }

    @Test func aScoreSetsTheFaceAndAnotherFaceDropsIt() {
        var c = vault()
        c.chooseScore(9, on: "2026-12-10")
        #expect(c.mood(on: "2026-12-10") == .hard)
        #expect(c.score(on: "2026-12-10") == 9)

        c.chooseMood(.hard, on: "2026-12-10")
        #expect(c.score(on: "2026-12-10") == 9)
        c.chooseMood(.good, on: "2026-12-10")
        #expect(c.score(on: "2026-12-10") == nil)

        c.chooseScore(2, on: "2026-12-11")
        c.chooseScore(2, on: "2026-12-11")
        #expect(c.score(on: "2026-12-11") == nil)
        #expect(c.mood(on: "2026-12-11") == .good)
    }

    @Test func healthFillsEmptyDaysAndFollowsItsOwn() {
        var c = vault()
        c.chooseMood(.good, on: "2026-12-10")
        let first = c.syncMoods(fromHealth: ["2026-12-10": -1, "2025-03-02": -1, "2026-12-01": 0.6])
        #expect(first)
        // Set in Fallow: stays.
        #expect(c.mood(on: "2026-12-10") == .good)
        // From Health, any age.
        #expect(c.mood(on: "2025-03-02") == .hard)
        #expect(c.score(on: "2025-03-02") == 10)
        #expect(c.moodIsFromHealth("2025-03-02"))
        #expect(c.moodYears(now: DayKey.date("2026-12-20")!) == [2025, 2026])

        // Changed in Health later: Fallow follows.
        c.syncMoods(fromHealth: ["2025-03-02": 0.6])
        #expect(c.mood(on: "2025-03-02") == .good)
        // Nothing new: nothing changes.
        let again = c.syncMoods(fromHealth: ["2025-03-02": 0.6, "2026-12-01": 0.6])
        #expect(!again)
    }

    @Test func onlyFallowsOwnDaysGoToHealthAndOnlyOnce() throws {
        var c = vault()
        c.chooseMood(.soSo, on: "2026-12-10")
        c.chooseScore(8, on: "2026-11-02")
        c.syncMoods(fromHealth: ["2026-12-01": 0.6])

        let pending = c.moodsToWrite
        #expect(Set(pending.keys) == ["2026-12-10", "2026-11-02"])
        #expect(pending["2026-11-02"] == MoodScale.valence(score: 8))
        #expect(pending["2026-12-10"] == MoodScale.valence(mood: .soSo))

        for (day, valence) in pending { c.markWritten(valence, on: day) }
        #expect(c.moodsToWrite.isEmpty)

        // Changing an earlier day sends it again; taking one off sends nothing (nothing is deleted).
        c.chooseScore(3, on: "2026-11-02")
        c.chooseMood(nil, on: "2026-12-10")
        #expect(Array(c.moodsToWrite.keys) == ["2026-11-02"])
    }

    @Test func aDayTheTodayFaceTakesFromHealthBecomesFallows() {
        var c = vault()
        c.syncMoods(fromHealth: ["2026-12-10": -1])
        c.setMood(.good, on: "2026-12-10")
        #expect(!c.moodIsFromHealth("2026-12-10"))
        #expect(c.score(on: "2026-12-10") == nil)
        #expect(c.moodsToWrite["2026-12-10"] == MoodScale.valence(mood: .good))
    }

    @Test func daysFilledFromHealthBeforeAreNotSentBack() {
        var c = vault()
        // An older Fallow put Health's "good" here without keeping track.
        c.moods["2026-11-20"] = DayMood.good.rawValue
        c.syncMoods(fromHealth: ["2026-11-20": 0.7])
        #expect(c.moodIsFromHealth("2026-11-20"))
        #expect(c.moodsToWrite.isEmpty)
    }

    @Test func healthsDailyMoodWinsOverMoments() {
        let days = MoodHealth.valences(from: [
            (day: "2026-12-10", daily: false, valence: -1),
            (day: "2026-12-10", daily: true, valence: 0.5),
            (day: "2026-12-11", daily: false, valence: -0.5),
            (day: "2026-12-11", daily: false, valence: 0.5),
        ])
        #expect(days["2026-12-10"] == 0.5)
        #expect(days["2026-12-11"] == 0)
    }
}
