import SwiftUI
import TipKit

/// Today: the month intention on top, then what today holds.
struct TodayView: View {
    @Environment(Vault.self) private var vault
    @Environment(ExerciseRun.self) private var run
    @Environment(Router.self) private var router
    @State private var planning: MonthPlan?
    @State private var writing: Note?
    @State private var worrying = false

    private var month: MonthID { .current() }
    private var plan: MonthPlan? { vault.contents?.plan(for: month) }
    private var todayKey: String { DayKey.string(.now) }
    private var todaysFriday: FridayPlan? { plan?.fridays.first { $0.date == todayKey } }
    private var isMonday: Bool { Calendar.current.component(.weekday, from: .now) == 2 }
    private var isSunday: Bool { Calendar.current.component(.weekday, from: .now) == 1 }

    private func shows(_ card: TodayCard) -> Bool {
        vault.contents?.settings.shows(card) ?? true
    }

    var body: some View {
        NotebookPage {
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide)).specimen()

            if let plan, !plan.intention.isEmpty {
                IntentionLine(text: plan.intention, sign: plan.success)
            } else {
                NotebookCard {
                    Text("No intention yet for \(month.name).")
                        .font(.notebookTitle(.title3))
                    Text("One sentence is enough: what do you want to give yourself this month?")
                        .foregroundStyle(Theme.inkMuted)
                    Button {
                        planning = plan ?? .blank(month)
                    } label: {
                        Text("Plan the month")
                    }
                    .buttonStyle(.fallowPrimary)
                }
            }

            if let friday = todaysFriday {
                NotebookCard {
                    SpecimenLabel(text: "Tonight")
                    Text(friday.title.isEmpty ? String(localized: "A free Friday") : friday.title)
                        .font(.notebookTitle(.title3))
                    if let exercise = vault.contents?.exercise(friday.exerciseId) {
                        Button {
                            run.start(exercise, friday: friday.date)
                        } label: {
                            Label { Text("Start the exercise") } icon: { Image(systemName: "play.fill") }
                        }
                        .buttonStyle(.fallowPrimary)
                    }
                    Button {
                        writeFridayNote(friday)
                    } label: {
                        Label { Text("Write after the exercise") } icon: { Image(systemName: "square.and.pencil") }
                    }
                    .buttonStyle(.fallowSecondary)
                    if let exercise = vault.contents?.exercise(friday.exerciseId) {
                        NavigationLink {
                            ExerciseDetail(exerciseID: exercise.id)
                        } label: {
                            Label { Text("Read it first") } icon: { Image(systemName: "book") }
                        }
                        .buttonStyle(.fallowRow)
                    }
                }
            }

            // What today holds first: the day's gifts, then how the day is.
            SeriesTodayCards()

            YearlyTodayCards()

            todayHint

            if shows(.mood) {
                MoodCard()
            }

            CareBoxOffer()

            if isSunday, shows(.sunday) {
                SundayLetterCard()
                HungryNeedCard()
            }

            if isMonday, shows(.worry) {
                worryCard
            }

            if let plan, !plan.fridays.isEmpty, shows(.fridays) {
                FridayList(plan: plan)
            }

            if shows(.rhythms) {
                RhythmsCard()
            }

            if shows(.tools) || (!isMonday && shows(.worry)) {
                toolsCard
            }

            notesToday

            if shows(.onThisDay) {
                onThisDay
            }

            NavigationLink {
                TodayCardsSettings()
            } label: {
                Label { Text("Choose what Today shows") } icon: { Image(systemName: "slider.horizontal.3") }
            }
            .buttonStyle(.fallowRow)
        }
        .sheet(item: $planning) { plan in
            PlannerView(plan: plan)
        }
        .sheet(isPresented: $worrying) {
            WorryListView()
        }
        .sheet(item: $writing) { note in
            let exists = vault.contents?.notes.contains { $0.id == note.id } ?? false
            NoteEditor(note: note, isNew: !exists)
        }
        .onChange(of: router.pending, initial: true) { _, route in
            follow(route)
        }
    }

    private func writeFridayNote(_ friday: FridayPlan) {
        // Tonight's note already written: open it again rather than starting a second one.
        if let note = vault.contents?.fridayNote(on: friday.date) {
            writing = note
            return
        }
        writing = Note(
            date: todayKey, month: month, kind: .friday,
            exerciseId: friday.exerciseId, title: friday.title.isEmpty ? nil : friday.title
        )
    }

    /// Answers a tapped notification: Friday opens tonight's exercise (or the note when there is
    /// no exercise), Monday opens the worry list.
    private func follow(_ route: AppRoute?) {
        switch route {
        case .friday:
            router.pending = nil
            guard let friday = todaysFriday else { return }
            if let exercise = vault.contents?.exercise(friday.exerciseId) {
                if run.session == nil { run.start(exercise, friday: friday.date) }
            } else {
                writeFridayNote(friday)
            }
        case .worry:
            router.pending = nil
            worrying = true
        case .note:
            router.pending = nil
            writing = Note(date: todayKey, month: month, kind: .free)
        default:
            break
        }
    }

    /// One hint at a time on Today, in this order.
    @ViewBuilder
    private var todayHint: some View {
        let twoMinutes = TwoMinutesHint()
        let mood = MoodHint()
        let sleep = SleepHint()
        let canSleep = vault.contents.map { !$0.rhythms.isEmpty && $0.sleepRhythm == nil && SleepHealth.isAvailable } ?? false
        if twoMinutes.shouldDisplay {
            HintView(twoMinutes)
        } else if mood.shouldDisplay {
            HintView(mood)
        } else if canSleep, sleep.shouldDisplay {
            HintView(sleep)
        }
    }

    /// One card for a hard moment: two minutes of breathing, the anger wheel and, on days other
    /// than Monday, the worry list. How many pauses this week (no streak, no goal).
    private var toolsCard: some View {
        let week = vault.contents?.pausesThisWeek() ?? []
        return NotebookCard {
            SpecimenLabel(text: "For a hard moment")
            if shows(.tools) {
                Button {
                    TwoMinutesHint().invalidate(reason: .actionPerformed)
                    PauseCenter.shared.isShowing = true
                } label: {
                    Label { Text("Breathe for two minutes") } icon: { Image(systemName: "wind") }
                }
                .buttonStyle(.fallowSecondary)
                Button {
                    WheelCenter.shared.isShowing = true
                } label: {
                    Label { Text("Spin the anger wheel") } icon: { Image(systemName: "circle.circle") }
                }
                .buttonStyle(.fallowSecondary)
            }
            if !isMonday, shows(.worry) {
                Button {
                    worrying = true
                } label: {
                    Label { Text("Start the worry list") } icon: { Image(systemName: "list.bullet") }
                }
                .buttonStyle(.fallowSecondary)
            }
            if shows(.tools), !week.isEmpty {
                Text("Two minutes this week: \(week.count)")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
    }

    /// Monday: the week's worries get their own card, near the top.
    private var worryCard: some View {
        NotebookCard {
            SpecimenLabel(text: "Worry list")
            Text("Monday: sort the week's worries").font(.notebookTitle(.title3))
            Text("Write down what weighs on you, then sort it into stone and clay.")
                .foregroundStyle(Theme.inkMuted)
            Button {
                worrying = true
            } label: {
                Label { Text("Start the worry list") } icon: { Image(systemName: "list.bullet") }
            }
            .buttonStyle(.fallowPrimary)
        }
    }

    /// Notes from this day a month ago and a year ago, when there are any.
    @ViewBuilder
    private var onThisDay: some View {
        let past = vault.contents?.onThisDay() ?? []
        if !past.isEmpty {
            NotebookCard {
                SpecimenLabel(text: "On this day")
                ForEach(past.indices, id: \.self) { index in
                    Text(past[index].when.label)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.inkMuted)
                    ForEach(past[index].notes) { note in
                        Button {
                            writing = note
                        } label: {
                            NoteRow(note: note)
                        }
                        .buttonStyle(.fallowRow)
                    }
                }
            }
        }
    }

    private var notesToday: some View {
        let notes = vault.contents?.notes(on: todayKey) ?? []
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
        }
    }
}
