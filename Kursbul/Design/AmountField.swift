import KursbulKit
import SwiftUI

/// Money in a form: "1.250,50" and "1250,5" both work (`AmountInput`). Something unreadable is nil, and says so under the field.
struct AmountField: View {
    let title: LocalizedStringKey
    @Binding var typed: String

    init(_ title: LocalizedStringKey, typed: Binding<String>) {
        self.title = title
        _typed = typed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
            LabeledField(title) { TextField("", text: $typed).keyboardType(.decimalPad) }
            if let problem { Text(problem).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
        }
    }

    private var problem: LocalizedStringKey? {
        switch AmountInput.read(typed) {
        case .success, .failure(.empty): nil
        case .failure(.invalid): "amount.invalid"
        case .failure(.zero): "amount.zero"
        case .failure(.tooLarge): "amount.tooLarge"
        case .failure(.decimals): "amount.decimals"
        }
    }
}

/// The same field for a form that keeps the number.
struct DecimalField: View {
    let title: LocalizedStringKey
    @Binding var amount: Decimal?
    /// False while something is typed that is no amount, so a form does not save it as "nothing".
    @Binding var isReadable: Bool
    @State private var typed = ""

    init(_ title: LocalizedStringKey, amount: Binding<Decimal?>, isReadable: Binding<Bool> = .constant(true)) {
        self.title = title
        _amount = amount
        _isReadable = isReadable
    }

    var body: some View {
        AmountField(title, typed: $typed)
            .onChange(of: typed) {
                amount = try? AmountInput.read(typed).get()
                isReadable = amount != nil || typed.allSatisfy(\.isWhitespace)
            }
            .onChange(of: amount, initial: true) { _, new in
                if (try? AmountInput.read(typed).get()) != new { typed = amountInputText(new) }
            }
    }
}

func amountInputText(_ amount: Decimal?) -> String { AmountInput.text(amount, decimalMark: Locale.app.decimalSeparator ?? ",") }
