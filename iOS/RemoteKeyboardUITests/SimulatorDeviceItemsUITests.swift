import XCTest

/// Device-test items that can be checked on the simulator (docs/superpowers/verification/2026-12-06-simulator-device-items.md).
/// Every case names its item id (SIM-xx) in the test name. The keyboard is the real extension in Local mode typing into
/// the app's 測試輸入 field. Screenshots are kept as attachments. Observations are plain `RKSIM ` lines (printed and
/// attached as `rksim-<test>.txt`); candidate strings in them come from the test side only, the product logs nothing.
/// Expected candidates come from `ime/rime/*.dict.yaml` and `ime/sources/colloquial-boost.txt`.
@MainActor
final class SimulatorDeviceItemsUITests: XCTestCase {
    private static let nextKeyboardNames = ["Next keyboard", "下一個鍵盤", "地球", "Globe", "下一個輸入法"]
    private static let localModeValue = "本機"
    private static let placeholder = "在這裡輸入"

    private struct Strip: Equatable {
        var composing = ""
        var candidates: [String] = []
    }

    private var app: XCUIApplication!
    private var lines: [String] = []

    override func setUp() async throws {
        continueAfterFailure = false
        lines = []
    }

    // MARK: SIM-01 each scheme: candidate bar for one code, page screenshot

    func testSIM01_quickCandidates() throws {
        try begin("quick")
        let strip = try type(["h", "u"])
        shot("sim01-quick")
        XCTAssertEqual(strip.candidates.first, "毛")
        note("SIM-01 quick hu first=\(strip.candidates.first ?? "-") count=\(strip.candidates.count)")
    }

    func testSIM01_cangjieCandidates() throws {
        try begin("cangjie")
        let strip = try type(["h", "q", "i"])
        shot("sim01-cangjie")
        XCTAssertEqual(strip.candidates.first, "我")
        note("SIM-01 cangjie hqi first=\(strip.candidates.first ?? "-") count=\(strip.candidates.count)")
    }

    func testSIM01_zhuyinCandidates() throws {
        try begin("zhuyin")
        let strip = try type(["g", "4"])
        shot("sim01-zhuyin")
        XCTAssertEqual(strip.candidates.first, "是")
        note("SIM-01 zhuyin g4 first=\(strip.candidates.first ?? "-") count=\(strip.candidates.count)")
    }

    func testSIM01_pinyinCandidates() throws {
        try begin("pinyin")
        let strip = try type(["n", "i"])
        shot("sim01-pinyin")
        XCTAssertEqual(strip.candidates.first, "你")
        note("SIM-01 pinyin ni first=\(strip.candidates.first ?? "-") count=\(strip.candidates.count)")
    }

    func testSIM01_jyutpingCandidates() throws {
        try begin("jyutping")
        let strip = try type(["s", "i"])
        shot("sim01-jyutping")
        XCTAssertEqual(strip.candidates.first, "時")
        note("SIM-01 jyutping si first=\(strip.candidates.first ?? "-") count=\(strip.candidates.count)")
    }

    // MARK: SIM-02 multi-character phrase candidates (詞組)

    func testSIM02_pinyinPhrases() throws {
        try begin("pinyin")
        try expectContains(["n", "i", "h", "a", "o"], "你好", tag: "SIM-02 pinyin nihao", shot: "sim02-pinyin")
        try expectContains(["t", "a", "i", "w", "a", "n"], "台灣", tag: "SIM-02 pinyin taiwan")
        try expectContains(["x", "i", "e", "x", "i", "e"], "謝謝", tag: "SIM-02 pinyin xiexie")
    }

    func testSIM02_zhuyinPhrases() throws {
        try begin("zhuyin")
        try expectContains(["w", "9", "6", "j", "0"], "台灣", tag: "SIM-02 zhuyin w96j0", shot: "sim02-zhuyin")
        try expectContains(["s", "u", "3", "c", "l", "3"], "你好", tag: "SIM-02 zhuyin su3cl3")
    }

    func testSIM02_jyutpingPhrases() throws {
        try begin("jyutping")
        try expectContains(["n", "g", "o", "d", "e", "i"], "我哋", tag: "SIM-02 jyutping ngodei", shot: "sim02-jyutping")
        try expectContains(["t", "o", "i", "w", "a", "a", "n"], "台灣", tag: "SIM-02 jyutping toiwaan")
    }

    /// Quick and cangjie are single-character methods: a longer code is not a phrase. Observation only.
    func testSIM02_quickAndCangjieHaveNoPhrases() throws {
        try begin("cangjie")
        let strip = try type(["h", "q", "i"])
        let longest = strip.candidates.map(\.count).max() ?? 0
        note("SIM-02 cangjie hqi longest_candidate_chars=\(longest) count=\(strip.candidates.count)")
        XCTAssertEqual(longest, 1)
    }

    // MARK: SIM-03 initial-only abbreviation (簡拼, #164)

    func testSIM03_pinyinInitials() throws {
        try begin("pinyin")
        try expectContains(["s"], "是", tag: "SIM-03 pinyin s", shot: "sim03-pinyin")
        try expectContains(["z", "h"], "中", tag: "SIM-03 pinyin zh")
        try expectContains(["n", "h"], "你好", tag: "SIM-03 pinyin nh")
    }

    func testSIM03_zhuyinInitials() throws {
        try begin("zhuyin")
        // x is ㄌ and 5 is ㄓ on the Daqian layout; both had no candidates before #164.
        try expectNonEmpty(["x"], tag: "SIM-03 zhuyin x", shot: "sim03-zhuyin")
        try expectNonEmpty(["5"], tag: "SIM-03 zhuyin 5")
    }

    func testSIM03_jyutpingInitials() throws {
        try begin("jyutping")
        try expectNonEmpty(["n"], tag: "SIM-03 jyutping n", shot: "sim03-jyutping")
        try expectContains(["n", "g", "d"], "我哋", tag: "SIM-03 jyutping ngd")
        try expectNonEmpty(["g", "w"], tag: "SIM-03 jyutping gw")
    }

    /// Quick and cangjie have no abbreviation rule (the code itself is the short form). Observation only.
    func testSIM03_quickAndCangjieSingleKey() throws {
        try begin("cangjie")
        let cangjie = try type(["h"])
        note("SIM-03 cangjie h count=\(cangjie.candidates.count)")
        shot("sim03-cangjie-h")
        XCTAssertFalse(cangjie.candidates.isEmpty)
        try clear()
        try chooseOtherMethod("quick")
        let quick = try type(["h"])
        note("SIM-03 quick h count=\(quick.candidates.count)")
        XCTAssertFalse(quick.candidates.isEmpty)
    }

    // MARK: SIM-04 colloquial words ranked first (#165)

    func testSIM04_pinyinColloquial() throws {
        try begin("pinyin")
        try expectFirst(["n", "h"], "你好", tag: "SIM-04 pinyin nh", shot: "sim04-pinyin")
        try expectFirst(["x", "x"], "謝謝", tag: "SIM-04 pinyin xx")
        try expectFirst(["b", "k", "q"], "不客氣", tag: "SIM-04 pinyin bkq")
    }

    func testSIM04_zhuyinColloquial() throws {
        try begin("zhuyin")
        try expectFirst(["s", "c"], "你好", tag: "SIM-04 zhuyin sc", shot: "sim04-zhuyin")
        try expectFirst(["v", "v"], "謝謝", tag: "SIM-04 zhuyin vv")
    }

    /// Full zhuyin codes keep a sensible first candidate after the colloquial boost (C2 TBD: zaijianmian, yinggaishi).
    func testSIM04_zhuyinFullCodesStillCompose() throws {
        try begin("zhuyin")
        try expectFirst(["y", "9", "4", "r", "u", "0", "4", "a", "u", "0", "4"], "再見面", tag: "SIM-04 zhuyin zaijianmian", shot: "sim04-zhuyin-full")
        try expectFirst(["u", "/", "e", "9", "g", "4"], "應該是", tag: "SIM-04 zhuyin yinggaishi")
    }

    // MARK: SIM-05 partial pick (H2) and Return

    /// H2: partly pick a long code, then space. The picked text must reach the field.
    func testSIM05_partialPickThenSpace() throws {
        try begin("pinyin")
        let field = testField()
        let typed = try type(["z", "h", "o", "n", "g", "g", "u", "o"])
        XCTAssertTrue(typed.candidates.contains("中"), "中 is not on the bar for zhongguo")
        try pick("中")
        let rest = try waitStrip { !$0.composing.isEmpty && !$0.candidates.isEmpty }
        note("SIM-05 after partial pick: composing_chars=\(rest.composing.count) candidates=\(rest.candidates.count)")
        shot("sim05-partial-pick")
        try tap("rk.space")
        let text = waitField(field) { !$0.isEmpty }
        note("SIM-05 space after partial pick: field_chars=\(text.count) starts_with_picked=\(text.hasPrefix("中"))")
        XCTAssertTrue(text.hasPrefix("中"), "the picked text did not reach the field")
        XCTAssertGreaterThanOrEqual(text.count, 2)
    }

    /// H2 with a tail that has no candidate: only the picked text is kept.
    func testSIM05_partialPickTailWithoutCandidatesThenSpace() throws {
        try begin("pinyin")
        let field = testField()
        _ = try type(["z", "h", "o", "n", "g", "i"])
        try pick("中")
        _ = try waitStrip { !$0.composing.isEmpty }
        try tap("rk.space")
        let text = waitField(field) { !$0.isEmpty }
        note("SIM-05 space after partial pick, tail no candidates: field=\(text)")
        XCTAssertEqual(text, "中")
    }

    /// Return after a partial pick keeps the picked text, drops the rest of the code and sends no newline (PR #168).
    func testSIM05_partialPickThenReturnKeepsPickedText() throws {
        try begin("pinyin")
        let field = testField()
        _ = try type(["z", "h", "o", "n", "g", "g", "u", "o"])
        try pick("中")
        _ = try waitStrip { !$0.composing.isEmpty }
        try tap("rk.return")
        let text = waitField(field) { !$0.isEmpty }
        let strip = try waitStrip { $0.composing.isEmpty && $0.candidates.isEmpty }
        shot("sim05-partial-pick-return")
        note("SIM-05 return after partial pick: field=\(text) strip_empty=\(strip.composing.isEmpty && strip.candidates.isEmpty) newline=\(text.contains("\n"))")
        XCTAssertEqual(text, "中")
        XCTAssertTrue(strip.composing.isEmpty && strip.candidates.isEmpty)
    }

    /// Return with nothing picked clears the code, commits nothing and sends no newline.
    func testSIM05_returnWithNothingPickedClearsTheCode() throws {
        try begin("pinyin")
        let field = testField()
        _ = try type(["z", "h", "o", "n", "g", "g", "u", "o"])
        try tap("rk.return")
        let strip = try waitStrip { $0.composing.isEmpty && $0.candidates.isEmpty }
        note("SIM-05 return, nothing picked: field_chars=\(fieldText(field).count) strip_empty=\(strip.composing.isEmpty)")
        XCTAssertEqual(fieldText(field), "")
    }

    // MARK: SIM-06 association (關聯字) is a declared non-goal: record what happens after a pick

    func testSIM06_noFollowOnSuggestionsAfterPick() throws {
        try begin("pinyin")
        let field = testField()
        _ = try type(["t", "a", "i"])
        try pick("台")
        XCTAssertEqual(waitField(field) { !$0.isEmpty }, "台")
        Thread.sleep(forTimeInterval: 0.8)
        let after = strip()
        shot("sim06-after-pick")
        note("SIM-06 after picking one character: composing_chars=\(after.composing.count) candidates=\(after.candidates.count)")
        XCTAssertTrue(after.composing.isEmpty)
        XCTAssertTrue(after.candidates.isEmpty, "next-word suggestions appeared although association is a non-goal")
    }

    // MARK: SIM-07 pages: English, symbols, Chinese, trackpad key, dismiss key, local typing

    func testSIM07_pagesAndLocalTyping() throws {
        launch()
        try openTestField()
        try openKeyboard(chinese: false)
        let field = testField()
        // English page, local typing.
        for letter in "hello" { try tapButton(label: String(letter)) }
        XCTAssertEqual(waitField(field) { $0 == "hello" }, "hello")
        shot("sim07-english")
        // Symbols page.
        try tap("rk.symbols")
        XCTAssertTrue(wait(3) { self.element("rk.symbols").label == "返回英文字母" }, "symbols page not shown")
        shot("sim07-symbols")
        try tapButton(label: "1")
        try tapButton(label: "@")
        XCTAssertEqual(waitField(field) { $0 == "hello1@" }, "hello1@")
        try tap("rk.symbols")
        XCTAssertTrue(wait(3) { self.element("rk.symbols").label == "符號" }, "did not return to English")
        // Chinese page (page switching), then back.
        try tap("rk.zhEn")
        XCTAssertTrue(element("rk.ime.backspace").waitForExistence(timeout: 10), "Chinese page not shown")
        shot("sim07-chinese")
        try tap("rk.zhEn")
        XCTAssertTrue(wait(5) { self.element("rk.ime.backspace").exists == false }, "English page did not return")
        // Trackpad key: hidden in Local mode (D26). The simulator keyboard has no Full Access, so Remote is refused:
        // the mode stays Local and the note tells the user to turn Full Access on (ModeResolver). The grey key in
        // Remote mode needs Full Access and is a device item.
        let localKey = element("rk.trackpad.toggle")
        note("SIM-07 trackpad key in local mode: exists=\(localKey.exists)")
        XCTAssertFalse(localKey.exists, "the trackpad key must be hidden in Local mode")
        let mode = element("rk.mode")
        mode.tap()
        Thread.sleep(forTimeInterval: 1.0)
        let noteShown = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "允許完整取用")).firstMatch.exists
        note("SIM-07 remote tapped without Full Access: mode=\(mode.value as? String ?? "nil") note_shown=\(noteShown) trackpad_key_exists=\(element("rk.trackpad.toggle").exists)")
        shot("sim07-remote-refused")
        XCTAssertEqual(mode.value as? String, Self.localModeValue, "Remote must be refused without Full Access")
        XCTAssertTrue(noteShown, "the Full Access note must be shown when Remote is refused")
        // Dismiss key.
        let dismiss = element("rk.dismiss")
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5), "dismiss key not found")
        dismiss.tap()
        XCTAssertTrue(wait(5) { self.element("rk.mode").exists == false }, "the keyboard did not go away")
        XCTAssertEqual(fieldText(field), "hello1@", "dismiss must keep the text")
        shot("sim07-dismissed")
    }

    // MARK: SIM-11 hit area on the Quick page and the symbols page (E2E B24, B25; the English page is HitAreaUITests)

    private func tapPoint(_ x: CGFloat, _ y: CGFloat) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
    }

    func testSIM11_quickPageGapsTypeTheNearestKey() throws {
        try begin("quick")
        let q = element("rk.ime.q"), w = element("rk.ime.w")
        XCTAssertTrue(q.waitForExistence(timeout: 5))
        let gap = w.frame.minX - q.frame.maxX
        XCTAssertGreaterThan(gap, 2, "q and w have a gap to tap in")
        try tap("rk.ime.q")
        let viaQ = try waitStrip { !$0.composing.isEmpty }.composing
        try clear()
        try tap("rk.ime.w")
        let viaW = try waitStrip { !$0.composing.isEmpty }.composing
        try clear()
        XCTAssertNotEqual(viaQ, viaW)
        tapPoint(q.frame.maxX + gap * 0.25, q.frame.midY)
        let nearQ = try waitStrip { !$0.composing.isEmpty }.composing
        try clear()
        tapPoint(w.frame.minX - gap * 0.25, q.frame.midY)
        let nearW = try waitStrip { !$0.composing.isEmpty }.composing
        try clear()
        let a = element("rk.ime.a")
        tapPoint(a.frame.minX - 6, a.frame.midY)
        let leftOfA = try waitStrip { !$0.composing.isEmpty }.composing
        try clear()
        try tap("rk.ime.a")
        let viaA = try waitStrip { !$0.composing.isEmpty }.composing
        try clear()
        shot("sim11-quick-gaps")
        note("SIM-11 quick gap_near_q_matches_q=\(nearQ == viaQ) gap_near_w_matches_w=\(nearW == viaW) left_of_a_matches_a=\(leftOfA == viaA)")
        XCTAssertEqual(nearQ, viaQ)
        XCTAssertEqual(nearW, viaW)
        XCTAssertEqual(leftOfA, viaA)
    }

    func testSIM11_symbolsPageGapsTypeTheNearestKey() throws {
        launch()
        try openTestField()
        try openKeyboard(chinese: false)
        let field = testField()
        try tap("rk.symbols")
        XCTAssertTrue(wait(3) { self.element("rk.symbols").label == "返回英文字母" })
        func key(_ label: String) -> XCUIElement {
            app.descendants(matching: .button).matching(NSPredicate(format: "label == %@", label)).firstMatch
        }
        let one = key("1"), two = key("2")
        XCTAssertTrue(one.waitForExistence(timeout: 5))
        let gap = two.frame.minX - one.frame.maxX
        XCTAssertGreaterThan(gap, 2, "1 and 2 have a gap to tap in")
        tapPoint(one.frame.maxX + gap * 0.25, one.frame.midY)
        XCTAssertEqual(waitField(field) { $0 == "1" }, "1")
        tapPoint(two.frame.minX - gap * 0.25, one.frame.midY)
        XCTAssertEqual(waitField(field) { $0 == "12" }, "12")
        tapPoint(one.frame.minX - 3, one.frame.midY)
        XCTAssertEqual(waitField(field) { $0 == "121" }, "121")
        shot("sim11-symbols-gaps")
        note("SIM-11 symbols gap_near_1_types_1 gap_near_2_types_2 left_edge_types_1 field_chars=\(fieldText(field).count)")
    }

    // MARK: SIM-12 symbol layers and paging (B15, B16, B21, B22), Quick delete and no-candidate code (D6, D8)

    private func labeled(_ label: String) -> XCUIElement {
        app.descendants(matching: .button).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func testSIM12_symbolLayersAndPagingInLocalMode() throws {
        launch()
        try openTestField()
        try openKeyboard(chinese: false)
        let field = testField()
        try tap("rk.symbols")
        XCTAssertTrue(wait(3) { self.element("rk.symbols").label == "返回英文字母" })
        func onLayer2() -> Bool { labeled("[").exists }
        try tap("rk.symLayer")
        XCTAssertTrue(wait(3) { onLayer2() }, "layer 2 not shown")
        for ch in ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="] { try tapButton(label: ch) }
        shot("sim12-layer2")
        XCTAssertEqual(waitField(field) { $0 == "[]{}#%^*+=" }, "[]{}#%^*+=")
        try tap("rk.symLayer")
        XCTAssertTrue(wait(3) { !onLayer2() }, "layer 1 not shown")
        XCTAssertEqual(fieldText(field), "[]{}#%^*+=", "changing layer must not send a character")
        // B22: 10 round trips of layer and page.
        for _ in 0..<10 {
            try tap("rk.symLayer")
            XCTAssertTrue(wait(3) { onLayer2() })
            try tap("rk.symLayer")
            XCTAssertTrue(wait(3) { !onLayer2() })
            try tap("rk.symbols")
            XCTAssertTrue(wait(3) { self.element("rk.symbols").label == "符號" })
            try tap("rk.symbols")
            XCTAssertTrue(wait(3) { self.element("rk.symbols").label == "返回英文字母" })
        }
        // B16: entering the page again shows the first layer, not the last one used.
        XCTAssertFalse(onLayer2())
        XCTAssertEqual(fieldText(field), "[]{}#%^*+=", "paging sent a character")
        note("SIM-12 layers: layer2_keys_typed=10 field_unchanged_after_10_round_trips=true")
        shot("sim12-after-round-trips")
    }

    func testSIM12_quickDeleteAndNoCandidateCode() throws {
        try begin("quick")
        let field = testField()
        _ = try type(["h", "u"])
        try tap("rk.space")
        XCTAssertEqual(waitField(field) { !$0.isEmpty }.isEmpty, false)
        let committed = fieldText(field)
        // D6: holding delete while a code is typed removes one code character per press (no repeat) and never reaches the
        // committed text; holding again removes the last code character.
        _ = try type(["h", "u"])
        element("rk.ime.backspace").press(forDuration: 2.0)
        Thread.sleep(forTimeInterval: 0.8)
        let first = self.strip()
        note("SIM-12 hold delete, two codes: composing_chars_left=\(first.composing.count) field_kept=\(fieldText(field) == committed)")
        XCTAssertEqual(first.composing.count, 1, "a held delete must remove one code character, not repeat")
        XCTAssertEqual(fieldText(field), committed)
        element("rk.ime.backspace").press(forDuration: 2.0)
        let strip = try waitStrip { $0.composing.isEmpty }
        note("SIM-12 hold delete, last code: strip_empty=\(strip.composing.isEmpty) field_kept=\(fieldText(field) == committed)")
        XCTAssertEqual(fieldText(field), committed)
        // Without a code the hold deletes the committed text.
        element("rk.ime.backspace").press(forDuration: 2.0)
        let after = waitField(field) { $0.isEmpty }
        note("SIM-12 hold delete without a code: field_chars=\(after.count)")
        XCTAssertEqual(after, "")
        // D8: a code with no candidates, then space: nothing is sent, the code goes away.
        _ = try type(["z", "z"])
        let zz = strip_()
        note("SIM-12 zz candidates=\(zz.candidates.count)")
        try tap("rk.space")
        let cleared = try waitStrip { $0.composing.isEmpty }
        note("SIM-12 zz then space: strip_empty=\(cleared.composing.isEmpty) field_chars=\(fieldText(field).count)")
        XCTAssertEqual(zz.candidates.count, 0, "zz must have no candidates")
        XCTAssertEqual(fieldText(field), "", "space after a code with no candidates must send nothing")
        shot("sim12-zz-space")
    }

    private func strip_() -> Strip { strip() }

    // MARK: SIM-08 Shift on the Chinese page (E2E D7), SIM-09 licenses page (E2E D10)

    func testSIM08_shiftSendsUppercaseThenReturnsToCode() throws {
        try begin("quick")
        let field = testField()
        try tap("rk.ime.shift")
        try tap("rk.ime.a")
        let text = waitField(field) { !$0.isEmpty }
        note("SIM-08 shift then a: field=\(text)")
        XCTAssertEqual(text, "A")
        let strip = try type(["h", "u"])
        shot("sim08-after-shift")
        note("SIM-08 after shift consumed: first=\(strip.candidates.first ?? "-") count=\(strip.candidates.count)")
        XCTAssertEqual(strip.candidates.first, "毛", "Shift stayed on after one letter")
    }

    func testSIM09_licensesPageShowsThirdPartyNotices() throws {
        launch()
        let about = element("rk.home.about")
        XCTAssertTrue(about.waitForExistence(timeout: 10), "關於與授權 link not found")
        about.tap()
        let licenses = element("rk.settings.licenses")
        XCTAssertTrue(licenses.waitForExistence(timeout: 10), "授權 row not found")
        licenses.tap()
        let ids = ["rk.licenses.mlkit", "rk.licenses.quick", "rk.licenses.rime.summary"]
        for id in ids {
            let item = element(id)
            var swipes = 0
            while !item.exists, swipes < 8 { app.swipeUp(); swipes += 1 }
            note("SIM-09 \(id) exists=\(item.exists)")
            XCTAssertTrue(item.exists, "\(id) not found")
        }
        shot("sim09-licenses")
    }

    // MARK: Steps

    private func launch() {
        app = XCUIApplication()
        app.launchArguments += ["-rkSkipOnboarding"]
        app.launch()
        addTeardownBlock { @MainActor [weak self] in
            self?.attachLog()
            self?.restoreQuick()
        }
    }

    private func begin(_ scheme: String) throws {
        launch()
        try chooseMethod(scheme)
        try openTestField()
        try openKeyboard(chinese: true)
    }

    private func chooseOtherMethod(_ raw: String) throws {
        // Leave the field, change the method in the app, come back to the keyboard.
        app.navigationBars.buttons.firstMatch.tap()
        try chooseMethod(raw)
        try openTestField()
        try openKeyboard(chinese: true)
    }

    private func chooseMethod(_ raw: String) throws {
        let link = element("rk.home.chineseInput")
        guard link.waitForExistence(timeout: 10) else { throw Fatal("中文輸入與手寫 link not found") }
        link.tap()
        let row = element("rk.settings.\(raw)")
        guard row.waitForExistence(timeout: 10) else { throw Fatal("rk.settings.\(raw) not found") }
        row.tap()
        app.navigationBars.buttons.firstMatch.tap()
    }

    private func restoreQuick() {
        guard let app, app.state == .runningForeground else { return }
        let link = element("rk.home.chineseInput")
        var steps = 0
        while !link.waitForExistence(timeout: 1), steps < 3 {
            steps += 1
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
        }
        guard link.exists else { return }
        link.tap()
        let row = element("rk.settings.quick")
        guard row.waitForExistence(timeout: 5) else { return }
        row.tap()
    }

    private func openTestField() throws {
        let link = element("rk.home.testInputLink")
        guard link.waitForExistence(timeout: 10) else { throw Fatal("測試輸入 link not found") }
        link.tap()
        let field = testField()
        guard field.waitForExistence(timeout: 10) else { throw Fatal("the 測試輸入 field was not found") }
        field.tap()
    }

    private func openKeyboard(chinese: Bool) throws {
        let mode = element("rk.mode")
        var found = mode.waitForExistence(timeout: 5)
        var tries = 0
        while !found && tries < 6 {
            tries += 1
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 2)
            guard let next = nextKeyboardButton() else { break }
            next.tap()
            found = mode.waitForExistence(timeout: 2)
        }
        guard found else { throw Fatal("Remote Keyboard is not reachable from the globe key") }
        if (mode.value as? String) != Self.localModeValue {
            mode.tap()
            _ = wait(5) { (mode.value as? String) == Self.localModeValue }
        }
        guard (mode.value as? String) == Self.localModeValue else { throw Fatal("could not switch to Local mode") }
        let onChinese = element("rk.ime.backspace").exists
        if chinese != onChinese {
            try tap("rk.zhEn")
        }
        if chinese {
            guard element("rk.ime.backspace").waitForExistence(timeout: 10) else { throw Fatal("the Chinese page did not show") }
        }
    }

    private func nextKeyboardButton() -> XCUIElement? {
        guard app.keyboards.firstMatch.exists else { return nil }
        let minY = app.frame.minY + app.frame.height * 0.85
        for name in Self.nextKeyboardNames {
            let inside = app.keyboards.buttons[name]
            if inside.exists { return inside }
            let query = app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", name, name))
            for button in query.allElementsBoundByIndex.prefix(10) where button.frame.minY >= minY { return button }
        }
        return nil
    }

    // MARK: Typing and reading

    private func type(_ keys: [String]) throws -> Strip {
        for key in keys { try tap("rk.ime.\(key)") }
        return try waitStrip { !$0.composing.isEmpty }
    }

    /// Types `keys`, expects `text` among the candidates, clears the code with Return.
    private func expectContains(_ keys: [String], _ text: String, tag: String, shot name: String? = nil) throws {
        let strip = try type(keys)
        if let name { shot(name) }
        let index = strip.candidates.firstIndex(of: text)
        note("\(tag) count=\(strip.candidates.count) position_of_expected=\(index.map { String($0 + 1) } ?? "none")")
        XCTAssertNotNil(index, "\(tag): \(text) is not among the candidates")
        try clear()
    }

    private func expectFirst(_ keys: [String], _ text: String, tag: String, shot name: String? = nil) throws {
        let strip = try type(keys)
        if let name { shot(name) }
        note("\(tag) count=\(strip.candidates.count) first_matches=\(strip.candidates.first == text)")
        XCTAssertEqual(strip.candidates.first, text, "\(tag)")
        try clear()
    }

    private func expectNonEmpty(_ keys: [String], tag: String, shot name: String? = nil) throws {
        let strip = try type(keys)
        if let name { shot(name) }
        note("\(tag) count=\(strip.candidates.count) composing_chars=\(strip.composing.count)")
        XCTAssertFalse(strip.candidates.isEmpty, "\(tag): no candidates")
        try clear()
    }

    /// Return with a code clears it (nothing picked), and the strip empties.
    private func clear() throws {
        try tap("rk.return")
        _ = try waitStrip { $0.composing.isEmpty && $0.candidates.isEmpty }
    }

    private func pick(_ text: String) throws {
        let query = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'rk.candidate.' AND label == %@", text))
        guard query.firstMatch.waitForExistence(timeout: 10) else { throw Fatal("candidate \(text) not on the bar") }
        let button = query.firstMatch
        var last = button.frame
        for _ in 0..<15 {
            Thread.sleep(forTimeInterval: 0.15)
            let now = button.frame
            if now == last { break }
            last = now
        }
        button.tap()
    }

    private func strip() -> Strip {
        for _ in 0..<3 {
            if let snapshot = try? app.snapshot() {
                var result = Strip()
                var indexed: [Int: String] = [:]
                walk(snapshot, &result, &indexed)
                result.candidates = indexed.keys.sorted().compactMap { indexed[$0] }
                return result
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return Strip()
    }

    private func walk(_ node: XCUIElementSnapshot, _ result: inout Strip, _ indexed: inout [Int: String]) {
        let id = node.identifier
        if id.hasPrefix("rk.candidate."), let index = Int(id.dropFirst("rk.candidate.".count)) {
            indexed[index] = node.label
        } else if id == "rk.ime.composing" {
            result.composing = (node.value as? String) ?? ""
        }
        for child in node.children { walk(child, &result, &indexed) }
    }

    /// Polls until `condition` holds for two reads in a row.
    private func waitStrip(timeout: TimeInterval = 8, _ condition: (Strip) -> Bool) throws -> Strip {
        let deadline = Date().addingTimeInterval(timeout)
        var last = strip()
        while Date() < deadline {
            if condition(last) {
                Thread.sleep(forTimeInterval: 0.2)
                let again = strip()
                if again == last { return again }
                last = again
                continue
            }
            Thread.sleep(forTimeInterval: 0.1)
            last = strip()
        }
        throw Fatal("the strip never reached the expected state")
    }

    private func tap(_ identifier: String) throws {
        let button = element(identifier)
        guard button.waitForExistence(timeout: 10) else { throw Fatal("\(identifier) not found") }
        button.tap()
    }

    private func tapButton(label: String) throws {
        let key = app.descendants(matching: .button).matching(NSPredicate(format: "label == %@", label)).firstMatch
        guard key.waitForExistence(timeout: 5) else { throw Fatal("key '\(label)' not found") }
        key.tap()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func testField() -> XCUIElement { app.textFields["rk.home.testInput"] }

    private func fieldText(_ field: XCUIElement) -> String {
        let value = field.value as? String ?? ""
        return value == Self.placeholder ? "" : value
    }

    private func waitField(_ field: XCUIElement, timeout: TimeInterval = 5, _ condition: (String) -> Bool) -> String {
        let deadline = Date().addingTimeInterval(timeout)
        var text = fieldText(field)
        while !condition(text), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
            text = fieldText(field)
        }
        return text
    }

    private func wait(_ seconds: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return condition()
    }

    // MARK: Evidence

    private func note(_ text: String) {
        let line = "RKSIM \(text)"
        print(line)
        lines.append(line)
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachLog() {
        guard !lines.isEmpty else { return }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "rksim-\(name.split(separator: " ").last.map { $0.dropLast() } ?? "test").txt"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private struct Fatal: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
