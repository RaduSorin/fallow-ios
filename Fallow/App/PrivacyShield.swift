import SwiftUI
import UIKit

/// Covers Fallow whenever it is not the app in front, so the App Switcher's picture and a glance
/// over the shoulder show a leaf, never the journal. A window of its own sits above every sheet.
@MainActor
final class PrivacyShield {
    static let shared = PrivacyShield()

    private var window: UIWindow?

    func show() {
        guard window == nil, !UITesting.isOn,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState != .unattached }) else { return }
        let cover = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: PrivacyCover())
        host.view.backgroundColor = UIColor(named: "Paper")
        cover.rootViewController = host
        cover.windowLevel = .alert + 1
        cover.isHidden = false
        window = cover
    }

    func hide() {
        window?.isHidden = true
        window = nil
    }
}

private struct PrivacyCover: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "leaf")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.sage)
            Text(verbatim: "Fallow")
                .font(.notebookTitle(.title))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .accessibilityHidden(true)
    }
}
