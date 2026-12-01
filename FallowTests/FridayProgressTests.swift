import Foundation
import Testing
@testable import Fallow

struct FridayProgressTests {
    let november = MonthID(year: 2026, month: 11)
    let dates = ["2026-11-06", "2026-11-13", "2026-11-20", "2026-11-27"]

    private func plan(_ month: MonthID, fridays: [FridayPlan]) -> MonthPlan {
        MonthPlan(id: month, intention: "Slowly", success: nil, target: 3, fridays: fridays, savedAt: .now)
    }

    private func bank(_ titles: [String]) -> [Exercise] {
        titles.enumerated().map { Exercise(id: "e\($0.offset)", title: $0.element, order: $0.offset) }
    }

    @Test func checksOnlyFridaysWithAFridayNote() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        let p = plan(november, fridays: dates.map { FridayPlan(date: $0, exerciseId: nil, title: "") })
        c.save(p)
        c.save(Note(date: "2026-11-06", month: november, kind: .friday, fit: .yes))
        c.save(Note(date: "2026-11-13", month: november, kind: .free, text: "a free note"))
        c.save(Note(date: "2026-11-14", month: november, kind: .friday))
        #expect(c.fridaysDone(p) == ["2026-11-06"])
        #expect(c.fridayNote(on: "2026-11-06")?.fit == .yes)
        #expect(c.fridayNote(on: "2026-11-13") == nil)
    }

    @Test func fridayNoteIsTheNewest() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.save(Note(id: "old", date: "2026-11-06", month: november, kind: .friday, createdAt: Date(timeIntervalSince1970: 1)))
        c.save(Note(id: "new", date: "2026-11-06", month: november, kind: .friday, createdAt: Date(timeIntervalSince1970: 2)))
        #expect(c.fridayNote(on: "2026-11-06")?.id == "new")
    }

    @Test func proposesInBankOrderSkippingPastAndChosenFridays() {
        let exercises = bank(["One", "Two", "Three", "Four", "Five"])
        var fridays = dates.map { FridayPlan(date: $0, exerciseId: nil, title: "") }
        fridays[2] = FridayPlan(date: dates[2], exerciseId: nil, title: "Dinner with friends")
        let proposed = plan(november, fridays: fridays)
            .proposing(from: exercises, recentlyUsed: ["e0"], today: "2026-11-10")
        // The 6th is past, the 20th has a theme written by hand.
        #expect(proposed.fridays.map(\.title) == ["", "Two", "Dinner with friends", "Three"])
        #expect(proposed.fridays[1].exerciseId == "e1")
        #expect(proposed.fridays[3].exerciseId == "e2")
    }

    @Test func recentlyUsedComeLastAndThePoolRepeats() {
        let exercises = bank(["One", "Two"])
        let proposed = plan(november, fridays: dates.map { FridayPlan(date: $0, exerciseId: nil, title: "") })
            .proposing(from: exercises, recentlyUsed: ["e0"], today: "2026-11-01")
        #expect(proposed.fridays.map(\.title) == ["Two", "One", "Two", "One"])
    }

    @Test func anEmptyBankChangesNothing() {
        let p = plan(november, fridays: dates.map { FridayPlan(date: $0, exerciseId: nil, title: "") })
        #expect(p.proposing(from: [], recentlyUsed: [], today: "2026-11-01") == p)
    }

    @Test func recentlyUsedLooksTwoMonthsBack() {
        var c = VaultContents(createdAt: .now, settings: VaultSettings())
        c.save(plan(MonthID(year: 2026, month: 9), fridays: [FridayPlan(date: "2026-09-04", exerciseId: "e9", title: "x")]))
        c.save(plan(MonthID(year: 2026, month: 10), fridays: [FridayPlan(date: "2026-10-02", exerciseId: "e10", title: "x")]))
        c.save(plan(MonthID(year: 2026, month: 8), fridays: [FridayPlan(date: "2026-08-07", exerciseId: "e8", title: "x")]))
        #expect(c.recentlyUsedExercises(before: november) == ["e9", "e10"])
    }

    @Test func toolsShowWhatHelpedAndWhatDidNotFit() {
        let notes = [
            Note(date: "2026-11-06", month: november, kind: .friday, title: "Breathing", before: 8, after: 4, fit: .yes),
            Note(date: "2026-11-13", month: november, kind: .friday, title: "Walk", before: 5, after: 5, fit: .no),
            Note(date: "2026-11-20", month: november, kind: .friday, title: "Breathing", before: 6, after: 4, fit: .partly),
            Note(date: "2026-11-21", month: november, kind: .free, title: "Ignored", before: 9, after: 1),
        ]
        let tools = LookBack.tools(notes)
        #expect(tools.map(\.title) == ["Breathing", "Walk"])
        #expect(tools[0].times == 2)
        #expect(tools[0].averageDrop == 3)
        #expect(tools[0].fits == [.yes: 1, .partly: 1])
        #expect(LookBack.helped(notes).map(\.title) == ["Breathing"])
        #expect(LookBack.poorFit(notes).map(\.title) == ["Walk"])
    }
}

@MainActor
struct FridayRunTests {
    @Test func aRunStartedFromAFridayRemembersIt() {
        let run = ExerciseRun()
        run.start(Exercise(title: "Awareness", steps: "One"), friday: "2026-11-27")
        #expect(run.session?.friday == "2026-11-27")
        run.start(Exercise(title: "Awareness", steps: "One"))
        #expect(run.session?.friday == nil)
        run.close()
    }
}
