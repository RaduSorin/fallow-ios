import SwiftUI

/// The month's nights for a sleep rhythm, read from Apple Health: a full green square for a night
/// asleep in time, a pale one for later, an empty one when Health had nothing.
struct NightsCard: View {
    @Environment(Vault.self) private var vault
    let month: MonthID
    let before: Int

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 10)

    var body: some View {
        let nights = vault.contents?.nights(in: month) ?? []
        let known = nights.compactMap { $0.minutes }
        let inTime = known.filter { $0 < SleepNight.limit(before) }.count
        NotebookCard {
            HStack(alignment: .firstTextBaseline) {
                SpecimenLabel(text: "Nights")
                Spacer()
                if !known.isEmpty {
                    Text("\(inTime) of \(known.count) before \(SleepNight.clock(before))")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
            if nights.isEmpty {
                Text("The first night shows here tomorrow.")
                    .foregroundStyle(Theme.inkMuted)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
                    ForEach(nights.indices, id: \.self) { index in
                        square(nights[index].minutes)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Nights"))
                .accessibilityValue(Text("\(inTime) of \(known.count) before \(SleepNight.clock(before))"))
                HStack(spacing: 12) {
                    legend(Theme.moss, Text("In time"))
                    legend(Theme.sage.opacity(0.45), Text("Later"))
                    legend(Theme.cardBorder, Text("No data"))
                }
                .font(.caption2)
                .foregroundStyle(Theme.inkMuted)
            }
        }
    }

    private func square(_ minutes: Int?) -> some View {
        let color: Color = switch minutes {
        case .some(let m) where m < SleepNight.limit(before): Theme.moss
        case .some: Theme.sage.opacity(0.45)
        case .none: Theme.cardBorder
        }
        return RoundedRectangle(cornerRadius: 3)
            .fill(color)
            .aspectRatio(1, contentMode: .fit)
    }

    private func legend(_ color: Color, _ text: Text) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            text
        }
    }
}
