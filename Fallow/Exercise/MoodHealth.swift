import Foundation
import HealthKit

/// How the day felt, shared with Apple Health as State of Mind (a daily mood): one tap on Today
/// is written there, and days logged in Health (the Health app, Mindfulness on the Apple Watch)
/// fill the days Fallow has nothing for. Nothing else is read or written.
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

    /// Replaces what Fallow wrote for that day with the new mood, or only removes it when the
    /// mood was taken off.
    static func write(_ mood: DayMood?, on date: Date, calendar: Calendar = .current) async {
        guard isAvailable else { return }
        let store = HKHealthStore()
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        let ours = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: start, end: end),
        ])
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            store.deleteObjects(of: type, predicate: ours) { _, _, _ in done.resume() }
        }
        guard let mood else { return }
        let sample = HKStateOfMind(date: date, kind: .dailyMood, valence: valence(mood), labels: [], associations: [])
        try? await store.save(sample)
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

/// Brings the last month of moods from Health into the vault, when the person turned it on.
@MainActor
enum MoodSync {
    static func run(_ vault: Vault) async {
        guard vault.contents?.settings.healthMood == true else { return }
        let days = await MoodHealth.recentDays()
        guard !days.isEmpty else { return }
        var copy = vault.contents
        guard copy?.applyHealthMoods(days) == true else { return }
        try? vault.update { _ = $0.applyHealthMoods(days) }
    }
}

/// Turns the Health link on: Apple's sheet, then today's mood goes to Health and the last
/// month comes back from it.
@MainActor
enum MoodHealthSwitch {
    static func turnOn(_ vault: Vault) async {
        guard await MoodHealth.requestAccess() else { return }
        try? vault.update { $0.settings.healthMood = true }
        let todayKey = DayKey.string(.now)
        if let mood = vault.contents?.mood(on: todayKey) {
            await MoodHealth.write(mood, on: .now)
        }
        await MoodSync.run(vault)
    }

    /// After a tap on Today: the day's mood (or none) goes to Health, when the link is on.
    static func tapped(_ vault: Vault) {
        guard vault.contents?.settings.healthMood == true else { return }
        let mood = vault.contents?.mood(on: DayKey.string(.now))
        Task { await MoodHealth.write(mood, on: .now) }
    }
}
