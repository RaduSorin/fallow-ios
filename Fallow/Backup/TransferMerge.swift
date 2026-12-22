import CryptoKit
import Foundation

/// Opening a .fallow file without losing what is already on this iPhone: everything new in the
/// file is added, and where both have the same thing (same id), the iPhone's copy stays. Used
/// when someone already writes in Fallow and then brings Răgaz over from Kitchen Tales, or moves
/// a second copy in. Opening the same file twice adds nothing the second time.
extension TransferFile {
    static func merging(_ current: VaultContents, with file: VaultContents) -> VaultContents {
        var next = current
        next.createdAt = min(current.createdAt, file.createdAt)
        next.version = max(current.version, file.version)

        // The same exercise or rhythm made twice (say, the same pack imported in both places)
        // is kept once; what in the file pointed at the file's copy now points at the iPhone's.
        var exerciseIDs: [String: String] = [:]
        for exercise in file.exercises where !current.exercises.contains(where: { $0.id == exercise.id }) {
            if let same = current.exercises.first(where: { sameExercise($0, exercise) }) {
                exerciseIDs[exercise.id] = same.id
            }
        }
        var rhythmIDs: [String: String] = [:]
        for rhythm in file.rhythms where !current.rhythms.contains(where: { $0.id == rhythm.id }) {
            if let same = current.rhythms.first(where: { folded($0.title) == folded(rhythm.title) }) {
                rhythmIDs[rhythm.id] = same.id
            }
        }

        next.exercises = union(current.exercises, file.exercises.filter { exerciseIDs[$0.id] == nil })
        next.rhythms = union(current.rhythms, file.rhythms.filter { rhythmIDs[$0.id] == nil })

        for var plan in file.months {
            plan.fridays = plan.fridays.map { friday in
                var friday = friday
                if let id = friday.exerciseId, let mapped = exerciseIDs[id] { friday.exerciseId = mapped }
                return friday
            }
            if let index = next.months.firstIndex(where: { $0.id == plan.id }) {
                // A month only started on the iPhone (no intention yet) takes the file's plan.
                if isBlank(next.months[index]), !isBlank(plan) { next.months[index] = plan }
            } else {
                next.months.append(plan)
            }
        }
        next.months.sort { $0.id < $1.id }

        let fileNotes = file.notes.map { note in
            var note = note
            if note.kind != .gift, let id = note.exerciseId, let mapped = exerciseIDs[id] { note.exerciseId = mapped }
            return note
        }
        next.notes = union(current.notes, fileNotes)

        for (day, ids) in file.rhythmLog {
            var kept = next.rhythmLog[day] ?? []
            for id in ids.map({ rhythmIDs[$0] ?? $0 }) where !kept.contains(id) { kept.append(id) }
            next.rhythmLog[day] = kept
        }

        next.herbarium = mergedHerbarium(current.herbarium, file.herbarium)
        next.coach = mergedCoach(current.coach, file.coach)
        next.needs = mergedNeeds(current.needs, file.needs)

        next.inboxKey = current.inboxKey ?? file.inboxKey
        next.photoKey = current.photoKey ?? file.photoKey
        next.draft = current.draft ?? file.draft
        next.wheel = current.wheel ?? file.wheel
        next.moodHealth = current.moodHealth ?? file.moodHealth
        next.dayLevels = current.dayLevels.merging(file.dayLevels) { mine, _ in mine }
        next.pauses = union(current.pauses, file.pauses).sorted { $0.at < $1.at }
        next.sleepLog = current.sleepLog.merging(file.sleepLog) { mine, _ in mine }
        next.yearLetters = current.yearLetters.merging(file.yearLetters) { mine, _ in mine }
        next.moods = current.moods.merging(file.moods) { mine, _ in mine }
        next.weekLetters = current.weekLetters.merging(file.weekLetters) { mine, _ in mine }
        next.openedLetters = current.openedLetters + file.openedLetters.filter { !current.openedLetters.contains($0) }
        return next
    }

    /// The file's photos, ready for this iPhone: when both already have a photo key and they
    /// differ, each photo is opened with the file's key and sealed again with the iPhone's.
    static func photosForMerge(_ photos: [String: Data], fileKey: Data?, currentKey: Data?) -> [String: Data] {
        guard let currentKey, let fileKey, currentKey != fileKey else { return photos }
        let from = SymmetricKey(data: fileKey)
        let to = SymmetricKey(data: currentKey)
        var resealed: [String: Data] = [:]
        for (id, sealed) in photos {
            if let jpeg = try? VaultCrypto.open(sealed, key: from), let again = try? VaultCrypto.seal(jpeg, key: to) {
                resealed[id] = again
            }
        }
        return resealed
    }

    // MARK: Parts

    private static func union<T: Identifiable>(_ mine: [T], _ theirs: [T]) -> [T] where T.ID: Hashable {
        let ids = Set(mine.map(\.id))
        return mine + theirs.filter { !ids.contains($0.id) }
    }

    private static func folded(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func sameExercise(_ a: Exercise, _ b: Exercise) -> Bool {
        folded(a.title) == folded(b.title) && a.packId == b.packId
    }

    private static func isBlank(_ plan: MonthPlan) -> Bool {
        plan.intention.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func mergedHerbarium(_ mine: HerbBook?, _ theirs: HerbBook?) -> HerbBook? {
        guard var book = mine else { return theirs }
        guard let other = theirs else { return book }
        book.since = min(book.since, other.since)
        book.oldMonths += other.oldMonths.filter { !book.oldMonths.contains($0) }
        book.oldExercises += other.oldExercises.filter { !book.oldExercises.contains($0) }
        book.earned = book.earned.merging(other.earned) { min($0, $1) }
        book.seen += other.seen.filter { !book.seen.contains($0) }
        book.lastVisit = [book.lastVisit, other.lastVisit].compactMap { $0 }.max()
        book.quiet = book.quiet ?? other.quiet
        book.edition = [book.edition, other.edition].compactMap { $0 }.max()
        let found = (book.found ?? []) + (other.found ?? []).filter { !(book.found ?? []).contains($0) }
        let unpressed = found.filter { !book.seen.contains($0) }
        book.found = unpressed.isEmpty ? nil : unpressed
        let lines = (other.lines ?? [:]).merging(book.lines ?? [:]) { _, mine in mine }
        book.lines = lines.isEmpty ? nil : lines
        return book
    }

    private static func mergedCoach(_ mine: CoachState?, _ theirs: CoachState?) -> CoachState? {
        guard var coach = mine else { return theirs }
        guard let other = theirs else { return coach }
        if coach.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { coach.note = other.note }
        coach.consent = coach.consent || other.consent
        var past = union(coach.past, other.past)
        let known = Set(coach.messages.map(\.id) + past.flatMap { $0.messages.map(\.id) })
        let fresh = other.messages.filter { !known.contains($0.id) }
        if !fresh.isEmpty { past.append(CoachState.Conversation(messages: fresh)) }
        past.sort { $0.lastAt > $1.lastAt }
        coach.past = Array(past.prefix(CoachState.keepPast))
        return coach
    }

    private static func mergedNeeds(_ mine: NeedsBook?, _ theirs: NeedsBook?) -> NeedsBook? {
        guard var book = mine else { return theirs }
        guard let other = theirs else { return book }
        book.needs = union(book.needs, other.needs)
        book.hiddenNeeds += other.hiddenNeeds.filter { !book.hiddenNeeds.contains($0) }
        book.gifts = union(book.gifts, other.gifts)
        book.hiddenGifts += other.hiddenGifts.filter { !book.hiddenGifts.contains($0) }
        book.series = union(book.series, other.series)
        book.promises = union(book.promises, other.promises)
        book.yearly = union(book.yearly, other.yearly)
        book.given = union(book.given, other.given)
        book.hungry = book.hungry.merging(other.hungry) { mine, _ in mine }
        book.monthNeeds = book.monthNeeds.merging(other.monthNeeds) { mine, _ in mine }
        book.box = book.box ?? other.box
        return book
    }
}
