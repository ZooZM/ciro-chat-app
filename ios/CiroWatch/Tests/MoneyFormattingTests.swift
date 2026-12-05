import XCTest
@testable import CiroWatch_Watch_App

nonisolated final class MoneyFormattingTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let arabic = Locale(identifier: "ar_SA")

    func testEnglishAlwaysShowsTwoDecimals() {
        XCTAssertEqual(Money.text(2_500, locale: english), "25.00")
        XCTAssertEqual(Money.text(5, locale: english), "0.05")
        XCTAssertEqual(Money.text(0, locale: english), "0.00")
        XCTAssertEqual(Money.text(123_456, locale: english), "1,234.56")
        XCTAssertEqual(Money.text(1_000_000, locale: english), "10,000.00")
    }

    func testArabicAlwaysShowsTwoDecimals() {
        for halalas in [0, 5, 2_500, 2_550, 123_456] {
            let text = Money.text(halalas, locale: arabic)
            let separator = arabic.decimalSeparator ?? "."
            let parts = text.components(separatedBy: separator)
            XCTAssertEqual(parts.count, 2, "\(halalas) → \(text)")
            let fraction = parts.last?.filter(\.isNumber) ?? ""
            XCTAssertEqual(fraction.count, 2, "\(halalas) → \(text)")
        }
    }

    func testArabicMatchesEnglishValue() {
        let text = Money.text(2_550, locale: arabic)
        let western = String(text.compactMap { character -> Character? in
            guard let value = character.wholeNumberValue else { return nil }
            return Character(String(value))
        })
        XCTAssertEqual(western, "2550")
    }

    func testAmountIsExactDecimalFromIntegerHalalas() {
        XCTAssertEqual(Money.amount(1), Decimal(string: "0.01"))
        XCTAssertEqual(Money.amount(999_999_999), Decimal(string: "9999999.99"))
    }

    func testWholeTextForPresets() {
        XCTAssertEqual(
            RequestAmountView.presetsHalalas.map { Money.wholeText($0, locale: english) },
            ["5", "10", "20", "50"])
    }
}
