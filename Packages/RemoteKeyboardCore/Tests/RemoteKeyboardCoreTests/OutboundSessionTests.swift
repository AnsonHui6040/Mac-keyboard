import XCTest

@testable import RemoteKeyboardCore

final class OutboundSessionTests: XCTestCase {
    func testHandOverOnALiveLinkKeepsSessionQueueAndPending() {
        var s = OutboundSession()
        _ = s.sender.make(.text("a"), focusEpoch: 1)
        s.queue.enqueue(Data([1])); s.queue.enqueue(Data([2]))
        let id = s.sender.sessionId
        XCTAssertEqual(s.handOver(linkCanSendEvents: true), .init(count: 0, draft: []))
        XCTAssertEqual(s.sender.sessionId, id)
        XCTAssertEqual(s.queue.pendingCount, 2)
        XCTAssertEqual(s.sender.pendingCount, 1)
        XCTAssertEqual(s.sender.make(.text("b"), focusEpoch: 1).seq, 2)
        var handed: [Data] = []
        s.queue.drain { frame in
            handed.append(frame)
            return true
        }
        XCTAssertEqual(handed, [Data([1]), Data([2])])
        XCTAssertEqual(s.queue.pendingCount, 0)
    }

    func testHandOverWithoutALiveLinkStartsFreshAndReportsWhatWasLeft() {
        var s = OutboundSession()
        _ = s.sender.make(.text("a"), focusEpoch: 1, fromDraft: true); _ = s.sender.make(.backspace, focusEpoch: 1)
        s.queue.enqueue(Data([1]))
        let id = s.sender.sessionId
        XCTAssertEqual(s.handOver(linkCanSendEvents: false), .init(count: 2, draft: [.text("a")]))
        XCTAssertNotEqual(s.sender.sessionId, id)
        XCTAssertEqual(s.queue.pendingCount, 0)
        XCTAssertEqual(s.sender.pendingCount, 0)
    }

    func testHandOverWithoutALiveLinkReturnsTheUnansweredDraftEventsInOrder() {
        var s = OutboundSession()
        let answered = s.sender.make(.text("one"), focusEpoch: 1, fromDraft: true)
        _ = s.sender.make(.returnKey, focusEpoch: 1, fromDraft: true)
        _ = s.sender.make(.text("x"), focusEpoch: 1)
        _ = s.sender.make(.text("two"), focusEpoch: 1, fromDraft: true)
        s.sender.acknowledged(Ack(eventId: answered.eventId, result: .posted))
        XCTAssertEqual(
            s.handOver(linkCanSendEvents: false), .init(count: 3, draft: [.returnKey, .text("two")]))
    }
}
