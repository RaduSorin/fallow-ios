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

    var body: some View {
        let hardToday = vault.contents?.mood(on: todayKey) == .hard
        NotebookPage {
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide)).specimen()

            IntentionHero(month: month) {
                planning = plan ?? .blank(month)
            }

            if hardToday {
                HardMomentTile(prominent: true)
                CareBoxOffer()
            }

            if let friday = todaysFriday {
                tonight(friday)
            }

            // The day's gifts and the yearly ones, only on their day.
            SeriesTodayCards()

            YearlyTodayCards()

            if isMonday {
                worryCard
            }

            MoodCard()

            todayHint

            LazyVGrid(columns: tileColumns, spacing: 12) {
                if LetterTile.shows(vault) {
                    LetterTile()
                }
                if let plan, !plan.fridays.isEmpty {
                    WeekExerciseTile(plan: plan)
                }
                NeedTile()
                if !hardToday {
                    HardMomentTile()
                }
            }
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

    private let tileColumns = [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), spacing: 12, alignment: .top)]

    /// Tonight's Friday, when there is one: start the exercise, write after it, or read it first.
    private func tonight(_ friday: FridayPlan) -> some View {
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
        let mood = MoodHint()
        let sleep = SleepHint()
        let canSleep = vault.contents.map { !$0.rhythms.isEmpty && $0.sleepRhythm == nil && SleepHealth.isAvailable } ?? false
        if mood.shouldDisplay {
            HintView(mood)
        } else if canSleep, sleep.shouldDisplay {
            HintView(sleep)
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
}
