import KursbulKit
import SwiftUI

// The shared look (docs/roadmap.md section 1): Design 3.0 colours and type around native iOS controls.

extension View {
    /// Native navigation bar on the navy head: white title and buttons in both themes.
    /// Always the small title: the system hides a large title behind a bar with its own background.
    func navyBar() -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(KursbulColor.band, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }

    /// A native list on the page colour.
    func kursbulList() -> some View {
        scrollContentBackground(.hidden)
            .background(KursbulColor.background)
    }
}

extension View {
    /// A one-line row in a list: 52 pt high, grows with larger text.
    func compactRow() -> some View {
        frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
            .listRowInsets(EdgeInsets(top: KursbulSpacing.s1, leading: KursbulSpacing.s4, bottom: KursbulSpacing.s1, trailing: KursbulSpacing.s4))
    }
}

extension View {
    /// How many are waiting behind a row, before its arrow (`.badge` would stand after it).
    func rowCount(_ count: Int) -> some View {
        HStack(spacing: KursbulSpacing.s2) {
            self
            if count > 0 {
                Spacer(minLength: KursbulSpacing.s2)
                Text(verbatim: "\(count)").font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.primary).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Örnek Spor ve Sanat" -> "ÖS": the first letters of the first two words that start with a letter.
func initials(_ name: String) -> String {
    name.split(whereSeparator: \.isWhitespace)
        .filter { $0.first?.isLetter == true }
        .prefix(2)
        .compactMap { $0.first.map(String.init) }
        .joined()
        .uppercased(with: Locale(identifier: "tr_TR"))
}

/// A picture, or the kurum's initials on a colour.
struct LogoSquare: View {
    let name: String
    var url: String?
    var color: Color = CourseType.education.color
    @ScaledMetric(relativeTo: .headline) private var size = KursbulSpacing.logo

    var body: some View {
        ZStack {
            color
            Text(initials(name)).font(KursbulFont.item).foregroundStyle(KursbulColor.onType)
            RemoteImage(url: url)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: KursbulSpacing.logoRadius, style: .continuous))
        // The line under a list row starts at the square, not at the letters in it.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityHidden(true)
    }
}

/// The one main action of a page, over its whole width. While `isBusy` it shows a spinner and cannot be pressed.
struct FilledButton: View {
    let title: LocalizedStringKey
    let symbol: String?
    let isBusy: Bool
    let look: Look
    let action: () -> Void

    /// Green is "Mesaj gönder", as on the web.
    enum Look { case blue, green }

    init(_ title: LocalizedStringKey, symbol: String? = nil, isBusy: Bool = false, look: Look = .blue, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.isBusy = isBusy
        self.look = look
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if isBusy {
                    ProgressView()
                } else {
                    HStack(spacing: KursbulSpacing.s2) {
                        if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                        Text(title)
                    }
                    .font(KursbulFont.button)
                }
            }
            .frame(maxWidth: .infinity, minHeight: KursbulSpacing.s6)
        }
        .filledStyle(look == .green ? CourseType.sports.color : KursbulColor.action, ink: look == .green ? KursbulColor.onType : KursbulColor.onPrimary)
        .disabled(isBusy)
    }
}

/// "Mesaj gönder": green, with the paper plane of the web and Android.
struct MessageButton: View {
    var title: LocalizedStringKey = "course.message"
    var isBusy = false
    let action: () -> Void

    var body: some View { FilledButton(title, symbol: "paperplane", isBusy: isBusy, look: .green, action: action) }
}

extension View {
    func filledStyle(_ fill: Color = KursbulColor.action, ink: Color = KursbulColor.onPrimary) -> some View {
        buttonStyle(FilledCapsule(fill: fill, ink: ink))
            .padding(.vertical, KursbulSpacing.s1)
            // A line right under a filled button would start at its text.
            .listRowSeparator(.hidden)
    }
}

/// The system's own filled button has no visible ground on a half sheet while it is off, so the ground is ours.
private struct FilledCapsule: ButtonStyle {
    let fill: Color
    let ink: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minHeight: KursbulSpacing.s6)
            .foregroundStyle(isEnabled ? ink : KursbulColor.muted)
            .tint(isEnabled ? ink : KursbulColor.muted)
            .padding(.horizontal, KursbulSpacing.s3)
            .padding(.vertical, 7)
            .background(isEnabled ? fill : KursbulColor.sunk, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// A small word on a tint: a branch, a status.
struct TintLabel: View {
    let text: String
    var fill: Color = KursbulColor.primarySoft
    var ink: Color = KursbulColor.primary

    var body: some View {
        Text(text)
            .font(KursbulFont.label)
            .foregroundStyle(ink)
            .padding(.horizontal, KursbulSpacing.s2)
            .padding(.vertical, KursbulSpacing.s1)
            .background(fill, in: Capsule())
    }
}

/// The five course types as a sideways row on the navy head. Nothing chosen means all of them.
struct TypePills: View {
    @Binding var selection: [CourseType]?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: KursbulSpacing.s2) {
                ForEach(CourseType.allCases.filter { $0 != .unknown }, id: \.self) { type in
                    pill(type)
                }
            }
            .padding(.horizontal)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("search.types"))
        }
        .scrollIndicators(.hidden)
    }

    private func pill(_ type: CourseType) -> some View {
        let on = selection?.contains(type) ?? false
        return Button {
            var list = selection ?? []
            if on { list.removeAll { $0 == type } } else { list.append(type) }
            selection = list.isEmpty ? nil : list
        } label: {
            Label { Text(enumText(type)) } icon: {
                Image(systemName: type.systemImage).foregroundStyle(on ? KursbulColor.onType : type.color)
            }
            .font(KursbulFont.smallStrong)
            .foregroundStyle(on ? KursbulColor.onType : .white)
            .padding(.horizontal, KursbulSpacing.s4)
            .frame(minHeight: KursbulSpacing.tapTarget)
            .background(on ? type.color : .white.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The label of a tab: an outline symbol, filled while the tab is open (owner, 2026-12-27). A tab bar fills every symbol by itself, so the symbol is drawn into a plain image first.
struct TabLabel: View {
    private let title: LocalizedStringKey
    private let symbol: String
    private let selected: Bool

    init(_ title: LocalizedStringKey, symbol: String, selected: Bool) {
        self.title = title
        self.symbol = symbol
        self.selected = selected
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(uiImage: picture)
        }
    }

    private var picture: UIImage {
        let look = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium, scale: .large)
        let filled = selected ? UIImage(systemName: symbol + ".fill", withConfiguration: look) : nil
        guard let image = filled ?? UIImage(systemName: symbol, withConfiguration: look) else { return UIImage() }
        return UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }.withRenderingMode(.alwaysTemplate)
    }
}
