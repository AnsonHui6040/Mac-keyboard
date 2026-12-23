import XCTest
@testable import RemoteKeyboardCore

private final class FakeTextSink: TextSink {
    var inserted: [String] = []
    var deleteCount = 0
    func insertText(_ text: String) { inserted.append(text) }
    func deleteBackward() { deleteCount += 1 }
}

private final class FakeRemoteSink: RemoteEventSink {
    var events: [EventKind] = []
    /// After this many events were accepted, `enqueue` refuses (returns false, records nothing).
    var acceptsFirst: Int = .max
    /// The `fromDraft` mark of each accepted event.
    var fromDraft: [Bool] = []
    func enqueue(_ kind: EventKind, fromDraft: Bool) -> Bool {
        guard events.count < acceptsFirst else { return false }
        events.append(kind)
        self.fromDraft.append(fromDraft)
        return true
    }
}

final class InputRouterTests: XCTestCase {
    private func makeRouter() -> (InputRouter, FakeTextSink, FakeRemoteSink) {
        let local = FakeTextSink(), remote = FakeRemoteSink()
        return (InputRouter(local: local, remote: remote), local, remote)
    }

    func testCommitInRemoteDraftGoesToDraft() {
        var draft = DraftBuffer()
        let (router, local, remote) = makeRouter()
        // A handwriting commit is routed as a typed character.
        XCTAssertEqual(router.route(.character("香"), mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "香")
        XCTAssertEqual(remote.events, []); XCTAssertEqual(local.inserted, [])
    }

    func testCommitInRemoteInstantSendsTextAndLocalInsertsIntoField() {
        var draft = DraftBuffer()
        let (router, local, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("港"), mode: .remote, transmit: .instant, ready: true, draft: &draft), .enqueuedRemote)
        XCTAssertEqual(remote.events, [.text("港")])
        XCTAssertEqual(router.route(.character("你"), mode: .local, transmit: .instant, ready: true, draft: &draft), .insertedLocally)
        XCTAssertEqual(local.inserted, ["你"])
        XCTAssertTrue(draft.isEmpty)
    }

    func testBackspaceEditsDraftWhileDraftNotEmptyInInstant() {
        var draft = DraftBuffer(); _ = draft.insert("香港")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.backspace, mode: .remote, transmit: .instant, ready: true, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "香"); XCTAssertEqual(remote.events, [])
    }

    func testNotReadyInstantWithEmptyDraftDropsTheKey() {
        let (router, local, remote) = makeRouter()
        for action in [KeyAction.character("a"), .space, .returnKey, .backspace] {
            var draft = DraftBuffer()
            XCTAssertEqual(router.route(action, mode: .remote, transmit: .instant, ready: false, draft: &draft), .rejected, "\(action)")
            XCTAssertTrue(draft.isEmpty, "\(action)")
        }
        XCTAssertEqual(remote.events, []); XCTAssertEqual(local.inserted, [])
    }

    func testNotReadyDraftModeStillWritesToDraft() {
        var draft = DraftBuffer()
        let (router, local, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("a"), mode: .remote, transmit: .draft, ready: false, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "a")
        XCTAssertEqual(remote.events, []); XCTAssertEqual(local.inserted, [])
    }

    func testNotReadyInstantWithDraftTextKeepsEditingTheDraft() {
        var draft = DraftBuffer(); _ = draft.insert("ab")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("c"), mode: .remote, transmit: .instant, ready: false, draft: &draft), .draftEdited)
        XCTAssertEqual(router.route(.backspace, mode: .remote, transmit: .instant, ready: false, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "ab"); XCTAssertEqual(remote.events, [])
    }

    // MARK: Blocked (password field, secure input, locked screen)

    func testBlockedInstantEmptyDraftDropsEveryTypingKeyAndStoresNothing() {
        let (router, local, remote) = makeRouter()
        for ready in [true, false] {
            for action in [KeyAction.character("p"), .space, .returnKey, .backspace] {
                var draft = DraftBuffer()
                XCTAssertEqual(
                    router.route(action, mode: .remote, transmit: .instant, ready: ready, draft: &draft, blocked: true),
                    .rejected, "\(action) ready \(ready)")
                XCTAssertTrue(draft.isEmpty)
            }
        }
        XCTAssertEqual(remote.events, []); XCTAssertEqual(local.inserted, [])
    }

    func testBlockedDraftModeDropsTextAndReturnSoAPasswordCanNeverSitInTheDraft() {
        let (router, _, remote) = makeRouter()
        for transmit in [TransmitMode.instant, .draft] {
            var draft = DraftBuffer(); _ = draft.insert("note")
            for action in [KeyAction.character("p"), .space, .returnKey] {
                XCTAssertEqual(
                    router.route(action, mode: .remote, transmit: transmit, ready: false, draft: &draft, blocked: true),
                    .rejected, "\(action) \(transmit)")
            }
            XCTAssertEqual(draft.text, "note")
        }
        var empty = DraftBuffer()
        XCTAssertEqual(router.route(.character("p"), mode: .remote, transmit: .draft, ready: false, draft: &empty, blocked: true), .rejected)
        XCTAssertTrue(empty.isEmpty); XCTAssertEqual(remote.events, [])
    }

    func testBlockedStillLetsBackspaceAndCursorKeysEditExistingDraftText() {
        var draft = DraftBuffer(); _ = draft.insert("abc")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.backspace, mode: .remote, transmit: .instant, ready: false, draft: &draft, blocked: true), .draftEdited)
        XCTAssertEqual(draft.text, "ab")
        XCTAssertEqual(router.route(.cursorLeft, mode: .remote, transmit: .instant, ready: false, draft: &draft, blocked: true), .draftEdited)
        XCTAssertEqual(draft.cursor, 1)
        XCTAssertEqual(router.route(.setDraftCursor(0), mode: .remote, transmit: .instant, ready: false, draft: &draft, blocked: true), .draftEdited)
        XCTAssertEqual(draft.cursor, 0)
        XCTAssertEqual(router.route(.cursorRight, mode: .remote, transmit: .draft, ready: false, draft: &draft, blocked: true), .draftEdited)
        XCTAssertEqual(draft.cursor, 1); XCTAssertEqual(remote.events, [])
    }

    func testBlockedNeverSendsTheDraftBecauseReadyIsFalse() {
        var draft = DraftBuffer(); _ = draft.insert("ab")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: false, draft: &draft, blocked: true), .rejected)
        XCTAssertEqual(draft.text, "ab"); XCTAssertEqual(remote.events, [])
    }

    func testBlockedChangesNothingInLocalMode() {
        var draft = DraftBuffer()
        let (router, local, _) = makeRouter()
        XCTAssertEqual(router.route(.character("a"), mode: .local, transmit: .instant, ready: false, draft: &draft, blocked: true), .insertedLocally)
        XCTAssertEqual(local.inserted, ["a"])
    }

    // MARK: Draft cursor from a tap

    func testSetDraftCursorMovesTheCaretInRemoteModeOnly() {
        var draft = DraftBuffer(); _ = draft.insert("香港你好")
        let (router, local, remote) = makeRouter()
        for transmit in [TransmitMode.instant, .draft] {
            XCTAssertEqual(router.route(.setDraftCursor(1), mode: .remote, transmit: transmit, ready: true, draft: &draft), .draftEdited)
            XCTAssertEqual(draft.cursor, 1)
            XCTAssertEqual(router.route(.setDraftCursor(99), mode: .remote, transmit: transmit, ready: true, draft: &draft), .draftEdited)
            XCTAssertEqual(draft.cursor, 4)
        }
        XCTAssertEqual(router.route(.setDraftCursor(0), mode: .local, transmit: .draft, ready: true, draft: &draft), .rejected)
        XCTAssertEqual(draft.cursor, 4); XCTAssertEqual(draft.text, "香港你好")
        XCTAssertEqual(remote.events, []); XCTAssertEqual(local.inserted, [])
    }

    func testTypingAfterATapLandsAtTheCaret() {
        var draft = DraftBuffer(); _ = draft.insert("ac")
        let (router, _, _) = makeRouter()
        _ = router.route(.setDraftCursor(1), mode: .remote, transmit: .draft, ready: true, draft: &draft)
        _ = router.route(.character("b"), mode: .remote, transmit: .draft, ready: true, draft: &draft)
        XCTAssertEqual(draft.text, "abc"); XCTAssertEqual(draft.cursor, 2)
        _ = router.route(.backspace, mode: .remote, transmit: .draft, ready: true, draft: &draft)
        XCTAssertEqual(draft.text, "ac"); XCTAssertEqual(draft.cursor, 1)
    }

    func testReadyInstantEmptyDraftSendsImmediately() {
        var draft = DraftBuffer()
        let (router, local, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("a"), mode: .remote, transmit: .instant, ready: true, draft: &draft), .enqueuedRemote)
        XCTAssertEqual(remote.events, [.text("a")])
        XCTAssertTrue(draft.isEmpty); XCTAssertEqual(local.inserted, [])
    }

    func testReadyDraftModeWritesToDraft() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("a"), mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "a"); XCTAssertEqual(remote.events, [])
    }

    func testRemoteMapsSpaceReturnAndBackspaceToSemanticEventsWhenInstant() {
        var draft = DraftBuffer()
        let (router, local, remote) = makeRouter()
        XCTAssertEqual(router.route(.space, mode: .remote, transmit: .instant, ready: true, draft: &draft), .enqueuedRemote)
        XCTAssertEqual(router.route(.returnKey, mode: .remote, transmit: .instant, ready: true, draft: &draft), .enqueuedRemote)
        XCTAssertEqual(router.route(.backspace, mode: .remote, transmit: .instant, ready: true, draft: &draft), .enqueuedRemote)
        XCTAssertEqual(remote.events, [.text(" "), .returnKey, .backspace])
        XCTAssertEqual(local.inserted, []); XCTAssertEqual(local.deleteCount, 0)
    }

    func testSpaceAndReturnInsideDraftBecomeSpaceAndLineBreak() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter()
        _ = router.route(.character("a"), mode: .remote, transmit: .draft, ready: true, draft: &draft)
        _ = router.route(.space, mode: .remote, transmit: .draft, ready: true, draft: &draft)
        _ = router.route(.returnKey, mode: .remote, transmit: .draft, ready: true, draft: &draft)
        XCTAssertEqual(draft.text, "a \n"); XCTAssertEqual(remote.events, [])
    }

    func testReturnWhileDraftNotEmptyInInstantEditsTheDraft() {
        var draft = DraftBuffer(); _ = draft.insert("x")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.returnKey, mode: .remote, transmit: .instant, ready: true, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "x\n"); XCTAssertEqual(remote.events, [])
    }

    func testSendDraftSplitsNewlines() {
        var draft = DraftBuffer(); _ = draft.insert("ab\ncd")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftSent(3))
        XCTAssertEqual(remote.events, [.text("ab"), .returnKey, .text("cd")]); XCTAssertTrue(draft.isEmpty)
    }

    func testSendDraftStopsAtTheFirstRefusalAndKeepsTheRest() {
        var draft = DraftBuffer(); _ = draft.insert("ab\ncd")
        let (router, _, remote) = makeRouter(); remote.acceptsFirst = 1
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft),
                       .draftSendStopped(sent: 1, kept: 2))
        XCTAssertEqual(remote.events, [.text("ab")])
        XCTAssertEqual(draft.text, "\ncd"); XCTAssertEqual(draft.cursor, 3)
    }

    func testOnlySendDraftMarksEventsAsDraft() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter()
        _ = router.route(.character("a"), mode: .remote, transmit: .instant, ready: true, draft: &draft)
        XCTAssertEqual(remote.fromDraft, [false])
        _ = draft.insert("b\nc")
        _ = router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft)
        XCTAssertEqual(remote.fromDraft, [false, true, true, true])
    }

    func testDraftPutBackAfterAPartialSendIsWholeAgain() {
        var draft = DraftBuffer(); _ = draft.insert("ab\ncd")
        let (router, _, remote) = makeRouter(); remote.acceptsFirst = 1
        _ = router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft)
        draft.putBack(unconfirmed: [.text("ab")])
        XCTAssertEqual(draft.text, "ab\ncd")
    }

    func testAPartialResendOfAPutBackDraftStillAsksForACheck() {
        var draft = DraftBuffer()
        draft.putBack(unconfirmed: [.text("ab"), .returnKey, .text("cd")])
        let (router, _, remote) = makeRouter(); remote.acceptsFirst = 1
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft),
                       .draftSendStopped(sent: 1, kept: 2))
        XCTAssertEqual(draft.text, "\ncd")
        XCTAssertTrue(draft.needsCheck)
        remote.acceptsFirst = .max
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftSent(2))
        XCTAssertTrue(draft.isEmpty)
        XCTAssertFalse(draft.needsCheck)
    }

    func testSendDraftRefusedAtOnceKeepsTheWholeDraft() {
        var draft = DraftBuffer(); _ = draft.insert("hi")
        let (router, _, remote) = makeRouter(); remote.acceptsFirst = 0
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft),
                       .draftSendStopped(sent: 0, kept: 1))
        XCTAssertEqual(draft.text, "hi")
    }

    func testSendDraftRefusedAtOnceKeepsTheCursor() {
        var draft = DraftBuffer(); _ = draft.insert("hello world"); draft.moveCursor(to: 5)
        let (router, _, remote) = makeRouter(); remote.acceptsFirst = 0
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft),
                       .draftSendStopped(sent: 0, kept: 1))
        XCTAssertEqual(draft.text, "hello world"); XCTAssertEqual(draft.cursor, 5)
    }

    func testInstantKeyRefusedBySinkIsRejected() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter(); remote.acceptsFirst = 0
        XCTAssertEqual(router.route(.character("a"), mode: .remote, transmit: .instant, ready: true, draft: &draft), .rejected)
    }

    func testOversizedGraphemeIsRefusedAndDraftUnchanged() {
        let huge = "e" + String(repeating: "\u{0301}", count: 1_000)   // one Character, 2,001 UTF-8 bytes
        var draft = DraftBuffer(); _ = draft.insert("x")
        let (router, _, _) = makeRouter()
        XCTAssertEqual(router.route(.character(huge), mode: .remote, transmit: .draft, ready: true, draft: &draft), .characterTooLarge)
        XCTAssertEqual(draft.text, "x")
    }

    func testCombiningMarksThatWouldGrowAGraphemePastOneEventAreRefused() {
        let marks = String(repeating: "\u{0301}", count: 1_000)   // one Character of its own, 2,000 bytes
        var draft = DraftBuffer(); _ = draft.insert("e")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.character(marks), mode: .remote, transmit: .draft, ready: true, draft: &draft), .characterTooLarge)
        XCTAssertEqual(draft.text, "e"); XCTAssertEqual(remote.events, [])
    }

    func testSendDraftRejectedWhenNotReady() {
        var draft = DraftBuffer(); _ = draft.insert("ab")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: false, draft: &draft), .rejected)
        XCTAssertEqual(draft.text, "ab"); XCTAssertEqual(remote.events, [])
    }

    func testSendDraftRejectedWhenDraftEmpty() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft), .rejected)
        XCTAssertEqual(remote.events, [])
    }

    func testSendDraftCountsEveryEventIncludingChunks() {
        var draft = DraftBuffer()
        _ = draft.insert(String(repeating: "👨‍👩‍👧‍👦", count: 100))
        let (router, _, remote) = makeRouter()
        let outcome = router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft)
        XCTAssertEqual(outcome, .draftSent(remote.events.count))
        XCTAssertGreaterThan(remote.events.count, 1)
    }

    func testArrowKeysNeverReachMac() {
        for transmit in [TransmitMode.instant, .draft] {
            var draft = DraftBuffer(); _ = draft.insert("ab")
            let (router, local, remote) = makeRouter()
            XCTAssertEqual(router.route(.cursorLeft, mode: .remote, transmit: transmit, ready: true, draft: &draft), .draftEdited)
            XCTAssertEqual(draft.cursor, 1)
            XCTAssertEqual(router.route(.cursorRight, mode: .remote, transmit: transmit, ready: true, draft: &draft), .draftEdited)
            XCTAssertEqual(draft.cursor, 2)
            XCTAssertEqual(remote.events, []); XCTAssertEqual(local.inserted, []); XCTAssertEqual(local.deleteCount, 0)
        }
    }

    func testDraftCapReportsDraftFullAndLeavesDraftUnchanged() {
        var draft = DraftBuffer(); _ = draft.insert(String(repeating: "a", count: DraftBuffer.maxCharacters))
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("b"), mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftFull)
        XCTAssertEqual(router.route(.space, mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftFull)
        XCTAssertEqual(router.route(.returnKey, mode: .remote, transmit: .draft, ready: true, draft: &draft), .draftFull)
        XCTAssertEqual(draft.text.count, 1_000); XCTAssertEqual(remote.events, [])
    }

    func testLocalModeIgnoresDraft() {
        var draft = DraftBuffer(); _ = draft.insert("x")
        let (router, local, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("a"), mode: .local, transmit: .draft, ready: true, draft: &draft), .insertedLocally)
        XCTAssertEqual(local.inserted, ["a"]); XCTAssertEqual(draft.text, "x"); XCTAssertEqual(remote.events, [])
    }

    func testLocalModeSpaceReturnAndBackspaceGoToTheField() {
        var draft = DraftBuffer(); _ = draft.insert("x")
        let (router, local, remote) = makeRouter()
        _ = router.route(.space, mode: .local, transmit: .instant, ready: false, draft: &draft)
        _ = router.route(.returnKey, mode: .local, transmit: .instant, ready: false, draft: &draft)
        _ = router.route(.backspace, mode: .local, transmit: .instant, ready: false, draft: &draft)
        XCTAssertEqual(local.inserted, [" ", "\n"]); XCTAssertEqual(local.deleteCount, 1)
        XCTAssertEqual(draft.text, "x"); XCTAssertEqual(remote.events, [])
    }

    func testLocalModeCursorAndSendDraftChangeNothing() {
        var draft = DraftBuffer(); _ = draft.insert("xy")
        let (router, local, remote) = makeRouter()
        for action in [KeyAction.cursorLeft, .cursorRight, .sendDraft] {
            XCTAssertEqual(router.route(action, mode: .local, transmit: .draft, ready: true, draft: &draft), .rejected)
        }
        XCTAssertEqual(draft.text, "xy"); XCTAssertEqual(draft.cursor, 2)
        XCTAssertEqual(local.inserted, []); XCTAssertEqual(remote.events, [])
    }

    func testToggleModeReturnsOppositeModeAndTouchesNoSink() {
        var draft = DraftBuffer(); _ = draft.insert("x")
        let (router, local, remote) = makeRouter()
        XCTAssertEqual(router.route(.toggleMode, mode: .local, transmit: .instant, ready: true, draft: &draft), .modeToggled(.remote))
        XCTAssertEqual(router.route(.toggleMode, mode: .remote, transmit: .instant, ready: true, draft: &draft), .modeToggled(.local))
        XCTAssertEqual(draft.text, "x"); XCTAssertEqual(local.inserted, []); XCTAssertEqual(remote.events, [])
    }

    func testToggleTransmitReturnsOppositeAndKeepsTheDraft() {
        var draft = DraftBuffer(); _ = draft.insert("x")
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.toggleTransmit, mode: .remote, transmit: .instant, ready: true, draft: &draft), .transmitToggled(.draft))
        XCTAssertEqual(router.route(.toggleTransmit, mode: .remote, transmit: .draft, ready: true, draft: &draft), .transmitToggled(.instant))
        XCTAssertEqual(draft.text, "x"); XCTAssertEqual(remote.events, [])
    }

    func testPageKeysReportPageChangedAndTouchNothing() {
        var draft = DraftBuffer()
        let (router, local, remote) = makeRouter()
        for mode in [KeyboardMode.local, .remote] {
            XCTAssertEqual(router.route(.switchChineseEnglish, mode: mode, transmit: .instant, ready: true, draft: &draft), .pageChanged)
            XCTAssertEqual(router.route(.switchSymbols, mode: mode, transmit: .instant, ready: true, draft: &draft), .pageChanged)
        }
        XCTAssertEqual(local.inserted, []); XCTAssertEqual(remote.events, []); XCTAssertTrue(draft.isEmpty)
    }

    func testNextKeyboardIsAvailableInBothModes() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.nextKeyboard, mode: .local, transmit: .instant, ready: false, draft: &draft), .advanceInputMode)
        XCTAssertEqual(router.route(.nextKeyboard, mode: .remote, transmit: .instant, ready: true, draft: &draft), .advanceInputMode)
        XCTAssertEqual(remote.events, [])
    }

    func testDismissKeyboardOnlyReportsDismissAndKeepsTheDraft() {
        var draft = DraftBuffer()
        _ = draft.insert("keep")
        let (router, local, remote) = makeRouter()
        for mode in [KeyboardMode.local, .remote] {
            for transmit in [TransmitMode.instant, .draft] {
                XCTAssertEqual(router.route(.dismissKeyboard, mode: mode, transmit: transmit, ready: true, draft: &draft), .dismissKeyboard)
            }
        }
        XCTAssertEqual(draft.text, "keep"); XCTAssertEqual(local.inserted, []); XCTAssertEqual(remote.events, [])
    }

    func testCycleHostOnlyReportsTheSwitchAndKeepsTheDraft() {
        var draft = DraftBuffer()
        _ = draft.insert("keep")
        let (router, local, remote) = makeRouter()
        for mode in [KeyboardMode.local, .remote] {
            for transmit in [TransmitMode.instant, .draft] {
                XCTAssertEqual(router.route(.cycleHost, mode: mode, transmit: transmit, ready: true, draft: &draft), .cycleHost)
            }
        }
        XCTAssertEqual(draft.text, "keep"); XCTAssertEqual(local.inserted, []); XCTAssertEqual(remote.events, [])
    }

    func testReadinessIsDecidedPerKey() {
        var draft = DraftBuffer()
        let (router, _, remote) = makeRouter()
        XCTAssertEqual(router.route(.character("a"), mode: .remote, transmit: .draft, ready: false, draft: &draft), .draftEdited)
        // The draft now holds "a", so the next key keeps editing it even though the Mac became ready.
        XCTAssertEqual(router.route(.character("b"), mode: .remote, transmit: .instant, ready: true, draft: &draft), .draftEdited)
        XCTAssertEqual(draft.text, "ab"); XCTAssertEqual(remote.events, [])
        // Empty again and ready: the key goes straight to the Mac.
        _ = draft.takeEvents()
        XCTAssertEqual(router.route(.character("c"), mode: .remote, transmit: .instant, ready: true, draft: &draft), .enqueuedRemote)
        XCTAssertEqual(remote.events, [.text("c")])
    }
}
