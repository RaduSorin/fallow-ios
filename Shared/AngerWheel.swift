import Foundation

/// The anger wheel: small things that help an adult come back down when everything is too much.
/// It opens without Face ID, on the iPhone and the Apple Watch, so its slices live in the widget
/// snapshot, outside the vault. Changed slices come from the vault; the starter ones follow the
/// app's language.
enum AngerWheel {
    static let route = "wheel"
    static let maxSlices = 12

    static var starter: [String] {
        [
            String(localized: "A glass of water"),
            String(localized: "A breath of fresh air"),
            String(localized: "A short walk"),
            String(localized: "A square of chocolate"),
            String(localized: "Cold water on your wrists"),
            String(localized: "Name five things you can see"),
            String(localized: "Ten slow breaths"),
            String(localized: "Stretch your shoulders"),
            String(localized: "Put on one song"),
            String(localized: "Leave the room for five minutes"),
        ]
    }

    /// The slices to show: the person's own when there are any, else the starter ones.
    static func slices(_ own: [String]?) -> [String] {
        let clean = (own ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return clean.isEmpty ? starter : Array(clean.prefix(maxSlices))
    }

    /// Where a spin stops: a whole number of turns plus a random slice, never the same slice twice
    /// in a row when there is a choice. Returns the slice and the wheel's new angle in degrees.
    static func spin(from angle: Double, count: Int, avoiding last: Int?, random: (Int) -> Int = { Int.random(in: 0..<$0) }) -> (index: Int, angle: Double) {
        guard count > 0 else { return (0, angle) }
        var index = random(count)
        if count > 1, index == last { index = (index + 1) % count }
        let slice = 360.0 / Double(count)
        // The pointer is at the top: slice i sits under it when the wheel is turned back by its middle.
        let target = 360.0 - (Double(index) * slice + slice / 2)
        let current = angle.truncatingRemainder(dividingBy: 360)
        var turn = target - current
        if turn < 0 { turn += 360 }
        return (index, angle + 360 * 4 + turn)
    }
}
