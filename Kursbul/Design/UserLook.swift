import KursbulKit
import SwiftUI

// The user side's livelier look (owner, 2026-12-27): native controls with the web's Design 3.0 colours at full strength.
// The kurum paneli stays quiet, so shared rows and pages read `lively` and change only on the user side.

private struct LivelyKey: EnvironmentKey {
    static let defaultValue = false
}

private struct OpenSearchKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

extension EnvironmentValues {
    var lively: Bool {
        get { self[LivelyKey.self] }
        set { self[LivelyKey.self] = newValue }
    }

    /// Goes to the Ara tab, from an empty list.
    var openSearch: (@MainActor @Sendable () -> Void)? {
        get { self[OpenSearchKey.self] }
        set { self[OpenSearchKey.self] = newValue }
    }
}

/// The five course type colours in a thin line at the foot of the navy band, as on the web and Android.
struct TypeStripe: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach(knownCases(CourseType.self), id: \.self) { $0.color }
        }
        .frame(height: KursbulSpacing.stripe)
        .accessibilityHidden(true)
    }
}

/// Where the band's foot is while its list scrolls.
@MainActor @Observable
final class BandFootState {
    fileprivate(set) var scrolled: CGFloat = 0
    /// The height of a heading above the first card; the band grows by it.
    fileprivate(set) var heading: CGFloat = 0
}

private struct BandFoot: View {
    let state: BandFootState

    var body: some View {
        let pulled = max(0, -state.scrolled)
        VStack(spacing: 0) {
            KursbulColor.band
            TypeStripe()
        }
        .frame(height: KursbulSpacing.s4 + state.heading + KursbulSpacing.overlap + pulled)
        .offset(y: min(0, -state.scrolled))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The navy goes on under the top of a list and scrolls away with it, so the first card rises over the band and its stripe.
/// The list needs a top content margin of `s4`. iOS 17 cannot follow a list's scrolling: there the list has no stripe, as a flat line is not our look (owner).
private struct BandFootModifier: ViewModifier {
    @Environment(\.lively) private var lively
    @State private var state = BandFootState()

    func body(content: Content) -> some View {
        if !lively {
            content
        } else if #available(iOS 18, *) {
            content
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, now in state.scrolled = now }
                .background { BandFoot(state: state) }
                .environment(state)
                .listSectionSpacing(KursbulSpacing.s4)
        } else {
            content.listSectionSpacing(KursbulSpacing.s4)
        }
    }
}

/// A heading above the first card of a list stands on the navy, so it is white there.
struct OnBandHeading: ViewModifier {
    let isFirst: Bool
    @Environment(BandFootState.self) private var state: BandFootState?

    func body(content: Content) -> some View {
        if isFirst, let state {
            content
                .foregroundStyle(.white)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { state.heading = $0 + KursbulSpacing.s2 }
                .onDisappear { state.heading = 0 }
        } else {
            content.foregroundStyle(KursbulColor.ink)
        }
    }
}

extension View {
    /// On the user side: the first card of this list rises over the band. Put it before the page colour.
    func bandFoot() -> some View { modifier(BandFootModifier()) }

    /// Controls on the navy that goes on under the navigation bar.
    func bandHead(isShown: Bool = true, @ViewBuilder _ content: () -> some View) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if isShown {
                content()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, KursbulSpacing.s3)
                    .background(KursbulColor.band)
                    .environment(\.colorScheme, .dark)
            }
        }
    }

    /// A pill on the navy; white when what it stands for is on.
    func bandPill(on: Bool = false) -> some View {
        font(KursbulFont.smallStrong)
            .lineLimit(1)
            .foregroundStyle(on ? KursbulColor.band : .white)
            .padding(.horizontal, KursbulSpacing.s4)
            .frame(minHeight: KursbulSpacing.tapTarget)
            .background(on ? Color.white : .white.opacity(0.14), in: Capsule())
            .contentShape(Capsule())
    }
}

/// One choice out of a few, as a sideways row of pills on the navy.
struct BandTabs<Value: Hashable>: View {
    let label: LocalizedStringKey
    let options: [(value: Value, title: LocalizedStringKey)]
    @Binding var selection: Value

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: KursbulSpacing.s2) {
                    ForEach(options, id: \.value) { option in
                        Button { selection = option.value } label: { Text(option.title).bandPill(on: option.value == selection) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(option.value == selection ? .isSelected : [])
                            .id(option.value)
                    }
                }
                .padding(.horizontal)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(label))
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection) { _, value in withAnimation { proxy.scrollTo(value, anchor: .center) } }
        }
    }
}

/// The filter at the top left of a page, filled while a filter is on.
struct FilterSymbol: View {
    let on: Bool

    var body: some View {
        Image(systemName: on ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
            .foregroundStyle(.white)
            .accessibilityLabel(Text("search.filter"))
    }
}

/// The order of a list, beside its filter.
struct SortSymbol: View {
    var body: some View {
        Image(systemName: "arrow.up.arrow.down").foregroundStyle(.white).accessibilityLabel(Text("search.sort"))
    }
}

/// A menu row: on the user side the symbol sits on a colour, as in the iOS Settings app.
struct MenuLabel: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color
    @Environment(\.lively) private var lively
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 32

    init(_ title: LocalizedStringKey, symbol: String, color: Color) {
        self.title = title
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        if lively {
            Label { Text(title) } icon: { ColorSymbol(symbol: symbol, color: color, size: size) }
        } else {
            Label { Text(title).foregroundStyle(KursbulColor.ink) } icon: { Image(systemName: symbol).foregroundStyle(KursbulColor.primary) }
        }
    }
}

/// A dark symbol on a filled colour.
struct ColorSymbol: View {
    let symbol: String
    let color: Color
    let size: CGFloat
    var ink: Color = KursbulColor.onType

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The day and month of an event on navy.
struct DateBlock: View {
    let date: Date
    @ScaledMetric(relativeTo: .headline) private var size = KursbulSpacing.logo

    var body: some View {
        VStack(spacing: 0) {
            Text(date.formatted(.dateTime.locale(.app).day())).font(KursbulFont.section)
            Text(date.formatted(.dateTime.locale(.app).month(.abbreviated))).font(KursbulFont.label)
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(KursbulColor.band, in: RoundedRectangle(cornerRadius: KursbulSpacing.logoRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The square of a course: its type's symbol on its type's colour.
struct TypeSquare: View {
    let type: CourseType?
    @ScaledMetric(relativeTo: .headline) private var size = KursbulSpacing.logo

    var body: some View {
        let type = type ?? .unknown
        ColorSymbol(symbol: type.systemImage, color: type.color, size: size)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}

/// A kurum without a logo keeps one of the five colours everywhere (web `hueClass`: the same sum, so the same colour).
func kurumColor(_ id: UUID?) -> Color {
    guard let id else { return CourseType.education.color }
    let sum = id.uuidString.lowercased().unicodeScalars.reduce(UInt32(0)) { $0 &* 31 &+ $1.value }
    let types = knownCases(CourseType.self)
    return types[Int(sum % UInt32(types.count))].color
}

/// Lays small buttons side by side and goes to a new line when the row is full.
struct WrapLayout: Layout {
    var spacing: CGFloat = KursbulSpacing.s2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, place(subviews, width: bounds.width).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), frames)
    }
}
