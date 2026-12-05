import SwiftUI

/// Plans one month: intention, the sign of success, how many Fridays make it good, and each Friday.
struct PlannerView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MonthPlan
    @State private var failed = false
    @State private var proposedOnce = false
    /// The month's need ("" for none), saved with the plan.
    @State private var needChoice = ""

    private var bank: [Exercise] { vault.contents?.sortedExercises ?? [] }

    init(plan: MonthPlan) {
        _draft = State(initialValue: plan)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $draft.intention, axis: .vertical) {
                        Text("e.g. Make room for slowness")
                    }
                    .font(.notebookTitle(.title3))
                    .lineLimit(2...5)
                    .accessibilityIdentifier("planner.intention")
                    if let helper = MonthHelper.current(vault: vault, client: .live()), let contents = vault.contents {
                        // Ideas from the month before the one being planned.
                        let before = draft.id.previous
                        IntentionIdeasRow(helper: helper, plan: contents.plan(for: before), notes: contents.notes(in: before)) { idea in
                            draft.intention = idea
                        }
                    }
                } header: {
                    Text("Intention")
                } footer: {
                    Text("One sentence you will see every day this month.")
                }

                Section {
                    Picker(selection: $needChoice) {
                        Text("None").tag("")
                        ForEach(vault.contents?.needsBook.allNeeds ?? []) { need in
                            Text(need.title).tag(need.id)
                        }
                    } label: {
                        Text("Need of the month")
                    }
                } footer: {
                    Text("A need to take care of this month, with gifts you give yourself. Fallow proposes the one that went hungry most lately.")
                }

                Section {
                    TextField(text: Binding(
                        get: { draft.success ?? "" },
                        set: { draft.success = $0.isEmpty ? nil : $0 }
                    ), axis: .vertical) {
                        Text("e.g. I'm in bed before 11")
                    }
                    if !draft.fridays.isEmpty {
                        Stepper(value: Binding(
                            get: { draft.target ?? 0 },
                            set: { draft.target = $0 == 0 ? nil : $0 }
                        ), in: 0...draft.fridays.count) {
                            if let target = draft.target {
                                Text("A good month: \(target) of \(draft.fridays.count) Fridays")
                            } else {
                                Text("No Friday target")
                            }
                        }
                    }
                } header: {
                    Text("The sign")
                } footer: {
                    Text("How will you know the month went well? You will be asked at the end.")
                }

                if !draft.fridays.isEmpty {
                    Section {
                        ForEach($draft.fridays) { $friday in
                            LabeledContent {
                                HStack {
                                    TextField(text: Binding(
                                        get: { friday.title },
                                        set: { value in
                                            friday.title = value
                                            // Typing something else turns it into a free theme.
                                            if vault.contents?.exercise(friday.exerciseId)?.title != value {
                                                friday.exerciseId = nil
                                            }
                                        }
                                    )) {
                                        Text("Free")
                                    }
                                    .multilineTextAlignment(.trailing)
                                    if !bank.isEmpty {
                                        Menu {
                                            Button {
                                                friday.exerciseId = nil
                                                friday.title = ""
                                            } label: { Text("Free") }
                                            ForEach(bank) { exercise in
                                                Button {
                                                    friday.exerciseId = exercise.id
                                                    friday.title = exercise.title
                                                } label: { Text(exercise.title) }
                                            }
                                        } label: {
                                            Image(systemName: friday.exerciseId == nil ? "books.vertical" : "books.vertical.fill")
                                        }
                                        .accessibilityLabel(Text("Choose from your exercises"))
                                    }
                                }
                            } label: {
                                Text(friday.dayName)
                            }
                        }
                        if !bank.isEmpty {
                            Button {
                                propose()
                            } label: {
                                Label { Text("Propose from my bank") } icon: { Image(systemName: "wand.and.stars") }
                            }
                            .accessibilityIdentifier("planner.propose")
                        }
                    } header: {
                        Text("Fridays")
                    } footer: {
                        Text("A theme or an exercise for each Friday evening. Leave one empty to keep it free.")
                        if bank.isEmpty {
                            Text("Add exercises to your bank in Me to pick them here.")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(Text(draft.id.nameWithYear))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Text("Save") }
                        .disabled(draft.intention.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert(Text("The plan could not be saved."), isPresented: $failed) {
                Button { } label: { Text("OK") }
            }
        }
        .onAppear {
            if let book = vault.contents?.needsBook, needChoice.isEmpty {
                needChoice = book.monthNeeds[draft.id.description]
                    ?? (vault.contents?.plan(for: draft.id) == nil ? book.proposedNeed()?.id : nil)
                    ?? ""
            }
        }
        .onAppear {
            // A month planned for the first time starts with its Fridays filled from the bank,
            // like Răgaz did. Each one can still be changed or cleared.
            guard !proposedOnce, vault.contents?.plan(for: draft.id) == nil,
                  draft.fridays.allSatisfy({ $0.exerciseId == nil && $0.title.isEmpty }) else { return }
            proposedOnce = true
            propose()
        }
    }

    /// Fills the empty Fridays still ahead with exercises from the bank, the ones not planned in
    /// the last two months first.
    private func propose() {
        guard let contents = vault.contents else { return }
        draft = draft.proposing(
            from: bank,
            recentlyUsed: contents.recentlyUsedExercises(before: draft.id),
            today: DayKey.string(.now)
        )
    }

    private func save() {
        var plan = draft
        plan.intention = plan.intention.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.savedAt = .now
        if plan.plannedAt == nil { plan.plannedAt = plan.savedAt }
        do {
            let need = needChoice.isEmpty ? nil : needChoice
            try vault.update {
                $0.save(plan)
                $0.updateNeeds { $0.setMonthNeed(need, for: plan.id) }
            }
            dismiss()
        } catch {
            failed = true
        }
    }
}
