import SwiftUI
import UIKit

/// "Field notebook" identity: pale sage paper, ink green, botanical serif titles.
/// Every colour has a light and a dark variant in the asset catalog.
enum Theme {
    static let paper = Color("Paper")
    static let card = Color("Card")
    static let cardBorder = Color("CardBorder")
    static let ink = Color("Ink")
    static let inkMuted = Color("InkMuted")
    static let sage = Color("Sage")
    static let moss = Color("Moss")

    /// Navigation and tab bars use the paper colour and serif titles.
    /// Called once at launch, before the first view is drawn.
    @MainActor
    static func applyBarAppearance() {
        let ink = UIColor(named: "Ink") ?? .label
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        // On iOS 26 a bar background colour is drawn over the large title, which leaves an empty
        // band at the top of every tab until you scroll. There the bar stays clear (the page
        // behind it is already paper) and iOS fades content under it with its own edge effect.
        if #unavailable(iOS 26.0) {
            nav.backgroundColor = UIColor(named: "Paper")
        }
        nav.largeTitleTextAttributes = [.font: serifFont(.largeTitle), .foregroundColor: ink]
        nav.titleTextAttributes = [.font: serifFont(.headline), .foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(named: "Paper")
        tab.shadowColor = UIColor(named: "CardBorder")
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }

    /// The system serif (New York), scaled with Dynamic Type.
    private static func serifFont(_ style: UIFont.TextStyle) -> UIFont {
        let base = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style)
        let serif = base.withDesign(.serif) ?? base
        return UIFont(descriptor: serif, size: 0)
    }
}

extension Font {
    /// Serif title, like a heading in a botanist's notebook.
    static func notebookTitle(_ style: Font.TextStyle = .largeTitle) -> Font {
        .system(style, design: .serif)
    }

    /// Small monospaced label, like a specimen tag.
    static let specimenLabel = Font.system(.caption2, design: .monospaced).weight(.medium)
}

/// A card on the notebook page: lighter paper with a thin border.
struct NotebookCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.cardBorder))
    }
}

/// Uppercase specimen-tag label.
struct SpecimenLabel: View {
    let text: LocalizedStringResource

    var body: some View {
        Text(text)
            .font(.specimenLabel)
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(Theme.inkMuted)
    }
}

extension Text {
    /// The specimen-tag look for text that is not a fixed string (a month name, a date).
    func specimen() -> some View {
        self.font(.specimenLabel)
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(Theme.inkMuted)
    }
}

/// The month intention, set like a handwritten line with a sage rule beside it.
struct IntentionLine: View {
    let text: String
    var sign: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.notebookTitle(.title2).italic())
                .foregroundStyle(Theme.moss)
                .fixedSize(horizontal: false, vertical: true)
            if let sign, !sign.isEmpty {
                Text("The sign: \(sign)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.sage).frame(width: 2)
        }
    }
}

// MARK: - Buttons

// Three kinds of buttons, so a button never looks like plain text:
// - `.fallowPrimary`: the one main action of a card or a screen, a filled capsule.
// - `.fallowSecondary`: other actions done in place or in a sheet, a light green capsule.
//   With `.controlSize(.small)` it becomes a chip for a card's header.
// - `.fallowRow`: anything that opens a new page, a full-width row with a chevron, like Settings.
// Icons are SF Symbols, monochrome, in the button's own colour. Text-only buttons stay only where
// iOS uses them too: toolbars, alerts, menus and Form lists.

extension Theme {
    /// Text and icons on a filled moss button: white in light mode, dark paper in dark mode
    /// (white on the light dark-mode moss is too faint).
    static let onMoss = Color("OnMoss")
    /// What the person wrote to Claude: a deeper, fuller green than moss, easy to follow.
    static let letter = Color("Letter")
}

struct FallowPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration)
    }

    private struct StyledButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            configuration.label
                .font(.body.weight(.semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(Theme.onMoss)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18)
                .padding(.vertical, controlSize == .large ? 14 : 10)
                .frame(minHeight: 44)
                .background(Theme.moss, in: Capsule())
                .contentShape(Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
        }
    }
}

struct FallowSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration)
    }

    private struct StyledButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        private var isSmall: Bool { controlSize == .small || controlSize == .mini }

        var body: some View {
            configuration.label
                .font(isSmall ? .footnote.weight(.semibold) : .callout.weight(.semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(Theme.moss)
                .multilineTextAlignment(.center)
                .padding(.horizontal, isSmall ? 10 : 14)
                .padding(.vertical, isSmall ? 5 : 9)
                .background(Theme.moss.opacity(configuration.isPressed ? 0.24 : 0.13), in: Capsule())
                // The capsule can be smaller than a finger; the tap area stays at least 44 points.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.4)
        }
    }
}

struct FallowRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
                .labelStyle(FallowRowLabelStyle())
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkMuted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.cardBorder).frame(height: 1)
        }
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

/// A row's icon in moss, in a fixed column so the titles line up.
private struct FallowRowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(Theme.moss)
                .frame(minWidth: 24)
            configuration.title
        }
    }
}

extension ButtonStyle where Self == FallowPrimaryButtonStyle {
    static var fallowPrimary: FallowPrimaryButtonStyle { .init() }
}

extension ButtonStyle where Self == FallowSecondaryButtonStyle {
    static var fallowSecondary: FallowSecondaryButtonStyle { .init() }
}

extension ButtonStyle where Self == FallowRowButtonStyle {
    static var fallowRow: FallowRowButtonStyle { .init() }
}
