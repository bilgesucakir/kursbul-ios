import KursbulKit
import SwiftUI

// A list that has nothing yet, and downloads that would be empty.

/// The page of a list with nothing in it yet: what will be here and the one way to begin, without search, filter or Sırala.
struct BlankList<Extra: View, More: View>: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey?
    let extra: Extra
    let more: More

    /// `more`: sections of their own under it.
    init(_ title: LocalizedStringKey, _ text: LocalizedStringKey? = nil, @ViewBuilder extra: () -> Extra = { EmptyView() },
         @ViewBuilder more: () -> More = { EmptyView() }) {
        self.title = title
        self.text = text
        self.extra = extra()
        self.more = more()
    }

    var body: some View {
        KursbulList {
            Section {
                BlankText(title, text)
                extra
            }
            more
        }
    }
}

/// The two lines of a list that has nothing yet.
struct BlankText: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey?

    init(_ title: LocalizedStringKey, _ text: LocalizedStringKey? = nil) {
        self.title = title
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
            Text(title).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
            if let text { Text(text).foregroundStyle(KursbulColor.muted) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A short explanation as lines under a title: numbered when it is an order.
struct StepsCard: View {
    let title: LocalizedStringKey
    let steps: [LocalizedStringKey]
    let note: LocalizedStringKey
    let isNumbered: Bool

    var body: some View {
        Section {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: KursbulSpacing.s3) {
                    if isNumbered {
                        Text(verbatim: "\(index + 1)").font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.primary).monospacedDigit()
                    } else {
                        Image(systemName: "checkmark").imageScale(.small).foregroundStyle(KursbulColor.primary).accessibilityHidden(true)
                    }
                    Text(step)
                }
                .accessibilityElement(children: .combine)
            }
        } header: { SectionHeading(title) } footer: { Text(note) }
    }
}

/// Shows `blank` instead of the list once the list says it has nothing, and asks the list again when `reload` changes.
struct BlankOr<Blank: View, Content: View>: View {
    @Binding var isBlank: Bool
    @Binding var reload: Int
    @ViewBuilder let blank: Blank
    @ViewBuilder let content: Content

    var body: some View {
        // A stack, not a group: what stands on it must not be told that it appeared each time the two change places.
        ZStack {
            if isBlank { blank } else { content }
        }
        .onChange(of: reload) { isBlank = false }
        .refreshable { reload += 1 }
        .reloadOnReturn($reload)
    }
}

extension View {
    /// Off when there is surely nothing to download (owner 2026-12-29). A failed check leaves it on.
    func offWhenNothing(_ hasAny: (@Sendable () async throws -> Bool)?) -> some View { modifier(OffWhenNothing(hasAny: hasAny)) }
}

private struct OffWhenNothing: ViewModifier {
    let hasAny: (@Sendable () async throws -> Bool)?
    @State private var isOff = false

    func body(content: Content) -> some View {
        content
            .disabled(isOff)
            .onAppear {
                guard let hasAny else { return }
                Task { isOff = await Self.isNothing(hasAny) }
            }
    }

    static func isNothing(_ hasAny: @Sendable () async throws -> Bool) async -> Bool {
        do { return try await !hasAny() } catch { return false }
    }
}
