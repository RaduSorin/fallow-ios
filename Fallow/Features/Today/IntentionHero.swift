import SwiftUI

/// The top of Today: the month's intention on a card in the colours of the season, with the
/// small habits under it as lights to switch on. Without an intention, the button to plan.
struct IntentionHero: View {
    @Environment(Vault.self) private var vault
    @AppStorage(Season.settingKey) private var seasonal = true
    @State private var editing = false
    let month: MonthID
    var plan: () -> Void

    private var season: Season { Season.of(.now) }
    private var monthPlan: MonthPlan? { vault.contents?.plan(for: month) }
    private var rhythms: [Rhythm] { vault.contents?.rhythms ?? [] }
    private let light = Color(red: 0xF8 / 255, green: 0xF9 / 255, blue: 0xF2 / 255)
    private let soft = Color(red: 0xDC / 255, green: 0xE5 / 255, blue: 0xCF / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Intention for \(month.name)")
                .font(.specimenLabel)
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(soft)
            if let monthPlan, !monthPlan.intention.isEmpty {
                Text(monthPlan.intention)
                    .font(.notebookTitle(.title2).italic())
                    .foregroundStyle(light)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, seasonal && season == .christmas ? 56 : 0)
                if let sign = monthPlan.success, !sign.isEmpty {
                    Text("The sign: \(sign)")
                        .font(.subheadline)
                        .foregroundStyle(soft)
                }
            } else {
                Text("One sentence is enough: what do you want to give yourself this month?")
                    .font(.notebookTitle(.title3).italic())
                    .foregroundStyle(light)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: plan) {
                    Text("Plan the month")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(light, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            habits
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                seasonal ? season.ground : Season.plainGround
                if seasonal {
                    SeasonParticles(kind: season.particle)
                    if season == .christmas {
                        ChristmasTree().padding(.top, 26).padding(.trailing, 14)
                    } else {
                        Image(systemName: season.symbol)
                            .font(.title3)
                            .foregroundStyle(soft.opacity(0.8))
                            .padding(14)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .sheet(isPresented: $editing) {
            RhythmsEditor()
        }
    }

    /// The small habits: tap to light one for today. A dashed line above them, nothing when
    /// there are none but a quiet button to add some.
    private var habits: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(soft.opacity(0.35))
                .frame(height: 1)
                .padding(.top, 6)
            HStack {
                Text("Small habits today")
                    .font(.caption)
                    .foregroundStyle(soft)
                Spacer()
                Button {
                    editing = true
                } label: {
                    Image(systemName: rhythms.isEmpty ? "plus" : "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(light)
                        .frame(width: 44, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(rhythms.isEmpty ? Text("Add a small habit") : Text("Edit small habits"))
                .accessibilityIdentifier("habits.edit")
            }
            if rhythms.isEmpty {
                Text("A walk without the phone, water, bed before 11: things you want on most days. A day skipped costs nothing.")
                    .font(.footnote)
                    .foregroundStyle(soft)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(rhythms) { rhythm in
                        bulb(rhythm)
                    }
                }
            }
        }
    }

    private func bulb(_ rhythm: Rhythm) -> some View {
        let todayKey = DayKey.string(.now)
        let on = vault.contents?.rhythmsDone(on: todayKey).contains(rhythm.id) ?? false
        let gold = Color(red: 0.95, green: 0.81, blue: 0.43)
        return Button {
            try? vault.update { $0.toggleRhythm(rhythm.id, on: todayKey) }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(on ? gold : .clear)
                    .overlay(Circle().strokeBorder(on ? gold : soft, lineWidth: 1.5))
                    .frame(width: 11, height: 11)
                    .shadow(color: on ? gold : .clear, radius: 5)
                Text(rhythm.title)
                    .font(.footnote)
                    .foregroundStyle(light)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 36)
            .background(on ? gold.opacity(0.18) : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(on ? gold : soft.opacity(0.45)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: on) { _, isOn in isOn }
        .accessibilityValue(on ? Text("Done today") : Text("Not yet today"))
        .accessibilityIdentifier("rhythm.\(rhythm.title)")
    }
}

/// Lays its children in rows, wrapping to the next row when one is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let used = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
                x += min(size.width, bounds.width) + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let itemWidth = min(size.width, width)
            if !row.indices.isEmpty, row.width + spacing + itemWidth > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + itemWidth
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
