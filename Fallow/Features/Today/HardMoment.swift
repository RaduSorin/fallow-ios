import SwiftUI
import TipKit

/// The tile for a hard moment. On a day tapped Hard it moves up under the intention and grows.
struct HardMomentTile: View {
    var prominent = false
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Group {
                if prominent {
                    HStack(spacing: 14) {
                        HardMomentIcon().frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("A hard day?")
                                .font(.notebookTitle(.title3))
                            Text("Tell Fallow what you feel and do one small thing.")
                                .font(.subheadline)
                                .foregroundStyle(HardMoment.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(HardMoment.inkSoft)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HardMoment.tile, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(HardMoment.border))
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HardMomentIcon().frame(width: 36, height: 36)
                        Spacer(minLength: 0)
                        Text("A hard moment?")
                            .font(.subheadline.weight(.semibold))
                        Text("Breathe, the wheel, worries")
                            .font(.caption)
                            .foregroundStyle(HardMoment.inkSoft)
                    }
                    .tileStyle(background: HardMoment.tile, border: HardMoment.border)
                }
            }
            .foregroundStyle(HardMoment.ink)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.hard")
        .sheet(isPresented: $showing) {
            HardMomentSheet()
        }
    }
}

enum HardMoment {
    static let tile = Color(red: 0xE9 / 255, green: 0xE4 / 255, blue: 0xF1 / 255)
    static let border = Color(red: 0xD5 / 255, green: 0xCD / 255, blue: 0xE4 / 255)
    static let ink = Color(red: 0x2E / 255, green: 0x26 / 255, blue: 0x40 / 255)
    static let inkSoft = Color(red: 0x4A / 255, green: 0x3F / 255, blue: 0x60 / 255)
    static let accent = Color(red: 0x5B / 255, green: 0x4C / 255, blue: 0x7A / 255)
}

/// Two rings and a dot that breathe slowly (still with Reduce Motion).
private struct HardMomentIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        ZStack {
            Circle().strokeBorder(HardMoment.accent, lineWidth: 2)
            Circle().strokeBorder(HardMoment.accent, lineWidth: 2)
                .scaleEffect(breathe ? 0.62 : 0.45)
            Circle().fill(HardMoment.accent).scaleEffect(0.16)
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

/// "What do you feel now?": four coloured tiles, each leading to one thing to do; a card to
/// draw when you do not know; the way to Two minutes from anywhere.
struct HardMomentSheet: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var worrying = false
    @State private var boxOpen = false
    @State private var grounding = false
    @State private var heart = false
    @State private var card: String?
    @State private var draws = 0

    private enum Feeling: CaseIterable, Identifiable {
        case anger, worry, overwhelm, sadness
        var id: Self { self }
    }

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("What do you feel now?")
                        .font(.notebookTitle(.title))
                        .foregroundStyle(HardMoment.ink)
                    Text("Pick one, and Fallow gives you one thing to do.")
                        .font(.subheadline)
                        .foregroundStyle(HardMoment.inkSoft)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(Feeling.allCases) { feeling in
                            tile(feeling)
                        }
                    }
                    HStack(spacing: 10) {
                        shortTool(symbol: "eye", title: Text(verbatim: "5-4-3-2-1"), text: Text("Back to the room through your senses"), id: "hard.grounding") {
                            grounding = true
                        }
                        shortTool(symbol: "heart", title: Text("Hand on heart"), text: Text("Thirty seconds of kindness"), id: "hard.heart") {
                            heart = true
                        }
                    }
                    drawCard
                    HintView(TwoMinutesHint())
                    let week = vault.contents?.pausesThisWeek() ?? []
                    if !week.isEmpty {
                        Text("Two minutes this week: \(week.count)")
                            .font(.footnote)
                            .foregroundStyle(HardMoment.inkSoft)
                    }
                }
                .padding(20)
            }
            .background(Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xF8 / 255))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Close") }
                }
            }
        }
        .sheet(isPresented: $worrying) {
            WorryListView()
        }
        .sheet(isPresented: $boxOpen) {
            CareBoxView()
        }
        .sheet(isPresented: $grounding) {
            GroundingView()
        }
        .sheet(isPresented: $heart) {
            HandOnHeartView()
        }
    }

    /// One of the short tools under the feelings: a white tile with an icon.
    private func shortTool(symbol: String, title: Text, text: Text, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(HardMoment.accent)
                title
                    .font(.subheadline.weight(.semibold))
                text
                    .font(.caption)
                    .foregroundStyle(HardMoment.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(HardMoment.ink)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(HardMoment.border))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var hasBox: Bool {
        guard let box = vault.contents?.needsBook.box else { return false }
        return !box.isEmpty
    }

    private func tile(_ feeling: Feeling) -> some View {
        let (ground, ink): (Color, Color) = switch feeling {
        case .anger: (Color(red: 0xF5 / 255, green: 0xD9 / 255, blue: 0xD3 / 255), Color(red: 0x5E / 255, green: 0x1F / 255, blue: 0x18 / 255))
        case .worry: (Color(red: 0xDC / 255, green: 0xE6 / 255, blue: 0xF2 / 255), Color(red: 0x1E / 255, green: 0x33 / 255, blue: 0x50 / 255))
        case .overwhelm: (Color(red: 0xE3 / 255, green: 0xEA / 255, blue: 0xD8 / 255), Color(red: 0x2A / 255, green: 0x40 / 255, blue: 0x26 / 255))
        case .sadness: (Color(red: 0xF1 / 255, green: 0xE6 / 255, blue: 0xCF / 255), Color(red: 0x4D / 255, green: 0x38 / 255, blue: 0x16 / 255))
        }
        return Button {
            act(feeling)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: symbol(feeling))
                    .font(.title3)
                Spacer(minLength: 0)
                Group {
                    switch feeling {
                    case .anger: Text("Anger")
                    case .worry: Text("Worry")
                    case .overwhelm: Text("Too much")
                    case .sadness: Text("Sadness")
                    }
                }
                .font(.headline)
                Group {
                    switch feeling {
                    case .anger: Text("Spin the anger wheel")
                    case .worry: Text("Stone or clay: the worry list")
                    case .overwhelm: Text("Breathe for two minutes")
                    case .sadness:
                        if hasBox { Text("Open your box for a hard day") } else { Text("Draw a small gift") }
                    }
                }
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ink)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
            .background(ground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("feeling.\(String(describing: feeling))")
    }

    private func symbol(_ feeling: Feeling) -> String {
        switch feeling {
        case .anger: "flame"
        case .worry: "cloud.rain"
        case .overwhelm: "wind"
        case .sadness: "drop"
        }
    }

    private func act(_ feeling: Feeling) {
        switch feeling {
        case .anger:
            dismiss()
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                WheelCenter.shared.isShowing = true
            }
        case .worry:
            worrying = true
        case .overwhelm:
            TwoMinutesHint().invalidate(reason: .actionPerformed)
            dismiss()
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                PauseCenter.shared.isShowing = true
            }
        case .sadness:
            if hasBox { boxOpen = true } else { draw() }
        }
    }

    /// The card drawn at random: a small gesture from the wheel, your gifts or a few of Fallow's.
    private var drawCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: draw) {
                HStack(spacing: 12) {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.title2)
                        .foregroundStyle(HardMoment.accent)
                        .rotationEffect(.degrees(Double(draws % 2) * 8))
                    VStack(alignment: .leading, spacing: 2) {
                        if card == nil { Text("I don't know. Draw a card.") } else { Text("Another card") }
                        Text("One small thing, at random.")
                            .font(.caption)
                            .foregroundStyle(HardMoment.inkSoft)
                    }
                    .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(HardMoment.ink)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(HardMoment.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: draws)
            .accessibilityIdentifier("hard.draw")
            if let card {
                Text(card)
                    .font(.notebookTitle(.title3))
                    .foregroundStyle(HardMoment.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Letter.paper, in: RoundedRectangle(cornerRadius: 14))
                    .shadow(color: HardMoment.ink.opacity(0.12), radius: 8, y: 3)
                    .id(draws)
                    .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
            }
        }
    }

    private func draw() {
        let pool = HardMoment.cards(wheel: AngerWheel.slices(vault.contents?.wheel), gifts: vault.contents?.needsBook.allGifts.map(\.title) ?? [])
        var next = pool.randomElement()
        if pool.count > 1 { while next == card { next = pool.randomElement() } }
        withAnimation(.spring(duration: 0.45)) {
            card = next
            draws += 1
        }
    }
}

extension HardMoment {
    /// Small gestures of Fallow's own, in the app's language.
    static var gestures: [String] {
        [
            String(localized: "Drink a glass of water, slowly."),
            String(localized: "Name five things you see, four you can touch, three you hear."),
            String(localized: "Put a hand on your heart and breathe out longer than in."),
            String(localized: "Open a window or step outside for one minute."),
            String(localized: "Write one sentence about what you feel, then close the notebook."),
            String(localized: "Wash your hands in warm water and feel it."),
        ]
    }

    /// The deck: Fallow's gestures, the wheel's slices and the titles of your gifts, once each.
    static func cards(wheel: [String], gifts: [String]) -> [String] {
        var seen = Set<String>()
        return (gestures + wheel + gifts).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
