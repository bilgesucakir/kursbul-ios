import Foundation
import Testing
@testable import KursbulKit

@Suite struct AmountInputTests {
    @Test func readsMoneyAsPeopleWriteIt() throws {
        let cases: [(String, String)] = [("1250,50", "1250.5"), ("1250.50", "1250.5"), ("1.250,50", "1250.5"), ("1,250.50", "1250.5"),
                                         ("1.800", "1800"), ("1800 TL", "1800"), ("₺600", "600"), (" 12,5 ", "12.5"), ("1.000.000", "1000000")]
        for (typed, wanted) in cases { #expect(AmountInput.read(typed) == .success(try #require(Decimal(string: wanted))), "\(typed)") }
    }

    @Test func refusesWhatIsNotAnAmount() {
        #expect(AmountInput.read("  ") == .failure(.empty))
        for typed in ["abc", "12,", "1,234,5", "12.5.0", "0.800", "1.250.50"] { #expect(AmountInput.read(typed) == .failure(.invalid), "\(typed)") }
        for typed in ["0", "0,00"] { #expect(AmountInput.read(typed) == .failure(.zero), "\(typed)") }
        for typed in ["1000001", "1.000.000,01", "12345678901"] { #expect(AmountInput.read(typed) == .failure(.tooLarge), "\(typed)") }
        for typed in ["1,2345", "1.250,505"] { #expect(AmountInput.read(typed) == .failure(.decimals), "\(typed)") }
    }

    @Test func writesTheAmountBack() {
        #expect(AmountInput.text(Decimal(string: "1250.5"), decimalMark: ",") == "1250,5")
        #expect(AmountInput.text(1800, decimalMark: ",") == "1800")
        #expect(AmountInput.text(nil, decimalMark: ",") == "")
    }
}
