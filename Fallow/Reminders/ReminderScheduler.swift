import Foundation
import UserNotifications

/// Puts the planned reminders on the phone. Nothing about them leaves the device.
enum ReminderScheduler {
    static let prefix = "fallow."

    /// Asks once for permission. Returns whether reminders may show.
    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Replaces every Fallow reminder with the ones the plan wants now.
    static func reschedule(_ contents: VaultContents, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let planned = ReminderPlan.reminders(for: contents, now: now)
        // Only the ones no longer wanted go; the rest are replaced in place (same identifier),
        // so there is no moment with no reminders at all.
        let wanted = Set(planned.map { prefix + $0.id })
        let pending = await center.pendingNotificationRequests()
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !wanted.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        for reminder in planned {
            let content = UNMutableNotificationContent()
            content.title = String(localized: title(for: reminder.kind))
            content.body = String(localized: body(for: reminder.kind))
            content.sound = .default
            content.threadIdentifier = "fallow"
            if let category = category(for: reminder.kind) { content.categoryIdentifier = category.rawValue }
            content.userInfo = [AppRoute.key: AppRoute(reminder: reminder.kind).rawValue]
            let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.components, repeats: reminder.repeats)
            let request = UNNotificationRequest(identifier: prefix + reminder.id, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    /// "Erase everything": no reminder, waiting or already shown, is left behind.
    static func removeAll() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let shown = await center.deliveredNotifications().map(\.request.identifier)
        let ours = (pending + shown).filter {
            $0.hasPrefix(prefix) || $0.hasPrefix(ReminderActions.snoozePrefix) || $0 == ExerciseBell.identifier
        }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        center.removeDeliveredNotifications(withIdentifiers: ours)
    }

    /// The buttons a reminder shows, on the iPhone and the Apple Watch. A free Friday needs none.
    static func category(for kind: PlannedReminder.Kind) -> ReminderActions.Category? {
        switch kind {
        case .evening: .line
        case .morning, .worry, .reflection, .gift, .promise, .yearly, .yearlyAhead: .later
        case .friday: .friday
        case .freeFriday: nil
        }
    }

    static func title(for kind: PlannedReminder.Kind) -> LocalizedStringResource {
        switch kind {
        case .morning: "Good morning"
        case .evening: "A quiet minute"
        case .friday, .freeFriday: "Friday evening"
        case .worry: "Monday worry list"
        case .reflection: "A new month"
        case .gift: "A gift for you"
        case .promise: "A promise to yourself"
        case .yearly, .yearlyAhead: "Once a year"
        }
    }

    static func body(for kind: PlannedReminder.Kind) -> LocalizedStringResource {
        switch kind {
        case .morning: "Your intention for the month is waiting."
        case .evening: "How did today go? A line is enough."
        case .friday: "Tonight's exercise is ready when you are."
        case .freeFriday: "Tonight is free. Rest counts too."
        case .worry: "Sort what weighs on you into stone and clay."
        case .reflection: "Look back on last month and choose the next intention."
        case .gift: "Today's gift is ready in Fallow."
        case .promise: "This month's promise is waiting for a day."
        case .yearly: "Today is the day you keep for yourself every year."
        case .yearlyAhead: "Your yearly gift to yourself is coming soon. Make room for it."
        }
    }
}

/// Puts reminders on the phone one plan at a time. Every change to the vault asks for a new plan;
/// changes close together (typing, several taps) wait a moment and only the newest plan is
/// applied, so two runs never overlap and leave an old reminder behind.
actor ReminderQueue {
    static let shared = ReminderQueue()

    private var latest: VaultContents?
    private var running = false
    private var asked = false
    private let pause: Duration

    init(pause: Duration = .milliseconds(500)) {
        self.pause = pause
    }

    func submit(_ contents: VaultContents) async {
        latest = contents
        guard !running else { return }
        running = true
        defer { running = false }
        if !asked {
            asked = true
            // The permission prompt shows only the first time.
            await ReminderScheduler.requestPermission()
        }
        try? await Task.sleep(for: pause)
        while let next = latest {
            latest = nil
            await ReminderScheduler.reschedule(next)
        }
    }

    /// "Erase everything": waits for a run in progress, then takes every reminder off.
    func removeAll() async {
        latest = nil
        while running { try? await Task.sleep(for: .milliseconds(100)) }
        await ReminderScheduler.removeAll()
    }
}
