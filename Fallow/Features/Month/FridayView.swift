import SwiftUI

/// The month's Fridays as a list: progress on top, a check mark on the ones done, and each one
/// opens its own page. Used on Today and on Month.
struct FridayList: View {
    @Environment(Vault.self) private var vault
    let plan: MonthPlan

    private var todayKey: String { DayKey.string(.now) }

    var body: some View {
        let done = vault.contents?.fridaysDone(plan) ?? []
        let nextDate = plan.fridays.first { $0.date >= todayKey }?.date
        NotebookCard {
            HStack(alignment: .firstTextBaseline) {
                SpecimenLabel(text: "Weekly exercise")
                Spacer()
                Text("\(done.count) of \(plan.fridays.count)")
                    .font(.specimenLabel)
                    .monospacedDigit()
                    .foregroundStyle(Theme.moss)
            }
            ProgressView(value: Double(done.count), total: Double(max(plan.fridays.count, 1)))
                .tint(Theme.moss)
                .accessibilityLabel(Text("Fridays done"))
            if let target = plan.target, target > 0 {
                Group {
                    if done.count >= target {
                        Text("A good month: you reached \(target) Fridays.")
                    } else {
                        Text("A good month: \(target) of \(plan.fridays.count) Fridays")
                    }
                }
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
            }
            ForEach(plan.fridays) { friday in
                NavigationLink {
                    FridayView(date: friday.date)
                } label: {
                    FridayRow(
                        friday: friday,
                        isDone: done.contains(friday.date),
                        isNext: friday.date == nextDate,
                        isPast: friday.date < todayKey
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("friday.\(friday.date)")
                if friday.id != plan.fridays.last?.id {
                    Divider().overlay(Theme.cardBorder)
                }
            }
        }
    }
}

private struct FridayRow: View {
    let friday: FridayPlan
    let isDone: Bool
    let isNext: Bool
    let isPast: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isDone ? Theme.moss : Theme.inkMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(friday.dayName)
                    .font(.specimenLabel)
                    .foregroundStyle(Theme.inkMuted)
                Group {
                    if friday.title.isEmpty {
                        Text("Free")
                    } else {
                        Text(friday.title)
                    }
                }
                .fontWeight(isNext ? .semibold : .regular)
                .foregroundStyle(isPast && !isDone ? Theme.inkMuted : Theme.ink)
                .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkMuted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? Text("Done") : Text(""))
    }
}

/// One Friday: the intention, the exercise from the bank with its steps, and afterwards the note
/// with how well it fitted. A past Friday can still be done; a Friday to come can only be read.
struct FridayView: View {
    @Environment(Vault.self) private var vault
    @Environment(ExerciseRun.self) private var run
    let date: String
    @State private var writing: Note?
    @State private var failed = false

    private var month: MonthID { DayKey.date(date).map { MonthID($0) } ?? .current() }
    private var plan: MonthPlan? { vault.contents?.plan(for: month) }
    private var friday: FridayPlan? { plan?.fridays.first { $0.date == date } }
    private var exercise: Exercise? { vault.contents?.exercise(friday?.exerciseId) }
    private var note: Note? { vault.contents?.fridayNote(on: date) }
    private var isAhead: Bool { date > DayKey.string(.now) }

    var body: some View {
        NotebookPage {
            if let plan, !plan.intention.isEmpty {
                IntentionLine(text: plan.intention, sign: nil)
            }

            Text(DayKey.date(date)?.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? date).specimen()

            if let exercise {
                exerciseSection(exercise)
            } else {
                Group {
                    if let title = friday?.title, !title.isEmpty {
                        Text(title)
                    } else {
                        Text("A free Friday")
                    }
                }
                .font(.notebookTitle())
                Group {
                    if friday?.exerciseId != nil {
                        Text("This exercise is no longer in your bank.")
                    } else if friday?.title.isEmpty == false {
                        Text("A theme of your own for this evening, without an exercise from the bank.")
                    } else {
                        Text("Nothing planned for this evening. You can still write how it went.")
                    }
                }
                .foregroundStyle(Theme.inkMuted)
            }

            afterSection
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $writing) { note in
            NoteEditor(note: note, isNew: !(vault.contents?.notes.contains { $0.id == note.id } ?? false))
        }
        .alert(Text("The note could not be saved."), isPresented: $failed) {
            Button { } label: { Text("OK") }
        }
        .sensoryFeedback(.success, trigger: note?.fit)
    }

    @ViewBuilder
    private func exerciseSection(_ exercise: Exercise) -> some View {
        HStack(spacing: 8) {
            if let category = exercise.category { Text(category).specimen() }
            if let minutes = exercise.minutes { Text("\(minutes) min").specimen() }
        }
        Text(exercise.title).font(.notebookTitle())
        if !isAhead, !exercise.stepList.isEmpty {
            Button {
                run.start(exercise, friday: date)
            } label: {
                Label { Text("Start the exercise") } icon: { Image(systemName: "play.fill") }
            }
            .buttonStyle(.fallowPrimary)
        }
        ForEach(Array(exercise.stepList.enumerated()), id: \.offset) { _, paragraph in
            Text(paragraph)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var afterSection: some View {
        NotebookCard {
            SpecimenLabel(text: "After the exercise")
            if isAhead {
                Text("You write the note on the evening itself. Until then you can read the exercise.")
                    .foregroundStyle(Theme.inkMuted)
            } else {
                if let note {
                    Label { Text("Done") } icon: { Image(systemName: "checkmark.circle.fill") }
                        .foregroundStyle(Theme.moss)
                        .font(.headline)
                    if let before = note.before, let after = note.after {
                        Text("Feeling: \(before) → \(after)")
                            .foregroundStyle(Theme.inkMuted)
                    }
                    if !note.text.isEmpty {
                        Text(note.text)
                            .lineLimit(6)
                    }
                }
                Text("How well did it fit you?")
                    .font(.notebookTitle(.headline))
                HStack(spacing: 8) {
                    ForEach(NoteFit.allCases) { fit in
                        let chosen = note?.fit == fit
                        Button {
                            rate(fit)
                        } label: {
                            Text(fit.label)
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(chosen ? Theme.moss : Theme.inkMuted)
                        .overlay {
                            if chosen {
                                RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.moss, lineWidth: 1.5)
                            }
                        }
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                Button {
                    writing = note ?? newNote()
                } label: {
                    if note == nil {
                        Label { Text("Write how it went") } icon: { Image(systemName: "square.and.pencil") }
                    } else {
                        Label { Text("Change the note") } icon: { Image(systemName: "square.and.pencil") }
                    }
                }
                .buttonStyle(.fallowSecondary)
            }
        }
    }

    private func newNote() -> Note {
        Note(
            date: date, month: month, kind: .friday,
            exerciseId: friday?.exerciseId,
            title: exercise?.title ?? (friday?.title.isEmpty == false ? friday?.title : nil)
        )
    }

    /// One tap is enough: the rating alone saves the Friday's note and gives it its check mark.
    /// Tapping the chosen one again takes it back.
    private func rate(_ fit: NoteFit) {
        var updated = note ?? newNote()
        updated.fit = updated.fit == fit ? nil : fit
        let isEmpty = updated.fit == nil && updated.before == nil && updated.after == nil
            && updated.text.isEmpty && (updated.photos ?? []).isEmpty
        do {
            try vault.update {
                if isEmpty {
                    $0.deleteNote(updated.id)
                } else {
                    $0.save(updated)
                }
            }
        } catch {
            failed = true
        }
    }
}
