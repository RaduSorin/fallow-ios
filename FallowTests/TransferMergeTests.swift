import CryptoKit
import Foundation
import Testing
@testable import Fallow

/// "Add to what is here": a file brought in on top of an iPhone already in use.
struct TransferMergeTests {
    let november = MonthID(year: 2026, month: 11)
    let december = MonthID(year: 2026, month: 12)

    func vault(_ seconds: TimeInterval = 1_790_000_000) -> VaultContents {
        VaultContents(createdAt: Date(timeIntervalSince1970: seconds), settings: VaultSettings())
    }

    func plan(_ month: MonthID, _ intention: String, exercise: String? = nil) -> MonthPlan {
        var plan = MonthPlan.blank(month)
        plan.intention = intention
        if exercise != nil, !plan.fridays.isEmpty { plan.fridays[0].exerciseId = exercise }
        return plan
    }

    @Test func keepsWhatIsHereAndAddsWhatIsNew() {
        var phone = vault(1_795_000_000)
        phone.save(plan(december, "Mai multă liniște"))
        phone.save(Note(id: "n-phone", date: "2026-12-10", month: december, kind: .free, text: "Scris în Fallow"))
        phone.save(Note(id: "same", date: "2026-11-20", month: november, kind: .free, text: "Versiunea din Fallow"))
        phone.moods["2026-12-10"] = 2

        var file = vault(1_790_000_000)
        file.save(plan(november, "Mai multă odihnă"))
        file.save(plan(december, "Altceva"))
        file.save(Note(id: "n-file", date: "2026-11-13", month: november, kind: .friday, text: "Din Răgaz"))
        file.save(Note(id: "same", date: "2026-11-20", month: november, kind: .free, text: "Versiunea veche"))
        file.moods["2026-12-10"] = 0
        file.moods["2026-11-13"] = 1

        let merged = TransferFile.merging(phone, with: file)

        #expect(Set(merged.notes.map(\.id)) == ["n-phone", "same", "n-file"])
        #expect(merged.notes.first { $0.id == "same" }?.text == "Versiunea din Fallow")
        #expect(merged.months.map(\.id) == [november, december])
        #expect(merged.plan(for: december)?.intention == "Mai multă liniște")
        #expect(merged.plan(for: november)?.intention == "Mai multă odihnă")
        #expect(merged.moods == ["2026-12-10": 2, "2026-11-13": 1])
        #expect(merged.createdAt == file.createdAt)
    }

    @Test func openingTheSameFileTwiceAddsNothing() {
        var phone = vault()
        phone.save(Note(id: "a", date: "2026-12-10", month: december, kind: .free, text: "Azi"))
        var file = vault()
        file.save(plan(november, "Odihnă"))
        file.save(Note(id: "b", date: "2026-11-13", month: november, kind: .free, text: "Ieri"))
        file.exercises = [Exercise(id: "e1", title: "Plimbare")]
        file.rhythms = [Rhythm(id: "r1", title: "În pat la 23")]
        file.rhythmLog = ["2026-11-13": ["r1"]]

        let once = TransferFile.merging(phone, with: file)
        let twice = TransferFile.merging(once, with: file)
        #expect(once == twice)
    }

    @Test func aMonthOnlyStartedHereTakesTheFilesPlan() {
        var phone = vault()
        phone.save(MonthPlan.blank(november))
        var file = vault()
        file.save(plan(november, "Mai multă odihnă"))

        let merged = TransferFile.merging(phone, with: file)
        #expect(merged.months.count == 1)
        #expect(merged.plan(for: november)?.intention == "Mai multă odihnă")
    }

    @Test func theSameExerciseIsKeptOnceAndNotesFollowIt() throws {
        var phone = vault()
        phone.exercises = [Exercise(id: "phone-1", title: "Scrisoare blândă", packId: "program")]
        var file = vault()
        file.exercises = [
            Exercise(id: "e1", title: "scrisoare blanda ", packId: "program"),
            Exercise(id: "e2", title: "Plimbare"),
        ]
        file.save(plan(november, "Odihnă", exercise: "e1"))
        file.save(Note(id: "f1", date: "2026-11-13", month: november, kind: .friday, exerciseId: "e1", text: "Bine"))

        let merged = TransferFile.merging(phone, with: file)
        #expect(merged.exercises.map(\.id) == ["phone-1", "e2"])
        #expect(merged.notes.first?.exerciseId == "phone-1")
        let friday = try #require(merged.plan(for: november)?.fridays.first)
        #expect(friday.exerciseId == "phone-1")
    }

    @Test func theSameRhythmIsKeptOnceWithItsDays() {
        var phone = vault()
        phone.rhythms = [Rhythm(id: "mine", title: "Plimbare fără telefon")]
        phone.rhythmLog = ["2026-12-10": ["mine"]]
        var file = vault()
        file.rhythms = [Rhythm(id: "r1", title: "plimbare fara telefon"), Rhythm(id: "r2", title: "Apă")]
        file.rhythmLog = ["2026-12-10": ["r1", "r2"], "2026-11-13": ["r1"]]

        let merged = TransferFile.merging(phone, with: file)
        #expect(merged.rhythms.map(\.id) == ["mine", "r2"])
        #expect(merged.rhythmLog["2026-12-10"] == ["mine", "r2"])
        #expect(merged.rhythmLog["2026-11-13"] == ["mine"])
    }

    @Test func herbariumKeepsEveryPlantAtItsFirstDay() throws {
        let early = Date(timeIntervalSince1970: 1_790_000_000)
        let late = Date(timeIntervalSince1970: 1_795_000_000)
        var phone = vault()
        phone.herbarium = HerbBook(since: late, earned: ["intentie": late, "randuri": late], seen: ["randuri"])
        var file = vault()
        file.herbarium = HerbBook(since: early, earned: ["intentie": early, "vineri": early], seen: ["intentie", "vineri"])

        let merged = TransferFile.merging(phone, with: file)
        let book = try #require(merged.herbarium)
        #expect(book.since == early)
        #expect(book.earned == ["intentie": early, "randuri": late, "vineri": early])
        #expect(Set(book.seen) == ["randuri", "intentie", "vineri"])
    }

    @Test func claudesEarlierConversationIsKeptAsPast() throws {
        var phone = vault()
        var mine = CoachState()
        mine.note = "Îmi place dimineața."
        mine.messages = [CoachState.Message(id: "m1", role: .user, text: "Bună")]
        phone.coach = mine
        var file = vault()
        var theirs = CoachState()
        theirs.note = "Altă notă"
        theirs.messages = [CoachState.Message(id: "r1", role: .user, text: "Din Răgaz")]
        file.coach = theirs

        let merged = TransferFile.merging(phone, with: file)
        let coach = try #require(merged.coach)
        #expect(coach.note == "Îmi place dimineața.")
        #expect(coach.messages.map(\.id) == ["m1"])
        #expect(coach.past.flatMap { $0.messages.map(\.id) } == ["r1"])
    }

    @Test func photosAreSealedAgainWithThisIPhonesKey() throws {
        let fileKey = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let phoneKey = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let jpeg = Data("jpeg".utf8)
        let sealed = try VaultCrypto.seal(jpeg, key: SymmetricKey(data: fileKey))

        let moved = TransferFile.photosForMerge(["p1": sealed], fileKey: fileKey, currentKey: phoneKey)
        let again = try #require(moved["p1"])
        #expect(try VaultCrypto.open(again, key: SymmetricKey(data: phoneKey)) == jpeg)

        let same = TransferFile.photosForMerge(["p1": sealed], fileKey: fileKey, currentKey: nil)
        #expect(same["p1"] == sealed)
    }
}
