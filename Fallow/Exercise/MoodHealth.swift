import Foundation
import HealthKit

/// How the day felt, shared with Apple Health as State of Mind (a daily mood). The days set in
/// Fallow (today or any day before) are written there; the whole history other apps logged in
/// Health (the Health app, Mindfulness on the Apple Watch) comes back. Fallow only ever changes
/// what it wrote itself, and deletes nothing. Nothing else is read or written.
enum MoodHealth {
    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static var type: HKStateOfMindType { HKObjectType.stateOfMindType() }

    /// Shows Apple's permission sheet the first time. iOS never says whether reading was
    /// allowed, so this only tells whether the sheet could be shown.
    static func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await HKHealthStore().requestAuthorization(toShare: [type], read: [type])
            return true
        } catch {
            return false
        }
    }

    /// Hard, so-so and good, on Health's scale from -1 (very unpleasant) to 1 (very pleasant).
    static func valence(_ mood: DayMood) -> Double {
        switch mood {
        case .hard: -0.6
        case .soSo: 0
        case .good: 0.6
        }
    }

    /// Back from Health's scale: below -0.2 hard, above 0.2 good, so-so between.
    static func mood(valence: Double) -> DayMood {
        if valence < -0.2 { return .hard }
        if valence > 0.2 { return .good }
        return .soSo
    }

    /// Replaces what Fallow wrote for that day with the new mood. Other apps' moods stay.
    /// True when Health took it.
    @discardableResult
    static func write(valence: Double, on date: Date, calendar: Calendar = .current) async -> Bool {
        guard isAvailable else { return false }
        let store = HKHealthStore()
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return false }
        let ours = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: start, end: end),
        ])
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            store.deleteObjects(of: type, predicate: ours) { _, _, _ in done.resume() }
        }
        // Today at this moment; an earlier day at its noon.
        let when = calendar.isDateInToday(date) ? Date.now : calendar.date(byAdding: .hour, value: 12, to: start) ?? start
        let sample = HKStateOfMind(date: when, kind: .dailyMood, valence: valence, labels: [], associations: [])
        do {
            try await store.save(sample)
            return true
        } catch {
            return false
        }
    }

    /// Every day other apps logged a mood in Health, from the first one: the daily mood when
    /// there is one, else the average of the day's moments. What Fallow wrote is left out.
    static func allDays(now: Date = .now, calendar: Calendar = .current) async -> [String: Double] {
        guard isAvailable else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: nil, end: now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.stateOfMind(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: HKHealthStore()) else { return [:] }
        let mine = HKSource.default().bundleIdentifier
        let entries = samples
            .filter { $0.sourceRevision.source.bundleIdentifier != mine }
            .map { (day: DayKey.string($0.startDate, calendar: calendar), daily: $0.kind == .dailyMood, valence: $0.valence) }
        return valences(from: entries)
    }

    /// One valence per day: the day's last daily mood wins over its moments, which are averaged.
    static func valences(from entries: [(day: String, daily: Bool, valence: Double)]) -> [String: Double] {
        var result: [String: Double] = [:]
        for (day, group) in Dictionary(grouping: entries, by: { $0.day }) {
            let daily = group.filter { $0.daily }
            let pick = daily.isEmpty ? group : [daily[daily.count - 1]]
            result[day] = pick.map { $0.valence }.reduce(0, +) / Double(pick.count)
        }
        return result
    }

    /// The days of the last month with a mood in Health, from any app: the daily mood when
    /// there is one, else the average of the day's moments.
    static func recentDays(now: Date = .now, calendar: Calendar = .current) async -> [String: DayMood] {
        guard isAvailable,
              let from = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.stateOfMind(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: HKHealthStore()) else { return [:] }
        let entries = samples.map { (day: DayKey.string($0.startDate, calendar: calendar), daily: $0.kind == .dailyMood, valence: $0.valence) }
        return days(from: entries)
    }

    /// One mood per day: the day's daily mood wins over its moments, which are averaged.
    static func days(from entries: [(day: String, daily: Bool, valence: Double)]) -> [String: DayMood] {
        var result: [String: DayMood] = [:]
        for (day, group) in Dictionary(grouping: entries, by: { $0.day }) {
            let daily = group.filter { $0.daily }
            let pick = daily.isEmpty ? group : [daily[daily.count - 1]]
            let average = pick.map { $0.valence }.reduce(0, +) / Double(pick.count)
            result[day] = mood(valence: average)
        }
        return result
    }
}

extension VaultContents {
    /// Fills days with no mood in Fallow from Health. Days tapped in Fallow stay as they are.
    /// True when something changed.
    @discardableResult
    mutating func applyHealthMoods(_ days: [String: DayMood]) -> Bool {
        var changed = false
        for (day, mood) in days where moods[day] == nil {
            moods[day] = mood.rawValue
            changed = true
        }
        return changed
    }
}

/// Keeps Fallow and Apple Health's moods in step, when the person turned the link on.
@MainActor
enum MoodSync {
    struct Result: Equatable, Sendable {
        var brought = 0
        var sent = 0
    }

    /// Brings in every day other apps logged, then sends the days set in Fallow.
    @discardableResult
    static func run(_ vault: Vault) async -> Result {
        guard vault.contents?.settings.healthMood == true else { return Result() }
        let others = await MoodHealth.allDays()
        let before = vault.contents?.moodHealth?.fromHealth.count ?? 0
        var copy = vault.contents
        if copy?.syncMoods(fromHealth: others) == true {
            try? vault.update { $0.syncMoods(fromHealth: others) }
        }
        let after = vault.contents?.moodHealth?.fromHealth.count ?? 0
        let sent = await push(vault)
        return Result(brought: max(0, after - before), sent: sent)
    }

    /// Sends Fallow's own days that Health does not have yet, or not as they are now.
    @discardableResult
    static func push(_ vault: Vault) async -> Int {
        guard vault.contents?.settings.healthMood == true, let pending = vault.contents?.moodsToWrite else { return 0 }
        var sent = 0
        for (day, valence) in pending.sorted(by: { $0.key < $1.key }) {
            guard let date = DayKey.date(day), await MoodHealth.write(valence: valence, on: date) else { continue }
            vault.updateWhenOpen { $0.markWritten(valence, on: day) }
            sent += 1
        }
        return sent
    }
}

/// Turns the Health link on: Apple's sheet, then the whole history comes back from Health and
/// the days set in Fallow go there.
@MainActor
enum MoodHealthSwitch {
    static func turnOn(_ vault: Vault) async {
        guard await MoodHealth.requestAccess() else { return }
        try? vault.update { $0.settings.healthMood = true }
        await MoodSync.run(vault)
    }

    /// After a tap: the day's mood goes to Health, when the link is on. A mood taken off stays
    /// in Health as it was (nothing is deleted there).
    static func tapped(_ vault: Vault) {
        guard vault.contents?.settings.healthMood == true else { return }
        Task { await MoodSync.push(vault) }
    }
}
