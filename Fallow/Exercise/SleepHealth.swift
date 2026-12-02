import Foundation
import HealthKit

/// Reads only when sleep began, from Apple Health, to tick a sleep rhythm. Nothing else is read,
/// and nothing about sleep is written.
enum SleepHealth {
    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static var sleep: HKCategoryType { HKCategoryType(.sleepAnalysis) }

    /// Shows Apple's permission sheet the first time. iOS never says whether reading was
    /// allowed, so this only tells whether the sheet could be shown.
    static func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await HKHealthStore().requestAuthorization(toShare: [], read: [sleep])
            return true
        } catch {
            return false
        }
    }

    /// The nights of the last two weeks: the earliest start of sleep for each.
    static func recentNights(now: Date = .now, calendar: Calendar = .current) async -> [String: Int] {
        guard isAvailable,
              let from = calendar.date(byAdding: .day, value: -15, to: calendar.startOfDay(for: now)) else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: sleep, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: HKHealthStore()) else { return [:] }
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let starts = samples.filter { asleep.contains($0.value) }.map(\.startDate)
        // Tonight is not over: only nights that began before today's evening.
        let today = DayKey.string(now, calendar: calendar)
        return SleepNight.nights(from: starts, calendar: calendar).filter { $0.key < today }
    }
}

/// Brings last nights from Health into the vault, when a rhythm asks for it.
@MainActor
enum SleepSync {
    static func run(_ vault: Vault) async {
        guard let contents = vault.contents, contents.settings.healthSleep, contents.sleepRhythm != nil else { return }
        let nights = await SleepHealth.recentNights()
        guard !nights.isEmpty else { return }
        var copy = vault.contents
        guard copy?.applySleep(nights) == true else { return }
        try? vault.update { _ = $0.applySleep(nights) }
    }
}
