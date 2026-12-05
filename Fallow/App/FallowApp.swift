import SwiftUI
import Combine
import UIKit
import WidgetKit

@main
struct FallowApp: App {
    @State private var vault: Vault
    @State private var backup: Backup
    @State private var run: ExerciseRun
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Theme.applyBarAppearance()
        ExerciseRun.endLeftovers()
        Hints.configure()
        let testing = UITesting.isOn
        let vault = testing ? UITesting.vault() : Vault.live()
        let backup = testing ? UITesting.backup() : Backup.live()
        let run = ExerciseRun()
        // The Apple Watch mirrors the running exercise and can rate the feeling before and after.
        run.onWatchChange = { WatchBridge.shared.setExercise($0) }
        WatchBridge.shared.onFeeling = { feeling in
            Task { @MainActor in run.rate(session: feeling.session, before: feeling.before, after: feeling.after) }
        }
        vault.onChange = { contents in
            Task { @MainActor in
                backup.schedule(contents)
                SharedBridge.publish(contents)
                run.showStepsOnWatch = contents.settings.watchExerciseSteps
            }
            guard !testing else { return }
            Task.detached {
                // The permission prompt shows only the first time.
                await ReminderScheduler.requestPermission()
                await ReminderScheduler.reschedule(contents)
            }
        }
        vault.onErase = {
            // Nothing of the old journal may keep showing: reminders, widgets, the Claude sign-in.
            guard !testing else { return }
            CoachClient.live().signOut()
            WidgetCenter.shared.reloadAllTimelines()
            // The watch forgets its copy too (the App Group is already empty).
            WatchBridge.shared.sendCurrent()
            Task.detached { await ReminderScheduler.removeAll() }
        }
        _vault = State(initialValue: vault)
        _backup = State(initialValue: backup)
        _run = State(initialValue: run)
    }

    /// A Siri, Spotlight or Control Center action that opened Fallow on a screen.
    private func takePendingRoute() {
        guard let raw = PendingRoute.take() else { return }
        open(raw)
    }

    /// "pause" opens "Two minutes" and "wheel" the anger wheel at once, over the lock screen;
    /// the rest wait for Face ID.
    private func open(_ route: String) {
        if route == PauseCenter.route {
            PauseCenter.shared.isShowing = true
        } else if route == AngerWheel.route {
            WheelCenter.shared.isShowing = true
        } else if let route = AppRoute(rawValue: route) {
            Router.shared.pending = route
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(vault)
                .environment(backup)
                .environment(run)
                .environment(Router.shared)
                .onOpenURL { url in
                    guard url.scheme == FallowLink.scheme, let host = url.host() else { return }
                    open(host)
                }
                .onReceive(NotificationCenter.default.publisher(for: PendingRoute.didChange).receive(on: RunLoop.main)) { _ in
                    takePendingRoute()
                }
                .tint(Theme.moss)
                .foregroundStyle(Theme.ink)
                .fullScreenCover(isPresented: Bindable(WheelCenter.shared).isShowing) {
                    WheelView()
                        .environment(vault)
                        .tint(Theme.moss)
                        .foregroundStyle(Theme.ink)
                }
                .fullScreenCover(isPresented: Bindable(PauseCenter.shared).isShowing) {
                    PauseView()
                        .environment(vault)
                        .tint(Theme.moss)
                        .foregroundStyle(Theme.ink)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // The App Switcher shows a leaf, not the journal.
            if phase == .active { PrivacyShield.shared.hide() } else { PrivacyShield.shared.show() }
            // Lock as soon as the app leaves the screen.
            if phase == .background {
                vault.lock()
                // Ask iOS for a few seconds, so the last change still reaches iCloud
                // before the app is suspended.
                let work = BackgroundWork.begin("Fallow backup")
                Task {
                    await backup.flush()
                    work.end()
                }
            }
            if phase == .active {
                SeasonalIcon.apply()
                takePendingRoute()
            }
        }
    }
}

/// A little time in the background (iOS ends it on its own after about 30 seconds).
@MainActor
final class BackgroundWork {
    private var id: UIBackgroundTaskIdentifier = .invalid

    static func begin(_ name: String) -> BackgroundWork {
        let work = BackgroundWork()
        work.id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak work] in
            MainActor.assumeIsolated { work?.end() }
        }
        return work
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
