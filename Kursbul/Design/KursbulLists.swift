import KursbulKit
import SwiftUI

// The frame of every list and form page, and the rows they share. Pages use these instead of `List`, `Form` and `Section("…")`,
// so the look changes in one place. Controls stay native.

/// A native grouped list: navy bar, page colour, our cards and text.
struct KursbulList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.listRowBackground(KursbulColor.surface) }
            .listStyle(.insetGrouped)
            .kursbulPage()
    }
}

/// The same for a form.
struct KursbulForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(KursbulColor.surface) }
            .scrollDismissesKeyboard(.interactively)
            .kursbulPage()
    }
}

private extension View {
    func kursbulPage() -> some View {
        font(KursbulFont.body)
            .contentMargins(.top, KursbulSpacing.s4, for: .scrollContent)
            .bandFoot()
            .kursbulList()
            .navyBar()
    }
}

/// A section with our heading.
struct KursbulSection<Content: View>: View {
    let title: LocalizedStringKey
    /// The first thing on its page.
    let isFirst: Bool
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, isFirst: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.isFirst = isFirst
        self.content = content()
    }

    var body: some View {
        Section { content } header: { SectionHeading(title, isFirst: isFirst) }
    }
}

struct SectionHeading: View {
    private let text: Text
    private let isFirst: Bool

    init(_ title: LocalizedStringKey, isFirst: Bool = false) { text = Text(title); self.isFirst = isFirst }
    init(verbatim title: String, isFirst: Bool = false) { text = Text(verbatim: title); self.isFirst = isFirst }

    var body: some View {
        text.font(KursbulFont.item).textCase(nil).modifier(OnBandHeading(isFirst: isFirst))
    }
}

// MARK: Status

/// A status is always a word; the tint only helps (web `StatusText`): good green, a negative end red, waiting for a tryout amber.
enum StatusTone {
    case good, bad, waiting, neutral

    var ink: Color {
        switch self {
        case .good: KursbulColor.success
        case .bad: KursbulColor.error
        case .waiting: KursbulColor.warning
        case .neutral: KursbulColor.muted
        }
    }

    var fill: Color {
        switch self {
        case .good, .bad: ink.opacity(0.12)
        case .waiting: KursbulColor.warningSoft
        case .neutral: KursbulColor.sunk
        }
    }
}

struct StatusLabel: View {
    let text: String
    let tone: StatusTone
    /// The full colour of the user side (web `.d3-theme .pill`); nil takes the one of the tone.
    var lively: LivelyFill?
    @Environment(\.lively) private var isLively

    enum LivelyFill { case sky, blue, yellow, green, coral, orange }

    var body: some View {
        if isLively, let fill = lively ?? tone.lively {
            TintLabel(text: text, fill: fill.color, ink: fill == .blue ? KursbulColor.onPrimary : KursbulColor.onType)
        } else {
            TintLabel(text: text, fill: tone.fill, ink: tone.ink)
        }
    }
}

extension StatusTone {
    var lively: StatusLabel.LivelyFill? {
        switch self {
        case .good: .green
        case .bad: .coral
        case .waiting: .yellow
        case .neutral: nil
        }
    }
}

extension StatusLabel.LivelyFill {
    var color: Color {
        switch self {
        case .sky: CourseType.education.color
        case .blue: KursbulColor.action
        case .yellow: CourseType.music.color
        case .green: CourseType.sports.color
        case .coral: CourseType.art.color
        case .orange: CourseType.craftsHobbies.color
        }
    }
}

extension ApplicationStatus {
    private var livelyFill: StatusLabel.LivelyFill? {
        switch self {
        case .submitted: .sky
        case .inReview: .blue
        case .left: .orange
        default: nil
        }
    }

    var tone: StatusTone {
        switch self {
        case .accepted: .good
        case .tryoutPending: .waiting
        case .submitted, .inReview, .unknown: .neutral
        default: .bad
        }
    }

    var statusLabel: StatusLabel { StatusLabel(text: localizedValue("status.app." + rawValue), tone: tone, lively: livelyFill) }
}

extension CourseStatus {
    var statusLabel: StatusLabel { StatusLabel(text: String(localized: label), tone: self == .published ? .good : .neutral) }
}

extension CourseJoinStatus {
    var statusLabel: StatusLabel {
        let tone: StatusTone = switch self {
        case .accepted: .good
        case .rejected, .withdrawn, .expired: .bad
        case .pending, .unknown: .neutral
        }
        return StatusLabel(text: enumText(self), tone: tone, lively: self == .pending ? .yellow : nil)
    }
}

// MARK: Rows

/// A name in bold with quiet lines under it. Empty lines are left out.
struct TitledRow<Extra: View>: View {
    let title: String
    let lines: [String?]
    @ViewBuilder let extra: Extra

    init(_ title: String, _ lines: String?..., @ViewBuilder extra: () -> Extra = { EmptyView() }) {
        self.title = title
        self.lines = lines
        self.extra = extra()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
            Text(title).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
            ForEach(Array(lines.compactMap { $0 }.filter { !$0.isEmpty }.enumerated()), id: \.offset) { _, line in
                Text(line).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
            }
            extra
        }
        .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
    }
}

/// One conversation in Mesajlar, on both sides.
struct ConversationRowView: View {
    let name: String
    let course: String?
    let preview: String?
    let date: Date?
    let unread: Int
    let blocked: Bool
    var color: Color = CourseType.education.color
    var logo: String?
    /// Instead of the date: "14:05", "Dün", "9 Ara".
    var time: String?
    @Environment(\.lively) private var lively

    var body: some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            LogoSquare(name: name, url: logo, color: color)
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                    Spacer(minLength: KursbulSpacing.s2)
                    Text(time ?? shortDate(date)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
                if let course { Text(course).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                if let preview {
                    Text(preview).lineLimit(2)
                        .font(unread > 0 ? KursbulFont.smallStrong : KursbulFont.small)
                        .foregroundStyle(KursbulColor.ink)
                }
                if unread > 0 {
                    TintLabel(text: String(localized: "messages.unread \(unread)"), fill: lively ? CourseType.art.color : KursbulColor.primarySoft,
                              ink: lively ? KursbulColor.onType : KursbulColor.primary)
                }
                if blocked { StatusLabel(text: String(localized: "messages.blocked"), tone: .neutral) }
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Chat

/// One message, on both sides: ours on the right on a blue tint, theirs on the left on a card.
struct ChatBubble: View {
    let text: String
    let own: Bool
    var sender: String?
    let date: Date?
    /// Instead of the date and time, where the day stands above the messages.
    var time: String?

    var body: some View {
        HStack {
            if own { Spacer(minLength: KursbulSpacing.s7) }
            VStack(alignment: own ? .trailing : .leading, spacing: KursbulSpacing.s1) {
                if !own, let sender { Text(sender).font(KursbulFont.label).foregroundStyle(KursbulColor.muted) }
                Text(text)
                    .font(KursbulFont.body)
                    .foregroundStyle(own ? KursbulColor.onPrimary : KursbulColor.ink)
                    .padding(.horizontal, KursbulSpacing.s3)
                    .padding(.vertical, KursbulSpacing.s2)
                    .background(own ? KursbulColor.action : KursbulColor.surface,
                                in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
                Text(time ?? dateTimeText(date) ?? "").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
            }
            if !own { Spacer(minLength: KursbulSpacing.s7) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The field and send button under a chat.
struct ChatComposer: View {
    let placeholder: LocalizedStringKey
    @Binding var draft: String
    let limit: Int
    let isBusy: Bool
    let send: () async -> Void
    @Environment(\.lively) private var lively

    var body: some View {
        HStack(alignment: .bottom, spacing: KursbulSpacing.s2) {
            TextField(placeholder, text: $draft, prompt: fieldPrompt(placeholder), axis: .vertical)
                .lineLimit(1...5)
                .authField()
            Button { Task { await send() } } label: {
                Image(systemName: "arrow.up")
                    .font(.body.bold())
                    .foregroundStyle(lively ? KursbulColor.onType : KursbulColor.onPrimary)
                    .frame(width: AuthShape.height, height: AuthShape.height)
                    // Green on the user side, as on the web.
                    .background(lively ? CourseType.sports.color : KursbulColor.action, in: Circle())
                    .opacity(canSend ? 1 : 0.4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("action.send"))
            .disabled(!canSend)
        }
        .padding(.horizontal)
        .padding(.vertical, KursbulSpacing.s2)
        .background(KursbulColor.surface)
    }

    private var canSend: Bool {
        !isBusy && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.count <= limit
    }
}

/// Where a conversation belongs, above its messages: the kurum and the course as links.
struct ThreadLinks<Links: View>: View {
    @ViewBuilder let links: Links

    var body: some View {
        HStack(spacing: KursbulSpacing.s4) { links; Spacer(minLength: 0) }
            .padding(.horizontal)
            .background(KursbulColor.surface)
    }
}

struct ThreadLink<Page: View>: View {
    private let title: Text
    private let symbol: String
    private let page: () -> Page

    init(_ title: LocalizedStringKey, symbol: String, @ViewBuilder page: @escaping () -> Page) {
        (self.title, self.symbol, self.page) = (Text(title), symbol, page)
    }

    init(verbatim title: String, symbol: String, @ViewBuilder page: @escaping () -> Page) {
        (self.title, self.symbol, self.page) = (Text(verbatim: title), symbol, page)
    }

    var body: some View {
        NavigationLink(destination: page) {
            Label { title.lineLimit(1) } icon: { Image(systemName: symbol) }
                .font(KursbulFont.small)
                .foregroundStyle(KursbulColor.primary)
                .frame(minHeight: KursbulSpacing.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "240 karakter kaldı" under a long text.
struct CharactersLeft: View {
    let text: String
    let limit: Int

    var body: some View {
        let left = limit - text.count
        Text("text.charsLeft \(max(left, 0))").font(KursbulFont.small).foregroundStyle(left < 0 ? KursbulColor.error : KursbulColor.muted)
    }
}

/// A field whose value says nothing by itself (a number, a phone): the name on the left, the value on the right.
struct LabeledField<Field: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let field: Field

    init(_ title: LocalizedStringKey, @ViewBuilder field: () -> Field) {
        self.title = title
        self.field = field()
    }

    var body: some View {
        LabeledContent {
            field.multilineTextAlignment(.trailing).foregroundStyle(KursbulColor.ink).accessibilityLabel(Text(title))
        } label: {
            Text(title).foregroundStyle(KursbulColor.ink)
        }
    }
}
