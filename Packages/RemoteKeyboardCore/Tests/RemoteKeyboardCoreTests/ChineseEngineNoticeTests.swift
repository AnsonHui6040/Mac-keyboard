import XCTest

@testable import RemoteKeyboardCore

final class ChineseEngineNoticeTests: XCTestCase {
    func testNoticeShowsOnlyOnTheChinesePageForTheFailedMethod() {
        XCTAssertEqual(
            ChineseEngineNotice.text(page: .chinese, method: .pinyin, failed: .pinyin),
            ChineseEngineNotice.keyedUnavailableText)
        XCTAssertEqual(
            ChineseEngineNotice.text(page: .chinese, method: .quick, failed: .quick),
            ChineseEngineNotice.quickUnavailableText)
        XCTAssertNil(ChineseEngineNotice.text(page: .english, method: .pinyin, failed: .pinyin))
        XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: .zhuyin, failed: .pinyin))
        XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: .handwriting, failed: .handwriting))
        XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: .pinyin, failed: nil))
    }

    func testNoticeWording() {
        XCTAssertEqual(ChineseEngineNotice.keyedUnavailableText, "中文輸入暫時無法使用，請到 App 改用手寫")
        XCTAssertEqual(ChineseEngineNotice.quickUnavailableText, "速成字碼表無法載入")
    }

    func testEveryKeyedMethodHasANotice() {
        for method in ChineseInputMethodID.allCases where method.isKeyed {
            XCTAssertNotNil(ChineseEngineNotice.text(page: .chinese, method: method, failed: method), method.rawValue)
        }
    }

    func testSymbolsPageOpenedFromTheChinesePageShowsNoNotice() {
        XCTAssertNil(ChineseEngineNotice.text(page: .symbols(origin: .chinese), method: .pinyin, failed: .pinyin))
    }

    func testNoMethodShowsNoNotice() {
        XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: nil, failed: nil))
        XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: nil, failed: .pinyin))
    }
}
