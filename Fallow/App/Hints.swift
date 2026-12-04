import SwiftUI
import TipKit

/// Short hints for what is not obvious at first sight. Each shows once, inline on its screen,
/// and goes away when closed or when the person uses the feature. "Show hints again" in Me brings
/// them all back the next time Fallow opens.
enum Hints {
    private static let resetKey = "hints.resetOnNextLaunch"

    /// Called once when the app starts.
    static func configure() {
        if UITesting.isOn {
            Tips.hideAllTipsForTesting()
        }
        if UserDefaults.standard.bool(forKey: resetKey) {
            // TipKit can forget only before it is configured.
            try? Tips.resetDatastore()
            UserDefaults.standard.removeObject(forKey: resetKey)
        }
        try? Tips.configure([.displayFrequency(.immediate)])
    }

    static func showAgainOnNextLaunch() {
        UserDefaults.standard.set(true, forKey: resetKey)
    }

    static var willShowAgain: Bool { UserDefaults.standard.bool(forKey: resetKey) }
}

/// A hint in Fallow's colours: a card of its own on a notebook page, or, in a list or form
/// (`inList`), a plain row of the section it sits in, so it never draws a card over its rows.
struct HintView<Hint: Tip>: View {
    let hint: Hint
    var inList = false

    init(_ hint: Hint, inList: Bool = false) {
        self.hint = hint
        self.inList = inList
    }

    var body: some View {
        TipView(hint)
            .tipBackground(inList ? Color.clear : Theme.card)
            .tint(Theme.moss)
    }
}

// MARK: Today

struct MoodHint: Tip {
    var title: Text { Text("A widget for how the day feels") }
    var message: Text? { Text("Add the Fallow mood widget to the Home Screen or the Lock Screen and tap a face without opening the app.") }
    var image: Image? { Image(systemName: "face.smiling") }
}

struct SleepHint: Tip {
    var title: Text { Text("Sleep from Apple Health") }
    var message: Text? { Text("Edit your rhythms and turn on sleep for one of them. Fallow ticks it on the mornings you fell asleep in time, and reads nothing else.") }
    var image: Image? { Image(systemName: "moon.zzz") }
}

struct TwoMinutesHint: Tip {
    var title: Text { Text("Two minutes from anywhere") }
    var message: Text? { Text("Add the button to Control Center or the Lock Screen, ask Siri for two minutes in Fallow, or double tap on the Apple Watch. It opens without Face ID.") }
    var image: Image? { Image(systemName: "wind") }
}

// MARK: Claude

struct ClaudeSiriHint: Tip {
    var title: Text { Text("Talk with Siri") }
    var message: Text? { Text("Say “Talk to Claude in Fallow” to open this conversation. The keyboard's microphone lets you speak instead of typing.") }
    var image: Image? { Image(systemName: "mic") }
}

struct ClaudeHoldHint: Tip {
    var title: Text { Text("Keep what Claude says") }
    var message: Text? { Text("Touch and hold an answer to keep it in your journal, add it to what Claude knows about you, or copy it.") }
    var image: Image? { Image(systemName: "hand.tap") }
}

// MARK: Month, journal, notes, backup

struct YearHint: Tip {
    var title: Text { Text("Your year in one page") }
    var message: Text? { Text("Each month with its intention and plant, the Fridays and what helped most. From mid-December it waits at the top of Month, and you can share it as an image.") }
    var image: Image? { Image(systemName: "book") }
}

struct SearchHint: Tip {
    var title: Text { Text("Search every note") }
    var message: Text? { Text("Search in Journal finds any word in your notes, the Fridays and the letters included.") }
    var image: Image? { Image(systemName: "magnifyingglass") }
}

struct PhotosHint: Tip {
    var title: Text { Text("Photos stay locked") }
    var message: Text? { Text("Up to four per note. They are encrypted with your journal and travel in the .fallow file.") }
    var image: Image? { Image(systemName: "lock") }
}

struct TransferHint: Tip {
    var title: Text { Text("Moving to a new iPhone") }
    var message: Text? { Text("A .fallow file holds everything, photos included, locked with a passphrase you choose. Open it in Fallow on the other iPhone.") }
    var image: Image? { Image(systemName: "iphone.and.arrow.forward") }
}
