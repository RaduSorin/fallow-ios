import Foundation

/// How long Fallow stays open after it leaves the screen. Kept outside the vault (it is needed
/// before Face ID) and holds nothing private. While the time runs, the key stays in memory only;
/// if iOS closes the app meanwhile, it is gone anyway.
enum LockDelay: Int, CaseIterable, Identifiable, Sendable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300

    static let key = "fallow.lockDelay"

    var id: Int { rawValue }

    static var current: LockDelay {
        LockDelay(rawValue: UserDefaults.standard.integer(forKey: key)) ?? .immediately
    }

    var label: LocalizedStringResource {
        switch self {
        case .immediately: "Immediately"
        case .oneMinute: "After 1 minute"
        case .fiveMinutes: "After 5 minutes"
        }
    }

    /// Whether Fallow must lock on coming back, after being away since `leftAt`.
    func shouldLock(leftAt: Date?, now: Date = .now) -> Bool {
        guard let leftAt else { return false }
        return now.timeIntervalSince(leftAt) >= TimeInterval(rawValue)
    }
}
