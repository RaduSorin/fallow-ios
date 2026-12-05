import AppIntents
import Foundation
import WidgetKit

/// Opens Fallow on tonight's Friday exercise (after Face ID).
struct StartExerciseIntent: AppIntent {
    static let title: LocalizedStringResource = "Start tonight's exercise"
    static var description: IntentDescription { IntentDescription("Opens Fallow on tonight's Friday exercise.") }

    // iOS refuses to open the app's own fallow:// link from Spotlight and Siri ("launch is
    // prohibited"), so the intent opens Fallow itself and leaves the screen to show.
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        PendingRoute.set("friday")
        return .result()
    }
}

/// Opens Fallow on a new note (after Face ID).
struct WriteNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Write in Fallow"
    static var description: IntentDescription { IntentDescription("Opens Fallow on a new note.") }

    // iOS refuses to open the app's own fallow:// link from Spotlight and Siri ("launch is
    // prohibited"), so the intent opens Fallow itself and leaves the screen to show.
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        PendingRoute.set("note")
        return .result()
    }
}

/// Opens Fallow on the worry list (after Face ID).
struct WorryListIntent: AppIntent {
    static let title: LocalizedStringResource = "Open the worry list"
    static var description: IntentDescription { IntentDescription("Opens Fallow on the worry list: stone and clay.") }

    // iOS refuses to open the app's own fallow:// link from Spotlight and Siri ("launch is
    // prohibited"), so the intent opens Fallow itself and leaves the screen to show.
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        PendingRoute.set("worry")
        return .result()
    }
}

/// Opens "Two minutes" of breathing straight away, without Face ID.
struct TwoMinutesIntent: AppIntent {
    static let title: LocalizedStringResource = "Two minutes"
    static var description: IntentDescription { IntentDescription("Two minutes of breathing for a hard moment. No Face ID needed.") }
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        PendingRoute.set("pause")
        return .result()
    }
}

/// Opens the anger wheel straight away, without Face ID.
struct AngerWheelIntent: AppIntent {
    static let title: LocalizedStringResource = "Anger wheel"
    static var description: IntentDescription { IntentDescription("Spin for one small thing that helps when everything is too much. No Face ID needed.") }
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        PendingRoute.set(AngerWheel.route)
        return .result()
    }
}

/// Opens Fallow on the Claude tab (after Face ID).
struct TalkToClaudeIntent: AppIntent {
    static let title: LocalizedStringResource = "Talk to Claude"
    static var description: IntentDescription { IntentDescription("Opens the conversation with Claude in Fallow.") }
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        PendingRoute.set("claude")
        return .result()
    }
}

/// The mood buttons in the widget: how today feels, without opening Fallow. Sealed in the inbox.
struct SetMoodIntent: AppIntent {
    static let title: LocalizedStringResource = "How today feels"
    static let isDiscoverable = false

    @Parameter(title: "Mood")
    var value: Int

    @Parameter(title: "Day")
    var day: String

    init() {}

    init(value: Int, day: String) {
        self.value = value
        self.day = day
    }

    func perform() async throws -> some IntentResult {
        try Inbox.post(.mood(value, day: day))
        if var snapshot = SharedStore.readSnapshot() {
            snapshot.mood = value
            snapshot.moodDay = day
            SharedStore.write(snapshot)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// The rhythm button in the widget: marks a rhythm kept (or not) without opening Fallow.
/// The change goes into the sealed inbox; the vault takes it in at the next Face ID.
struct ToggleRhythmIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark a rhythm"
    static let isDiscoverable = false

    @Parameter(title: "Rhythm")
    var rhythmID: String

    @Parameter(title: "Day")
    var day: String

    init() {}

    init(rhythmID: String, day: String) {
        self.rhythmID = rhythmID
        self.day = day
    }

    func perform() async throws -> some IntentResult {
        guard var snapshot = SharedStore.readSnapshot() else { return .result() }
        let done = !snapshot.done(on: day).contains(rhythmID)
        try Inbox.post(.rhythm(rhythmID, done: done, day: day))
        snapshot.set(rhythmID, done: done, on: day)
        SharedStore.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
