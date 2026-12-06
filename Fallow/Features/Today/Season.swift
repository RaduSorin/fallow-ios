import SwiftUI

/// The season Today dresses in: the colour of the intention card and what falls on it.
/// Chosen from the date only. Off in Me › Seasons, and still when Reduce Motion is on.
enum Season: String, Sendable, CaseIterable {
    case christmas, winter, spring, summer, autumn

    static let settingKey = "fallow.seasonTheme"

    static func of(_ date: Date, calendar: Calendar = .current) -> Season {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        switch month {
        case 12 where day <= 26: return .christmas
        case 12, 1, 2: return .winter
        case 3, 4, 5: return .spring
        case 6, 7, 8: return .summer
        default: return .autumn
        }
    }

    /// The intention card's ground. Light text on it stays above 7:1.
    var ground: Color {
        switch self {
        case .christmas: Color(red: 0x2F / 255, green: 0x4A / 255, blue: 0x2C / 255)
        case .winter: Color(red: 0x2C / 255, green: 0x40 / 255, blue: 0x55 / 255)
        case .spring: Color(red: 0x3E / 255, green: 0x5B / 255, blue: 0x3A / 255)
        case .summer: Color(red: 0x2E / 255, green: 0x4B / 255, blue: 0x4A / 255)
        case .autumn: Color(red: 0x5A / 255, green: 0x3E / 255, blue: 0x28 / 255)
        }
    }

    /// Plain moss when the person turned seasons off.
    static let plainGround = Color(red: 0x34 / 255, green: 0x50 / 255, blue: 0x2F / 255)

    /// What falls on the card.
    var particle: SeasonParticles.Kind {
        switch self {
        case .christmas, .winter: .snow
        case .spring: .petals
        case .summer: .fireflies
        case .autumn: .leaves
        }
    }

    /// The small symbol in the card's corner.
    var symbol: String {
        switch self {
        case .christmas: "star.fill"
        case .winter: "snowflake"
        case .spring: "camera.macro"
        case .summer: "sun.max"
        case .autumn: "leaf"
        }
    }
}

/// Light snow, petals, fireflies or leaves, drawn in one Canvas. Still with Reduce Motion.
struct SeasonParticles: View {
    enum Kind: Sendable { case snow, petals, fireflies, leaves }

    let kind: Kind
    var count = 26
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                for index in 0..<count {
                    draw(index, time: time, in: &context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ index: Int, time: Double, in context: inout GraphicsContext, size: CGSize) {
        // A fixed scatter per index, so the picture is the same with Reduce Motion.
        let seed = Double(index) * 12.9898
        let x0 = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1).magnitude
        let y0 = (sin(seed * 1.7) * 24634.6345).truncatingRemainder(dividingBy: 1).magnitude
        let speed = 10 + 14 * x0
        let radius = 1.4 + 2.2 * y0
        let fall = (y0 * size.height + time * speed).truncatingRemainder(dividingBy: size.height + 20) - 10
        let sway = sin(time * 0.6 + seed) * 8
        let point = CGPoint(x: x0 * size.width + sway, y: fall)
        switch kind {
        case .snow:
            let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.55 + 0.3 * x0)))
        case .petals:
            let rect = CGRect(x: point.x - radius, y: point.y - radius / 2, width: radius * 2.4, height: radius * 1.4)
            context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.98, green: 0.85, blue: 0.88).opacity(0.8)))
        case .fireflies:
            // Fireflies drift and blink instead of falling.
            let glow = 0.3 + 0.7 * max(0, sin(time * (0.8 + x0) + seed))
            let float = CGPoint(x: x0 * size.width + sway * 2, y: y0 * size.height + cos(time * 0.4 + seed) * 10)
            let rect = CGRect(x: float.x - radius, y: float.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.98, green: 0.88, blue: 0.45).opacity(glow)))
        case .leaves:
            let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2.6, height: radius * 1.6)
            context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.86, green: 0.55, blue: 0.28).opacity(0.75)))
        }
    }
}

/// A small Christmas tree, drawn in outline, for the intention card in December.
struct ChristmasTree: View {
    var body: some View {
        ZStack(alignment: .top) {
            TreeShape()
                .stroke(Color(red: 0.79, green: 0.85, blue: 0.71), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            Image(systemName: "star.fill")
                .font(.system(size: 11))
                .foregroundStyle(Color(red: 0.91, green: 0.76, blue: 0.42))
                .offset(y: -8)
        }
        .frame(width: 54, height: 64)
        .accessibilityHidden(true)
    }
}

private struct TreeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.5, y: 0))
        path.addLine(to: CGPoint(x: w * 0.82, y: h * 0.42))
        path.addLine(to: CGPoint(x: w * 0.66, y: h * 0.42))
        path.addLine(to: CGPoint(x: w, y: h * 0.78))
        path.addLine(to: CGPoint(x: 0, y: h * 0.78))
        path.addLine(to: CGPoint(x: w * 0.34, y: h * 0.42))
        path.addLine(to: CGPoint(x: w * 0.18, y: h * 0.42))
        path.closeSubpath()
        path.addRect(CGRect(x: w * 0.42, y: h * 0.78, width: w * 0.16, height: h * 0.22))
        return path
    }
}
