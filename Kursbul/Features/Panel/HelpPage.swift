import SwiftUI

/// Yardım: what the guides of the panel will cover (web `HelpView.vue`). The guides themselves are not written yet.
struct HelpPage: View {
    private static let topics = ["info", "courses", "applications", "students", "attendance", "dues", "equipment", "space"]

    var body: some View {
        KursbulList {
            Section { Text("help.soon").foregroundStyle(KursbulColor.muted) }
            KursbulSection("help.guides") {
                ForEach(Self.topics, id: \.self) { topic in
                    TitledRow(localizedValue("help." + topic), localizedValue("help.\(topic).text")).accessibilityElement(children: .combine)
                }
            }
            KursbulSection("help.faq") { Text("help.faq.soon").foregroundStyle(KursbulColor.muted) }
        }
        .pageTitle("kurum.help")
    }
}
