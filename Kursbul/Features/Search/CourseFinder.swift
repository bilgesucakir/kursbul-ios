import KursbulKit
import SwiftUI

// "Ne arayacağınızı bilmiyor musunuz?" (web `CourseFinder.vue`, docs/tabs/course-finder.md): seven short questions, one per page of
// the sheet, then the best matches. Every question can be skipped; only filters the search has are used.

struct FinderAnswers: Equatable {
    enum Who { case own, child }
    enum Budget: Hashable { case free, upTo(Int) }
    enum Extra: CaseIterable { case branch, days, budget, trial, format, place, age }

    static let budgets = [500, 1000, 2000]

    var who: Who?
    var age: Int?
    var type: CourseType?
    var branchIds: Set<Int> = []
    /// Only the place fields are used.
    var place = CourseSearchRequest()
    var days: Set<Int> = []
    var format: LessonFormat?
    var budget: Budget?
    var freeTrial = false

    var hasPlace: Bool { place.hasPoint || place.cityId != nil }

    static func validAge(_ age: Int, for who: Who?) -> Bool {
        switch who {
        case .child: (3...17).contains(age)
        case .own: (18...99).contains(age)
        case nil: (3...99).contains(age)
        }
    }

    var request: CourseSearchRequest {
        var f = place
        f.age = age
        f.types = type.map { [$0] }
        f.branchIds = branchIds.isEmpty ? nil : branchIds.sorted()
        f.days = days.isEmpty ? nil : days.sorted()
        f.lessonFormat = format.map { [$0] }
        switch budget {
        case .free: f.free = true
        case .upTo(let amount): f.maxPrice = Decimal(amount)
        case nil: break
        }
        if freeTrial { f.freeTrial = true }
        return f.normalized
    }

    /// What can be left out to find more, narrowest first.
    var extras: [Extra] {
        Extra.allCases.filter {
            switch $0 {
            case .branch: !branchIds.isEmpty
            case .days: !days.isEmpty
            case .budget: budget != nil
            case .trial: freeTrial
            case .format: format != nil
            case .place: hasPlace
            case .age: age != nil
            }
        }
    }

    mutating func drop(_ extra: Extra) {
        switch extra {
        case .branch: branchIds = []
        case .days: days = []
        case .budget: budget = nil
        case .trial: freeTrial = false
        case .format: format = nil
        case .place: place = CourseSearchRequest()
        case .age: age = nil
        }
    }
}

/// The yellow card at the top of the list, as on the web.
struct FinderCard: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: KursbulSpacing.s3) {
                VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                    Text("finder.card.title").font(KursbulFont.item)
                    Text("finder.card.text").font(KursbulFont.small)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("finder.card.start")
                    .font(KursbulFont.smallStrong)
                    .foregroundStyle(.white)
                    .padding(.horizontal, KursbulSpacing.s4)
                    .frame(minHeight: KursbulSpacing.tapTarget)
                    .background(KursbulColor.band, in: Capsule())
            }
            .foregroundStyle(KursbulColor.onType)
            .padding(.vertical, KursbulSpacing.s1)
        }
        .buttonStyle(.plain)
        .listRowBackground(CourseType.music.color)
    }
}

struct CourseFinderView: View {
    enum Step: Int, CaseIterable { case who, age, interest, branch, place, days, format, budget, results }

    /// Shows the answers' filters on Ara.
    let showAll: (CourseSearchRequest) -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .who
    @State private var answers = FinderAnswers()
    @State private var ageText = ""
    @State private var ageError = false
    @State private var branches: [ReferenceBranch] = []
    @State private var showsAllBranches = false
    @State private var found: PagedResponse<CourseCardResponse>?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KursbulSpacing.s4) {
                Text(question).font(KursbulFont.title).foregroundStyle(KursbulColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                page
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(KursbulSpacing.s4)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(KursbulColor.background)
        .safeAreaInset(edge: .bottom, spacing: 0) { if step != .results { footer } }
        .bandHead { progress }
        .navyBar()
        .pageTitle("finder.title")
        .toolbar {
            // Back on the left, close on the right (owner).
            if step != .who, step != .results {
                ToolbarItem(placement: .topBarLeading) {
                    Button("finder.back") { go(previous) }
                }
            }
            CloseToolbarItem(placement: .topBarTrailing)
        }
    }

    // MARK: Steps

    private var number: Int {
        switch step {
        case .who: 1
        case .age: 2
        case .interest, .branch: 3
        case .place: 4
        case .days: 5
        case .format: 6
        case .budget: 7
        case .results: 8
        }
    }

    /// Done steps green, the current one blue, as on the web.
    private var progress: some View {
        StepProgress(step: number, count: 7)
        .padding(.horizontal)
        .accessibilityElement()
        .accessibilityLabel(Text("finder.progress \(min(number, 7)) \(7)"))
    }

    private var next: Step {
        // Without a kind of course there is no branch to ask for.
        if step == .interest, answers.type == nil { return .place }
        return Step(rawValue: step.rawValue + 1) ?? .results
    }

    private var previous: Step {
        if step == .place, answers.type == nil { return .interest }
        return Step(rawValue: step.rawValue - 1) ?? .who
    }

    private func go(_ to: Step) {
        withAnimation(.snappy(duration: 0.2)) { step = to }
        if to == .results { Task { await load() } }
    }

    private func load() async {
        found = nil
        failed = false
        var request = answers.request.forList(page: 0)
        request.size = 5
        do { found = try await appModel.api.send(PublicCourseEndpoints.search(request: request)) } catch { failed = true }
    }

    private var question: LocalizedStringKey {
        switch step {
        case .who: "finder.who"
        case .age: answers.who == .child ? "finder.age.child" : "finder.age.self"
        case .interest: "finder.interest"
        case .branch: "finder.branch"
        case .place: "finder.place"
        case .days: "finder.days"
        case .format: "finder.format"
        case .budget: "finder.budget"
        case .results: found.map { $0.totalElements > 0 ? "finder.found \($0.totalElements)" : "finder.empty" } ?? "finder.title"
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .who:
            choice("finder.who.self", symbol: "person", color: CourseType.education.color) { pick(.own) }
            choice("finder.who.child", symbol: "figure.and.child.holdinghands", color: CourseType.crafts) { pick(.child) }
        case .age: agePage
        case .interest:
            ForEach(knownCases(CourseType.self), id: \.self) { type in
                choice(verbatim: enumText(type), symbol: type.systemImage, color: type.color) {
                    if answers.type != type { answers.branchIds = []; branches = [] }
                    answers.type = type
                    showsAllBranches = false
                    go(.branch)
                }
            }
        case .branch: branchPage
        case .place:
            VStack(alignment: .leading, spacing: 0) {
                PlaceFields(request: $answers.place, showsNeighborhood: false)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            }
            .labeledPickers()
            .padding(.horizontal, KursbulSpacing.s4)
            .background(KursbulColor.surface, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
        case .days: daysPage
        case .format:
            choice(verbatim: enumText(LessonFormat.group), symbol: "person.3", color: CourseType.sports.color) { answers.format = .group; go(next) }
            choice(verbatim: enumText(LessonFormat.oneToOne), symbol: "person.2", color: CourseType.music.color) { answers.format = .oneToOne; go(next) }
        case .budget: budgetPage
        case .results: results
        }
    }

    private func pick(_ who: FinderAnswers.Who) {
        answers.who = who
        if let age = answers.age, !FinderAnswers.validAge(age, for: who) { answers.age = nil; ageText = "" }
        go(.age)
    }

    @ViewBuilder private var agePage: some View {
        if answers.who == .child {
            WrapLayout {
                ForEach(3...17, id: \.self) { age in
                    chip(Text(verbatim: "\(age)"), on: answers.age == age) { answers.age = age; go(next) }
                }
            }
        } else {
            TextField("finder.age.label", text: $ageText)
                .keyboardType(.numberPad)
                .authField()
            if ageError { Text("finder.age.error").font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
        }
    }

    private var branchPage: some View {
        WrapLayout {
            chip(Text("finder.branch.any"), on: answers.branchIds.isEmpty) { answers.branchIds = [] }
            ForEach(showsAllBranches ? branches : Array(branches.prefix(12))) { branch in
                chip(Text(verbatim: branch.localizedName), on: answers.branchIds.contains(branch.id)) { toggle(&answers.branchIds, [branch.id]) }
            }
            if !showsAllBranches, branches.count > 12 {
                Button { showsAllBranches = true } label: {
                    Image(systemName: "plus")
                        .font(.body.bold())
                        .foregroundStyle(KursbulColor.onPrimary)
                        .frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                        .background(KursbulColor.action, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("finder.more"))
            }
        }
        .task(id: answers.type) {
            guard let type = answers.type, branches.isEmpty else { return }
            let list = ((try? await appModel.api.send(AccountSettingsAPI.branches(type: type.rawValue))) ?? []).sortedByName
            branches = list.filter { $0.featured == true } + list.filter { $0.featured != true }
        }
    }

    private var daysPage: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s4) {
            WrapLayout {
                chip(Text("finder.days.week"), on: answers.days.isSuperset(of: 1...5)) { toggle(&answers.days, Set(1...5)) }
                chip(Text("finder.days.weekend"), on: answers.days.isSuperset(of: 6...7)) { toggle(&answers.days, [6, 7]) }
            }
            WrapLayout {
                ForEach(1...7, id: \.self) { day in
                    chip(Text(verbatim: Calendar.app.weekdaySymbols[day % 7]), on: answers.days.contains(day)) { toggle(&answers.days, [day]) }
                }
            }
        }
    }

    private var budgetPage: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s4) {
            WrapLayout {
                chip(Text("filter.free"), on: answers.budget == .free) { answers.budget = answers.budget == .free ? nil : .free }
                ForEach(FinderAnswers.budgets, id: \.self) { amount in
                    chip(Text("finder.budget.upTo \(moneyText(Decimal(amount)))"), on: answers.budget == .upTo(amount)) {
                        answers.budget = answers.budget == .upTo(amount) ? nil : .upTo(amount)
                    }
                }
            }
            Toggle("finder.budget.trial", isOn: $answers.freeTrial)
                .font(KursbulFont.body)
                .padding(KursbulSpacing.s4)
                .background(KursbulColor.surface, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
        }
    }

    @ViewBuilder private var results: some View {
        if failed {
            Text("page.failed").font(KursbulFont.body)
            FilledButton("action.retry") { Task { await load() } }
        } else if let found {
            if found.items.isEmpty {
                if !answers.extras.isEmpty {
                    Text("finder.empty.hint").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                    WrapLayout {
                        ForEach(answers.extras, id: \.self) { extra in
                            RemovableChip(String(localized: dropText(extra))) { answers.drop(extra); Task { await load() } }
                        }
                    }
                }
            } else {
                VStack(spacing: KursbulSpacing.s3) {
                    ForEach(found.items) { card in
                        NavigationLink { PublicCoursePage(courseId: card.id) } label: {
                            CourseCardRow(card: card, inList: false)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(KursbulSpacing.s4)
                                .background(KursbulColor.surface, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                FilledButton("finder.seeAll") { showAll(answers.request); dismiss() }
            }
            Button("finder.restart") {
                answers = FinderAnswers()
                ageText = ""
                branches = []
                go(.who)
            }
            .font(KursbulFont.button)
            .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func dropText(_ extra: FinderAnswers.Extra) -> String.LocalizationValue {
        switch extra {
        case .branch: "finder.drop.branch"
        case .days: "finder.drop.days"
        case .budget: "finder.drop.budget"
        case .trial: "finder.drop.trial"
        case .format: "finder.drop.format"
        case .place: "finder.drop.place"
        case .age: "finder.drop.age"
        }
    }

    // MARK: Footer and buttons

    private var footer: some View {
        VStack(spacing: KursbulSpacing.s1) {
            if hasNextButton { FilledButton("finder.next", action: advance).disabled(!canGoOn) }
            Button("common.any", action: skip)
                .font(KursbulFont.button)
                .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
        }
        .padding(.horizontal)
        .padding(.vertical, KursbulSpacing.s2)
        .background(KursbulColor.surface)
    }

    private var hasNextButton: Bool {
        switch step {
        case .age: answers.who != .child
        case .branch, .place, .days, .budget: true
        default: false
        }
    }

    private var canGoOn: Bool {
        switch step {
        case .place: answers.hasPlace
        case .days: !answers.days.isEmpty
        default: true
        }
    }

    private func advance() {
        if step == .age {
            guard let age = Int(ageText), FinderAnswers.validAge(age, for: answers.who) else { ageError = true; return }
            ageError = false
            answers.age = age
        }
        go(next)
    }

    private func skip() {
        switch step {
        case .who: answers.who = nil
        case .age: answers.age = nil; ageText = ""; ageError = false
        case .interest: answers.type = nil; answers.branchIds = []
        case .branch: answers.branchIds = []
        case .place: answers.place = CourseSearchRequest()
        case .days: answers.days = []
        case .format: answers.format = nil
        case .budget: answers.budget = nil; answers.freeTrial = false
        case .results: break
        }
        go(next)
    }

    /// All on, or all off when they were.
    private func toggle(_ set: inout Set<Int>, _ values: Set<Int>) {
        if set.isSuperset(of: values) { set.subtract(values) } else { set.formUnion(values) }
    }

    private func choice(_ title: LocalizedStringKey, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        choice(Text(title), symbol, color, action)
    }

    private func choice(verbatim title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        choice(Text(verbatim: title), symbol, color, action)
    }

    private func choice(_ title: Text, _ symbol: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: KursbulSpacing.s4) {
                ColorSymbol(symbol: symbol, color: color, size: KursbulSpacing.tapTarget)
                title.font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(KursbulColor.faint).accessibilityHidden(true)
            }
            .padding(KursbulSpacing.s3)
            .background(KursbulColor.surface, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func chip(_ title: Text, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title.font(KursbulFont.button)
                .foregroundStyle(on ? KursbulColor.onPrimary : KursbulColor.ink)
                .padding(.horizontal, KursbulSpacing.s4)
                .frame(minWidth: KursbulSpacing.s7, minHeight: KursbulSpacing.tapTarget)
                .background(on ? KursbulColor.action : KursbulColor.surface, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private extension CourseType {
    static var crafts: Color { CourseType.craftsHobbies.color }
}

private struct LabeledPickerRow: ViewModifier {
    func body(content: Content) -> some View {
        content.pickerStyle(.navigationLink).foregroundStyle(KursbulColor.ink)
    }
}

private extension View {
    /// Outside a form a menu picker hides its title; the row style keeps "İl  Tüm Türkiye".
    func labeledPickers() -> some View { modifier(LabeledPickerRow()) }
}
