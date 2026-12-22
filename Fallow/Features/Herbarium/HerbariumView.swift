import SwiftUI

/// The herbarium as a book: a contents page, then one page per chapter, turned left and right.
/// Plants pressed so far are taped in, the missing ones sketched in pencil. Plants that came and
/// were not pressed yet are pressed when the book opens: it turns to each one's page and the
/// plant lands on its place (the one chosen in the moment first).
struct HerbariumView: View {
    @Environment(Vault.self) private var vault
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The plant chosen with "Press into the herbarium", to land first.
    @Binding var landing: String?
    /// 0: contents; then the chapters in order.
    @State private var page = 0
    /// Plants still in the air: their place waits, then they settle.
    @State private var inAir: Set<String> = []
    @State private var settled: String?
    @State private var open: Herb?
    /// Counts the times the book is shown, so plants that came meanwhile are pressed each time.
    @State private var visits = 0

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 12, alignment: .top)]
    private let chapters = HerbGroup.chapters

    private var book: HerbBook? { vault.contents?.herbarium }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    contentsPage.tag(0)
                    ForEach(Array(chapters.enumerated()), id: \.offset) { index, chapter in
                        chapterPage(chapter).tag(index + 1)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                pager
            }
            .background(Theme.paper)
            .onAppear { visits += 1 }
            .task(id: "\(landing ?? "")#\(visits)") { await press(proxy) }
            // A soft tap as each plant settles on its place, and as a page turns.
            .sensoryFeedback(.impact(flexibility: .soft), trigger: settled) { _, id in id != nil }
            .sensoryFeedback(.selection, trigger: page)
        }
        .sheet(item: $open) { herb in
            PlantDetail(herb: herb, earned: book?.earned[herb.id], progress: vault.contents?.herbProgress(herb.id) ?? (0, 1))
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: Pages

    private var contentsPage: some View {
        NotebookPage {
            VStack(alignment: .leading, spacing: 6) {
                Text("A pressed plant for showing up, never for how well it went. Nothing is ever lost.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                Text("\(pressedCount) pressed").specimen()
            }
            SpecimenLabel(text: "Contents")
            VStack(spacing: 0) {
                ForEach(Array(chapters.enumerated()), id: \.offset) { index, chapter in
                    Button {
                        turn(to: index + 1)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: chapter.roman)
                                .font(.specimenLabel)
                                .foregroundStyle(Theme.inkMuted)
                                .frame(width: 30, alignment: .leading)
                            Text(chapter.title)
                                .font(.notebookTitle(.title3))
                                .foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: count(chapter))
                                .font(.specimenLabel.monospacedDigit())
                                .foregroundStyle(Theme.inkMuted)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.moss)
                        }
                        .padding(.vertical, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Chapter \(chapter.roman), \(Text(chapter.title))"))
                    .accessibilityValue(Text(verbatim: count(chapter)))
                    Divider().overlay(Theme.cardBorder)
                }
            }
        }
    }

    private func chapterPage(_ chapter: HerbGroup) -> some View {
        NotebookPage {
            VStack(alignment: .leading, spacing: 4) {
                Text("Chapter \(chapter.roman)").specimen()
                Text(chapter.title)
                    .font(.notebookTitle(.largeTitle))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(chapter.intro)
                    .font(.subheadline.italic())
                    .foregroundStyle(Theme.inkMuted)
            }
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(herbs(in: chapter)) { herb in cell(herb) }
            }
        }
    }

    /// Chapter dots between the arrows that turn one page back or forward.
    private var pager: some View {
        HStack {
            Button {
                turn(to: page - 1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .disabled(page == 0)
            .accessibilityLabel(Text("Previous page"))
            Spacer()
            HStack(spacing: 5) {
                ForEach(0...chapters.count, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Theme.moss : Theme.cardBorder)
                        .frame(width: index == page ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(page == 0 ? Text("Contents") : Text(chapters[page - 1].title))
            Spacer()
            Button {
                turn(to: page + 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(page == chapters.count)
            .accessibilityLabel(Text("Next page"))
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(Theme.moss)
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .background(Theme.paper)
        .overlay(alignment: .top) { Divider().overlay(Theme.cardBorder) }
    }

    private func turn(to index: Int) {
        let index = min(chapters.count, max(0, index))
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { page = index }
    }

    // MARK: Plants

    private func herbs(in chapter: HerbGroup) -> [Herb] {
        guard let contents = vault.contents else { return [] }
        if chapter == .seasons { return months }
        let hasProgram = Herbarium.hasProgram(contents)
        return Herb.visible(hasProgram: hasProgram).filter { chapter.groups.contains($0.group) }
    }

    /// Month plants: one for each month closed with its reflection, and this month still to come.
    private var months: [Herb] {
        let earnedMonths = (book.map { Array($0.earned.keys) } ?? []).compactMap(Herb.monthOf).sorted(by: >)
        let current = MonthID.current()
        let list = earnedMonths.contains(current) ? earnedMonths : [current] + earnedMonths
        return list.map(Herb.monthHerb)
    }

    private func chapterOf(_ id: String) -> Int? {
        if Herb.monthOf(id) != nil { return chapters.firstIndex(of: .seasons).map { $0 + 1 } }
        guard let herb = Herb.find(id) else { return nil }
        return chapters.firstIndex { $0.groups.contains(herb.group) }.map { $0 + 1 }
    }

    private func count(_ chapter: HerbGroup) -> String {
        let herbs = herbs(in: chapter)
        let pressed = herbs.filter { book?.earned[$0.id] != nil && !inAir.contains($0.id) }.count
        return chapter == .seasons ? "\(pressed)" : "\(pressed) / \(herbs.count)"
    }

    private var pressedCount: Int {
        guard let book else { return 0 }
        return book.earned.keys.filter { !inAir.contains($0) }.count
    }

    private func cell(_ herb: Herb) -> some View {
        let earned = book?.earned[herb.id] != nil && !inAir.contains(herb.id)
        return Button {
            open = herb
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    if earned {
                        Image(herb.imageName)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .scale(scale: 1.9).combined(with: .offset(y: -160)).combined(with: .opacity),
                                removal: .opacity
                            ))
                    } else {
                        PlantSketch()
                            .padding(10)
                    }
                    if settled == herb.id {
                        Circle()
                            .stroke(Theme.sage, lineWidth: 2)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .frame(width: 84, height: 84)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.cardBorder))
                .rotationEffect(.degrees(earned ? tilt(herb.id) : 0))

                label(herb, earned: earned)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        // VoiceOver reads the plant's name and whether it came, not the drawing's file name.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(herb.secret && !earned ? Text("Surprise") : Text(herb.name))
        .accessibilityValue(earned ? Text("Pressed") : Text("Not yet"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("herb.\(herb.id)")
        .id(herb.id)
    }

    @ViewBuilder
    private func label(_ herb: Herb, earned: Bool) -> some View {
        Group {
            if herb.secret && !earned {
                Text("Surprise")
            } else {
                Text(herb.name)
            }
        }
        .font(.footnote)
        .foregroundStyle(earned ? Theme.ink : Theme.inkMuted)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        if let level = herb.level {
            Text(verbatim: "· \(level) ·").specimen()
        }
    }

    /// A small, steady tilt per plant, as if taped by hand.
    private func tilt(_ id: String) -> Double {
        Double(id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 7) - 3
    }

    /// Presses every plant that came: the chosen one first, each landing on its place.
    private func press(_ proxy: ScrollViewProxy) async {
        guard visits > 0, let book else { return }
        var queue = book.pending
        if let landing, let index = queue.firstIndex(of: landing) {
            queue.remove(at: index)
            queue.insert(landing, at: 0)
        }
        guard !queue.isEmpty else { return }
        if reduceMotion {
            if let chapter = chapterOf(queue[0]) { page = chapter }
            try? vault.update { contents in
                for id in queue { contents.pressPlant(id) }
            }
            landing = nil
            return
        }
        inAir = Set(queue)
        for id in queue {
            if let chapter = chapterOf(id), chapter != page {
                withAnimation(.easeInOut(duration: 0.45)) { page = chapter }
                try? await Task.sleep(for: .milliseconds(500))
            }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(id, anchor: .center) }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.spring(duration: 0.9, bounce: 0.25)) {
                _ = inAir.remove(id)
            }
            try? vault.update { $0.pressPlant(id) }
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeOut(duration: 0.4)) { settled = id }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.easeOut(duration: 0.4)) { settled = nil }
        }
        landing = nil
    }
}

/// A plant not pressed yet: a pencil sketch of a stem, a leaf and a flower.
struct PlantSketch: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height) / 100
            var path = Path()
            path.move(to: CGPoint(x: 50 * s, y: 94 * s))
            path.addCurve(to: CGPoint(x: 50 * s, y: 44 * s), control1: CGPoint(x: 48 * s, y: 76 * s), control2: CGPoint(x: 52 * s, y: 60 * s))
            path.move(to: CGPoint(x: 50 * s, y: 74 * s))
            path.addCurve(to: CGPoint(x: 38 * s, y: 62 * s), control1: CGPoint(x: 42 * s, y: 72 * s), control2: CGPoint(x: 38 * s, y: 66 * s))
            path.addCurve(to: CGPoint(x: 50 * s, y: 74 * s), control1: CGPoint(x: 44 * s, y: 62 * s), control2: CGPoint(x: 48 * s, y: 68 * s))
            path.addEllipse(in: CGRect(x: 37 * s, y: 19 * s, width: 26 * s, height: 26 * s))
            context.stroke(path, with: .color(Theme.inkMuted.opacity(0.45)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [3, 3]))
        }
        .accessibilityHidden(true)
    }
}

/// One plant's page: what brings it, and when it came or how far along it is. A pressed plant
/// takes a line of your own, kept on its page.
struct PlantDetail: View {
    @Environment(Vault.self) private var vault
    let herb: Herb
    let earned: Date?
    let progress: (Int, Int)
    @State private var line = ""
    @FocusState private var writing: Bool

    var body: some View {
        let hidden = herb.secret && earned == nil
        ScrollView {
            VStack(spacing: 14) {
                if earned != nil {
                    Image(herb.imageName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 140, height: 140)
                } else {
                    PlantSketch().frame(width: 120, height: 120)
                }
                Group {
                    if hidden {
                        Text("Surprise")
                    } else {
                        Text(herb.name)
                    }
                }
                .font(.notebookTitle(.title2))
                .foregroundStyle(Theme.ink)
                if !hidden {
                    Text(herb.plant).specimen()
                }
                Group {
                    if hidden {
                        Text("It comes on its own, doing what you usually do in Fallow.")
                    } else {
                        Text(herb.how)
                    }
                }
                .font(.body)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(.center)
                if let earned {
                    Text("Pressed on \(earned.formatted(date: .long, time: .omitted))").specimen()
                    VStack(alignment: .leading, spacing: 6) {
                        SpecimenLabel(text: "Your line")
                        TextField(text: $line, prompt: Text("What was it like? A line for this page."), axis: .vertical) {
                            Text("Your line")
                        }
                        .font(.notebookTitle(.body).italic())
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1...4)
                        .focused($writing)
                        .submitLabel(.done)
                        .onSubmit { writing = false }
                        Divider().overlay(Theme.cardBorder)
                    }
                    .padding(.top, 6)
                } else if !hidden, progress.1 > 1, progress.0 > 0 {
                    Text("\(min(progress.0, progress.1)) of \(progress.1)").specimen()
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.paper)
        .onAppear { line = vault.contents?.herbarium?.line(herb.id) ?? "" }
        .onChange(of: writing) { _, now in if !now { save() } }
        .onDisappear { save() }
    }

    private func save() {
        guard earned != nil, line != (vault.contents?.herbarium?.line(herb.id) ?? "") else { return }
        try? vault.update { $0.setHerbLine(line, for: herb.id) }
    }
}

/// The moment a plant comes: its card on the table, with what brought it. "Press into the
/// herbarium" takes it there; "Later" leaves it waiting.
struct HerbMoment: View {
    let herb: Herb
    let onPress: () -> Void
    let onLater: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.35 : 0)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Image(herb.imageName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150, height: 150)
                    Text(herb.plant)
                        .font(.notebookTitle(.headline).italic())
                        .foregroundStyle(Theme.moss)
                }
                .padding(16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.cardBorder))
                .rotationEffect(.degrees(shown ? -2 : -12))
                .offset(y: shown ? 0 : 60)

                SpecimenLabel(text: "A plant for the herbarium")
                Text(herb.name)
                    .font(.notebookTitle(.title2))
                    .foregroundStyle(Theme.ink)
                Text(herb.how)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                    .multilineTextAlignment(.center)
                Text("You made time for yourself.")
                    .font(.subheadline.italic())
                    .foregroundStyle(Theme.moss)

                Button(action: onPress) {
                    Text("Press into the herbarium").frame(maxWidth: .infinity)
                }
                .buttonStyle(.fallowPrimary)
                .controlSize(.large)
                Button(action: onLater) {
                    Text("Later")
                }
                .buttonStyle(.fallowSecondary)
            }
            .padding(24)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))
            .padding(24)
            .opacity(shown ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear {
            // With Reduce Motion the card fades in instead of springing up.
            withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.6, bounce: 0.3)) { shown = true }
        }
    }
}

/// After an update with new plants: what was already written turned some of them up. One card
/// with all of them; "Press into the herbarium" opens the book and they land one by one.
struct FoundMoment: View {
    let herbs: [Herb]
    let onPress: () -> Void
    let onLater: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.35 : 0)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                HStack(spacing: -18) {
                    ForEach(Array(herbs.prefix(5).enumerated()), id: \.offset) { index, herb in
                        Image(herb.imageName)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                            .frame(width: 70, height: 70)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.cardBorder))
                            .rotationEffect(.degrees(shown ? Double(index * 5 - 10) : 0))
                    }
                }
                .padding(.vertical, 6)
                .accessibilityHidden(true)

                SpecimenLabel(text: "Found in the notebook")
                Text("\(herbs.count) new plants")
                    .font(.notebookTitle(.title2))
                    .foregroundStyle(Theme.ink)
                Text("The herbarium has new chapters. Looking through what you already wrote, Fallow found these for you.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                    .multilineTextAlignment(.center)
                Text(herbs.map { String(localized: $0.name) }.formatted(.list(type: .and)))
                    .font(.subheadline.italic())
                    .foregroundStyle(Theme.moss)
                    .multilineTextAlignment(.center)

                Button(action: onPress) {
                    Text("Press into the herbarium").frame(maxWidth: .infinity)
                }
                .buttonStyle(.fallowPrimary)
                .controlSize(.large)
                Button(action: onLater) {
                    Text("Later")
                }
                .buttonStyle(.fallowSecondary)
            }
            .padding(24)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))
            .padding(24)
            .opacity(shown ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.6, bounce: 0.3)) { shown = true }
        }
    }
}
