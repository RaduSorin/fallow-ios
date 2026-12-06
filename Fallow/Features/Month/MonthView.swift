import SwiftUI
import TipKit

/// The month: its intention, its Fridays, the reflection, and the next month when it is near.
struct MonthView: View {
    @Environment(Vault.self) private var vault
    @Environment(Router.self) private var router
    @State private var planning: MonthPlan?
    @State private var reflecting: MonthID?
    @State private var writing: Note?
    @State private var letters = false

    private var month: MonthID { .current() }
    private var contents: VaultContents? { vault.contents }
    private var plan: MonthPlan? { contents?.plan(for: month) }
    private var todayKey: String { DayKey.string(.now) }

    var body: some View {
        NotebookPage {
            Text(month.nameWithYear).specimen()

            intention

            notesCard

            MonthNeedCard(month: month)

            if let plan, !plan.fridays.isEmpty {
                fridays(plan)
            }

            if let plan, !plan.fridays.isEmpty {
                NotebookCard {
                    SpecimenLabel(text: "Fridays so far")
                    FeelingChart(notes: contents?.notes(in: month) ?? [])
                }
            }

            if let featured = YearSummary.featured(), contents.map({ !YearSummary($0, year: featured).isEmpty }) == true {
                yearCard(featured)
            }

            if let before = contents?.sleepRhythm?.sleepBefore {
                NightsCard(month: month, before: before)
            }

            MoodMonthCard(month: month)

            reflectionCard

            if showNextMonth {
                NotebookCard {
                    SpecimenLabel(text: "Coming up")
                    Text("Plan \(month.next.name)")
                        .font(.notebookTitle(.title3))
                    Text("The intention and the Fridays for the month ahead.")
                        .foregroundStyle(Theme.inkMuted)
                    Button {
                        planning = contents?.plan(for: month.next) ?? .blank(month.next)
                    } label: {
                        Label { Text("Plan next month") } icon: { Image(systemName: "calendar.badge.plus") }
                    }
                    .buttonStyle(.fallowSecondary)
                }
            }

            if YearSummary.featured() == nil, let year = contents?.months.map(\.id.year).max() {
                HintView(YearHint())
                NavigationLink {
                    YearView(year: year)
                } label: {
                    Label { Text("My year in Fallow") } icon: { Image(systemName: "book") }
                }
                .buttonStyle(.fallowRow)
            }
        }
        .sheet(item: $planning) { plan in
            PlannerView(plan: plan)
        }
        .sheet(item: $reflecting) { month in
            ReflectionView(month: month)
        }
        .sheet(item: $writing) { note in
            let exists = vault.contents?.notes.contains { $0.id == note.id } ?? false
            NoteEditor(note: note, isNew: !exists)
        }
        .sheet(isPresented: $letters) {
            NavigationStack { LettersView() }
        }
        .onChange(of: router.pending, initial: true) { _, route in
            // The first Monday of a month: its notification opens the reflection.
            guard route == .reflection else { return }
            router.pending = nil
            reflecting = reflectionMonth
        }
    }

    /// Notes moved here from Today: today's notes, a new one, the journal and the letters.
    private var notesCard: some View {
        let notes = contents?.notes(on: todayKey) ?? []
        return NotebookCard {
            SpecimenLabel(text: "Notes")
            ForEach(notes) { note in
                Button {
                    writing = note
                } label: {
                    NoteRow(note: note)
                }
                .buttonStyle(.fallowRow)
            }
            Button {
                writing = Note(date: todayKey, month: month, kind: .free)
            } label: {
                Label { Text("Write a note") } icon: { Image(systemName: "square.and.pencil") }
            }
            .buttonStyle(.fallowSecondary)
            NavigationLink {
                JournalView()
            } label: {
                Label { Text("Journal") } icon: { Image(systemName: "book.closed") }
            }
            .buttonStyle(.fallowRow)
            if !(contents?.weekLetters.isEmpty ?? true) {
                Button {
                    letters = true
                } label: {
                    Label { Text("My letters") } icon: { Image(systemName: "envelope") }
                }
                .buttonStyle(.fallowRow)
            }
        }
    }

    @ViewBuilder
    private var intention: some View {
        if let plan, !plan.intention.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SpecimenLabel(text: "Intention")
                IntentionLine(text: plan.intention, sign: plan.success)
                Button {
                    planning = plan
                } label: {
                    Label { Text("Change the plan") } icon: { Image(systemName: "calendar") }
                }
                .buttonStyle(.fallowSecondary)
            }
        } else {
            NotebookCard {
                Text("No intention yet for \(month.name).")
                    .font(.notebookTitle(.title3))
                Text("Choose one intention, the sign that it went well, and what each Friday is for.")
                    .foregroundStyle(Theme.inkMuted)
                Button {
                    planning = plan ?? .blank(month)
                } label: {
                    Text("Plan the month")
                }
                .buttonStyle(.fallowPrimary)
            }
        }
    }

    /// From 15 December (and through January): the year is ready to look back on.
    private func yearCard(_ year: Int) -> some View {
        NotebookCard {
            SpecimenLabel(text: "My year in Fallow")
            Text("Your \(String(year)) is ready")
                .font(.notebookTitle(.title3))
            Text("Each month with its intention, the herbarium, the Fridays and what helped most.")
                .foregroundStyle(Theme.inkMuted)
            NavigationLink {
                YearView(year: year)
            } label: {
                Label { Text("Open my year") } icon: { Image(systemName: "book") }
            }
            .buttonStyle(.fallowPrimary)
        }
    }

    private func fridays(_ plan: MonthPlan) -> some View {
        FridayList(plan: plan)
    }

    /// Looking back: the month that just ended during its first week, else this one.
    private var reflectionMonth: MonthID {
        let day = Calendar.current.component(.day, from: .now)
        return day <= 7 && contents?.plan(for: month.previous) != nil ? month.previous : month
    }

    private var reflectionCard: some View {
        let target = reflectionMonth
        let done = contents?.reflection(for: target) != nil
        return NotebookCard {
            SpecimenLabel(text: "Reflection")
            Group {
                if done {
                    Text("Your reflection on \(target.name) is written.")
                } else {
                    Text("Look back on \(target.name).")
                }
            }
            .font(.notebookTitle(.title3))
            Text("Four questions about what changed and what worked, then the next intention.")
                .foregroundStyle(Theme.inkMuted)
            Button {
                reflecting = target
            } label: {
                if done {
                    Label { Text("Read or change it") } icon: { Image(systemName: "doc.text") }
                } else {
                    Label { Text("Start the reflection") } icon: { Image(systemName: "square.and.pencil") }
                }
            }
            .buttonStyle(.fallowSecondary)
        }
    }

    /// The next month can be planned in the last week, or once no Friday is left.
    private var showNextMonth: Bool {
        guard contents?.plan(for: month.next) == nil else { return false }
        let day = Calendar.current.component(.day, from: .now)
        let fridaysLeft = month.fridays().filter { DayKey.string($0) >= todayKey }.count
        return day >= 24 || fridaysLeft == 0
    }
}
