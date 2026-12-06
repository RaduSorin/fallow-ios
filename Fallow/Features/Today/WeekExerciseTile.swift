import SwiftUI

/// The weekly exercise on Today: how many Fridays of the month are done, and the next one.
/// The whole list stays on Month.
struct WeekExerciseTile: View {
    @Environment(Vault.self) private var vault
    let plan: MonthPlan

    var body: some View {
        let todayKey = DayKey.string(.now)
        let done = vault.contents?.fridaysDone(plan) ?? []
        let next = plan.fridays.first { $0.date >= todayKey && !done.contains($0.date) }
        NavigationLink {
            FridayView(date: next?.date ?? plan.fridays.last?.date ?? todayKey)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SpecimenLabel(text: "Weekly exercise")
                HStack(spacing: 4) {
                    ForEach(plan.fridays) { friday in
                        Capsule()
                            .fill(done.contains(friday.date) ? Theme.moss : Theme.cardBorder)
                            .frame(height: 6)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Fridays done"))
                .accessibilityValue(Text("\(done.count) of \(plan.fridays.count)"))
                Spacer(minLength: 0)
                if let next {
                    Text(next.dayName)
                        .font(.caption)
                        .foregroundStyle(Theme.inkMuted)
                    Group {
                        if next.title.isEmpty { Text("Free") } else { Text(next.title) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                } else {
                    Text("\(done.count) of \(plan.fridays.count)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text("Every Friday of the month is behind you.")
                        .font(.caption)
                        .foregroundStyle(Theme.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tileStyle(background: Theme.card, border: Theme.cardBorder)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.exercise")
    }
}
