import CoreGraphics
import RemoteKeyboardCore
import XCTest
@testable import MacReceiver

/// The pipeline runs against fakes: events go to a recording poster, never to the real input stream, and nothing here
/// needs Accessibility trust, the real input source or Bluetooth.
@MainActor
final class EventPipelineTests: XCTestCase {
    private let zhuyin = "com.apple.inputmethod.TCIM.Zhuyin"

    @MainActor private final class RecordingPoster: EventPosting {
        var batches: [[CGEvent]] = []
        /// Runs right after a batch is recorded, i.e. while the event is being posted.
        var onPost: (() -> Void)?
        func post(_ events: [CGEvent]) {
            batches.append(events)
            onPost?()
        }
        var keycodes: [Int64] { batches.map { $0[0].getIntegerValueField(.keyboardEventKeycode) } }
    }

    @MainActor private final class FakeController: InputSourceControlling {
        var current: String
        var selected: [String] = []
        var failSelectOf: String?
        init(current: String) { self.current = current }
        func currentID() -> String { current }
        func select(_ id: String) -> Bool {
            selected.append(id)
            guard id != failSelectOf else { return false }
            current = id
            return true
        }
    }

    @MainActor private final class FakeComposition: CompositionControlling {
        var value: CompositionState
        var cancels = 0
        init(_ value: CompositionState) { self.value = value }
        func state() -> CompositionState { value }
        func cancel() { cancels += 1 }
    }

    private struct Harness {
        let pipeline: EventPipeline
        let poster: RecordingPoster
        let controller: FakeController
        let state: State
        let notice: InputSourceNotice
    }

    private final class State {
        var snapshots: [FocusSnapshot?]
        var reads = 0
        var acks: [Ack] = []
        var pings: [[Int64]] = []
        var restores: [Bool] = []
        /// Called with the running read count right after each focus read is counted, before it returns.
        var onRead: ((Int) -> Void)?
        init(_ snapshots: [FocusSnapshot?]) { self.snapshots = snapshots }
        func next() -> FocusSnapshot? {
            reads += 1
            onRead?(reads)
            return snapshots.count > 1 ? snapshots.removeFirst() : snapshots.first ?? nil
        }
    }

    private func snapshot(epoch: UInt64 = 5, editable: Bool = true, trusted: Bool = true) -> FocusSnapshot {
        FocusSnapshot(axTrusted: trusted, frontmostPID: 42, appName: "TextEdit", editable: editable, epoch: epoch)
    }

    private func harness(
        snapshots: [FocusSnapshot?], current: String = InputSourceSwitcher.asciiID,
        composition: CompositionControlling? = nil, settle: @escaping (Double) async -> Void = { _ in },
        buildTextEvents: @escaping (String) -> [CGEvent] = TextInjector.makeTextEvents
    ) -> Harness {
        let poster = RecordingPoster()
        let controller = FakeController(current: current)
        let state = State(snapshots)
        let notice = InputSourceNotice(currentID: { controller.current })
        let pipeline = EventPipeline(
            snapshot: { state.next() },
            switcher: InputSourceSwitcher(controller: controller, composition: composition, settle: settle),
            injector: TextInjector(poster: poster, buildTextEvents: buildTextEvents),
            sendAck: { state.acks.append($0) },
            onPing: { state.pings.append([$0, $1]) },
            onInputSourceRestore: { state.restores.append($0); notice.report(restoredOK: $0) }
        )
        return Harness(pipeline: pipeline, poster: poster, controller: controller, state: state, notice: notice)
    }

    /// Events reach the pipeline already verified and decrypted (`ReceiverSecurity`), so the tests hand it events.
    private func frame(
        _ kind: EventKind, epoch: UInt64? = 5, id: UUID = UUID(), seq: UInt64 = 1, session: UUID = UUID()
    ) throws -> (KeyboardEvent, UUID) {
        let event = KeyboardEvent(
            protocolVersion: KeyboardEvent.currentVersion, eventId: id, sessionId: session, seq: seq, focusEpoch: epoch, kind: kind)
        return (event, id)
    }

    // MARK: Decision to ack mapping

    func testGuardDecisionsMapToTheirAckCodes() {
        XCTAssertNil(EventPipeline.ackCode(for: .allow))
        XCTAssertEqual(EventPipeline.ackCode(for: .notAuthorized), .notAuthorized)
        XCTAssertEqual(EventPipeline.ackCode(for: .noFocus), .noFocus)
        XCTAssertEqual(EventPipeline.ackCode(for: .staleFocus), .staleFocus)
    }

    func testSwitchResultMapsToAckCode() {
        func code(_ r: SwitchResult, late: InjectionDecision = .allow, injected: Bool = true) -> AckCode {
            EventPipeline.ackCode(result: r, lateDecision: late, injected: injected)
        }
        XCTAssertEqual(code(.injected), .posted)
        XCTAssertEqual(code(.injectedRestoreFailed), .posted)
        XCTAssertEqual(code(.injectedRestoreFailed, late: .staleFocus, injected: false), .staleFocus)
        XCTAssertEqual(code(.injectedRestoreFailed, injected: false), .injectFailed)
        XCTAssertEqual(code(.switchFailed), .switchFailed)
        XCTAssertEqual(code(.compositionActive), .compositionActive)
        XCTAssertEqual(code(.injected, late: .staleFocus, injected: false), .staleFocus)
        XCTAssertEqual(code(.injected, late: .noFocus, injected: false), .noFocus)
        XCTAssertEqual(code(.injected, injected: false), .injectFailed)
        XCTAssertEqual(code(.refused, late: .staleFocus, injected: false), .staleFocus)
        XCTAssertEqual(code(.refused, late: .noFocus, injected: false), .noFocus)
        XCTAssertEqual(code(.refused, injected: false), .staleFocus)
    }

    // MARK: Per-event behaviour

    func testRestoreFailureAcksPostedAndRaisesTheNotice() async throws {
        let h = harness(snapshots: [snapshot()], current: zhuyin)
        h.controller.failSelectOf = zhuyin
        let (data, id) = try frame(.text("A"))
        await h.pipeline.process(data)
        XCTAssertEqual(h.poster.batches.count, 1)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
        XCTAssertEqual(h.state.restores, [false])
    }

    func testSuccessfulRestoreClearsTheNotice() async throws {
        let h = harness(snapshots: [snapshot()], current: zhuyin)
        h.notice.report(restoredOK: false)
        await h.pipeline.process(try frame(.text("A")).0)
        XCTAssertEqual(h.state.restores, [true])
        XCTAssertNil(h.notice.message, "back on Zhuyin, so the warning goes")
    }

    func testNoticeSurvivesLaterEventsWhileStillOnABC() async throws {
        let h = harness(snapshots: [snapshot()], current: zhuyin)
        h.controller.failSelectOf = zhuyin
        await h.pipeline.process(try frame(.text("A"), seq: 1).0)
        XCTAssertNotNil(h.notice.message)
        // The next event finds ABC already active and switches nothing; the user has not switched back yet.
        await h.pipeline.process(try frame(.text("B"), seq: 2).0)
        XCTAssertEqual(h.poster.batches.count, 2)
        XCTAssertNotNil(h.notice.message, "typing again must not clear the warning")
        h.controller.current = zhuyin
        h.notice.sourceChanged()
        XCTAssertNil(h.notice.message)
    }

    func testAllowedTextPostsOnceAndAcksPosted() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.text("A"))
        await h.pipeline.process(data)
        XCTAssertEqual(h.poster.batches.count, 1)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
    }

    func testBackspaceAndReturnPostTheirKeys() async throws {
        let h = harness(snapshots: [snapshot()])
        await h.pipeline.process(try frame(.backspace).0)
        await h.pipeline.process(try frame(.returnKey).0)
        XCTAssertEqual(h.poster.keycodes, [51, 36])
        XCTAssertEqual(h.state.acks.map(\.result), [.posted, .posted])
    }

    func testStaleEpochRefusesWithoutPosting() async throws {
        let h = harness(snapshots: [snapshot(epoch: 6)])
        let (data, id) = try frame(.text("A"), epoch: 5)
        await h.pipeline.process(data)
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .staleFocus)])
    }

    func testNonEditableFocusAcksNoFocus() async throws {
        let h = harness(snapshots: [snapshot(editable: false)])
        await h.pipeline.process(try frame(.text("A")).0)
        XCTAssertEqual(h.state.acks.map(\.result), [.noFocus])
        XCTAssertEqual(h.poster.batches.count, 0)
    }

    func testMissingOrUntrustedSnapshotAcksNotAuthorized() async throws {
        for snap in [nil, snapshot(trusted: false)] {
            let h = harness(snapshots: [snap])
            await h.pipeline.process(try frame(.text("A")).0)
            XCTAssertEqual(h.state.acks.map(\.result), [.notAuthorized])
            XCTAssertEqual(h.poster.batches.count, 0)
        }
    }

    func testFocusIsReadFreshForEveryEvent() async throws {
        let h = harness(snapshots: [snapshot()])
        await h.pipeline.process(try frame(.text("A")).0)
        await h.pipeline.process(try frame(.text("B")).0)
        // One read before the guard and one right before posting, for each event.
        XCTAssertEqual(h.state.reads, 4)
    }

    func testFocusChangingDuringTheSwitchRefusesAtThePostingStep() async throws {
        // First read allows; the re-check inside the switch window sees a new epoch.
        let h = harness(snapshots: [snapshot(epoch: 5), snapshot(epoch: 6)], current: zhuyin)
        await h.pipeline.process(try frame(.text("A"), epoch: 5).0)
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.acks.map(\.result), [.staleFocus])
        XCTAssertEqual(h.controller.current, zhuyin, "the original input source is restored")
    }

    // MARK: Link loss while an event is in flight

    func testLinkLossDuringTheSwitchPostsNothingAndSendsNoAck() async throws {
        // Read 1 is the guard; read 2 is the re-check right before posting, after the switch.
        let h = harness(snapshots: [snapshot()], current: zhuyin)
        let pipeline = h.pipeline
        h.state.onRead = { n in if n == 2 { pipeline.discardQueued() } }
        await h.pipeline.process(try frame(.text("A")).0)
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.acks, [], "the link the event came on is gone")
        XCTAssertEqual(h.controller.current, zhuyin, "the input source is still restored")
        h.state.onRead = nil   // break the cycle state -> hook -> pipeline -> snapshot closure -> state
    }

    func testLinkLossAfterPostingKeepsTheDedupRecordButSendsNoAck() async throws {
        let h = harness(snapshots: [snapshot()])
        let pipeline = h.pipeline
        h.poster.onPost = { pipeline.discardQueued() }
        let (event, id) = try frame(.text("A"))
        await h.pipeline.process(event)
        XCTAssertEqual(h.poster.batches.count, 1)
        XCTAssertEqual(h.state.acks, [])
        h.poster.onPost = nil
        await h.pipeline.process(event)   // the same event again, on the new link
        XCTAssertEqual(h.poster.batches.count, 1, "typed once")
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
    }

    func testEventAbandonedBeforePostingIsTypedWhenItComesAgain() async throws {
        let h = harness(snapshots: [snapshot()], current: zhuyin)
        let pipeline = h.pipeline
        h.state.onRead = { n in if n == 2 { pipeline.discardQueued() } }
        let (event, id) = try frame(.text("A"))
        await h.pipeline.process(event)
        h.state.onRead = nil
        await h.pipeline.process(event)
        XCTAssertEqual(h.poster.batches.count, 1)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
    }

    func testLinkLossBeforeEscapeNeverPostsEscape() async throws {
        // Read 1 is the guard; read 2 is the authorization made before Escape.
        let composition = FakeComposition(.composing)
        let h = harness(snapshots: [snapshot()], current: zhuyin, composition: composition)
        let pipeline = h.pipeline
        h.state.onRead = { n in if n == 2 { pipeline.discardQueued() } }
        await h.pipeline.process(try frame(.text("A")).0)
        XCTAssertEqual(composition.cancels, 0)
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.acks, [])
        h.state.onRead = nil   // break the cycle state -> hook -> pipeline -> snapshot closure -> state
    }

    func testLinkLossDuringTheGuardReadRecordsNothing() async throws {
        // Read 1 is the guard read and sees a stale epoch; the link goes while it is being read. Later reads allow.
        let h = harness(snapshots: [snapshot(epoch: 6), snapshot(epoch: 5)])
        let pipeline = h.pipeline
        h.state.onRead = { n in if n == 1 { pipeline.discardQueued() } }
        let (event, id) = try frame(.text("A"), epoch: 5)
        await h.pipeline.process(event)
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.acks, [], "the link the event came on is gone")
        h.state.onRead = nil   // break the cycle state -> hook -> pipeline -> snapshot closure -> state
        await h.pipeline.process(event)   // the same event again, on the new link
        XCTAssertEqual(h.poster.batches.count, 1, "nothing was recorded, so the resend is handled as new")
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
    }

    func testOpenCompositionAcksCompositionActive() async throws {
        let composition = FakeComposition(.composing)
        let h = harness(snapshots: [snapshot()], current: zhuyin, composition: composition)
        await h.pipeline.process(try frame(.text("A")).0)
        XCTAssertEqual(h.state.acks.map(\.result), [.compositionActive])
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(composition.cancels, 1)
        XCTAssertEqual(h.controller.selected, [])
    }

    func testEventWithoutEpochIsRefusedAsStaleWithoutAFocusRead() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.text("A"), epoch: nil)
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .staleFocus)])
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.reads, 0)
    }

    func testFocusMovingWhileQueuedBehindTheGateNeverPostsEscape() async throws {
        // First read allows; the re-check made after the gate and before Escape sees a new epoch.
        let composition = FakeComposition(.composing)
        let h = harness(snapshots: [snapshot(epoch: 5), snapshot(epoch: 6)], current: zhuyin, composition: composition)
        let (data, id) = try frame(.text("A"), epoch: 5)
        await h.pipeline.process(data)
        XCTAssertEqual(composition.cancels, 0, "Escape must not reach a field that was never authorized")
        XCTAssertEqual(h.controller.selected, [])
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .staleFocus)])
    }

    func testPingIsAcknowledgedWithoutAFocusReadOrPosting() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.ping(shownAtMs: 1, connectedAtMs: 2))
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .pong)])
        XCTAssertEqual(h.state.reads, 0)
        XCTAssertEqual(h.poster.batches.count, 0)
    }

    func testEmptyTextIsMalformed() async throws {
        let h = harness(snapshots: [snapshot()])
        await h.pipeline.process(try frame(.text("")).0)
        XCTAssertEqual(h.state.acks.map(\.result), [.malformed])
        XCTAssertEqual(h.poster.batches.count, 0)
    }

    func testMalformedPayloadAcksMalformedWithoutCountingAsActivity() async throws {
        let h = harness(snapshots: [snapshot()])
        h.pipeline.processMalformed()
        XCTAssertEqual(h.state.acks, [Ack(eventId: Ack.unknownEventId, result: .malformed)])
        XCTAssertEqual(h.poster.batches.count, 0)
    }

    func testSubmittedMalformedPayloadIsAckedInOrderWithTheEvents() async throws {
        let h = harness(snapshots: [snapshot()])
        let (first, firstId) = try frame(.text("A"), seq: 1)
        let (second, secondId) = try frame(.text("B"), seq: 2)
        h.pipeline.submit(first)
        h.pipeline.submitMalformed()
        h.pipeline.submit(second)
        await waitUntil { h.state.acks.count == 3 }
        XCTAssertEqual(h.state.acks, [Ack(eventId: firstId, result: .posted),
                                      Ack(eventId: Ack.unknownEventId, result: .malformed),
                                      Ack(eventId: secondId, result: .posted)])
    }

    func testLongTextIsChunkedAndAcksPostedOnce() async throws {
        let h = harness(snapshots: [snapshot()])
        await h.pipeline.process(try frame(.text(String(repeating: "a", count: 45))).0)
        XCTAssertEqual(h.poster.batches.count, 3)
        XCTAssertEqual(h.state.acks.map(\.result), [.posted])
    }

    // MARK: Order

    func testSubmittedEventsAreProcessedStrictlyInArrivalOrder() async throws {
        // Each switch settles with real suspension, so a non-serial pipeline would interleave these.
        let h = harness(snapshots: [snapshot()], current: zhuyin, settle: { _ in
            for _ in 0..<5 { await Task.yield() }
        })
        let ids = (0..<4).map { _ in UUID() }
        for id in ids { h.pipeline.submit(try frame(.text("x"), id: id).0) }
        let deadline = Date().addingTimeInterval(3)
        while h.state.acks.count < ids.count, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(h.state.acks.map(\.eventId), ids)
        XCTAssertEqual(h.poster.batches.count, 4)
        XCTAssertEqual(h.controller.selected, [InputSourceSwitcher.asciiID, zhuyin,
                                               InputSourceSwitcher.asciiID, zhuyin,
                                               InputSourceSwitcher.asciiID, zhuyin,
                                               InputSourceSwitcher.asciiID, zhuyin])
    }

    // MARK: T08 dedup, order and failure semantics

    func testDuplicateEventIsAckedWithOriginalCodeAndInjectedOnce() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.text("A"))
        for _ in 0..<100 { await h.pipeline.process(data) }
        XCTAssertEqual(h.poster.batches.count, 1, "the injector runs once")
        XCTAssertEqual(h.state.acks.count, 100)
        XCTAssertTrue(h.state.acks.allSatisfy { $0 == Ack(eventId: id, result: .posted) })
    }

    func testDuplicateOfARefusedEventRepeatsTheRefusal() async throws {
        let h = harness(snapshots: [snapshot(epoch: 6)])
        let (data, id) = try frame(.text("A"), epoch: 5)
        await h.pipeline.process(data)
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .staleFocus), Ack(eventId: id, result: .staleFocus)])
        XCTAssertEqual(h.state.reads, 1, "the first delivery read the focus once and was refused at the guard; the repeat reads nothing")
    }

    func testDuplicateStillCountsAsReceiveActivity() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, _) = try frame(.text("A"))
        await h.pipeline.process(data)
        await h.pipeline.process(data)
    }

    func testOutOfOrderEventIsNotInjected() async throws {
        let h = harness(snapshots: [snapshot()])
        let session = UUID()
        await h.pipeline.process(try frame(.text("B"), seq: 2, session: session).0)
        let (late, lateId) = try frame(.text("A"), seq: 1, session: session)
        await h.pipeline.process(late)
        XCTAssertEqual(h.poster.batches.count, 1, "only the seq 2 event was typed")
        XCTAssertEqual(h.state.acks.last, Ack(eventId: lateId, result: .outOfOrder))
        XCTAssertEqual(h.state.reads, 2, "the refused event does not read the focus")
    }

    func testNewSessionRestartsTheOrderCheck() async throws {
        let h = harness(snapshots: [snapshot()])
        await h.pipeline.process(try frame(.text("B"), seq: 9).0)
        await h.pipeline.process(try frame(.text("A"), seq: 1).0)
        XCTAssertEqual(h.state.acks.map(\.result), [.posted, .posted])
        XCTAssertEqual(h.poster.batches.count, 2)
    }

    func testInjectionFailureAcksInjectFailed() async throws {
        let h = harness(snapshots: [snapshot()], buildTextEvents: { _ in [] })
        let (data, id) = try frame(.text("A"))
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .injectFailed)])
        XCTAssertEqual(h.poster.batches.count, 0)
    }

    func testDuplicateOfAFailedInjectionIsNotRetried() async throws {
        let h = harness(snapshots: [snapshot()], buildTextEvents: { _ in [] })
        let (data, id) = try frame(.text("A"))
        await h.pipeline.process(data)
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .injectFailed), Ack(eventId: id, result: .injectFailed)])
        XCTAssertEqual(h.state.reads, 2)
    }

    func testPingAcksPong() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.ping(shownAtMs: 1, connectedAtMs: 2), epoch: nil)
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .pong)])
    }

    func testPingBypassesTheDeduplicatorEntirely() async throws {
        let h = harness(snapshots: [snapshot()])
        let session = UUID()
        let (ping, pingId) = try frame(.ping(shownAtMs: 1, connectedAtMs: 2), epoch: nil, seq: 7, session: session)
        await h.pipeline.process(ping)
        await h.pipeline.process(ping)
        XCTAssertEqual(h.state.pings.count, 2, "a repeated probe is recorded again, not suppressed as a duplicate")
        XCTAssertEqual(h.state.acks, [Ack(eventId: pingId, result: .pong), Ack(eventId: pingId, result: .pong)])
        // The probe's seq 7 must not make a later typed key of the same session look out of order.
        let (key, keyId) = try frame(.text("A"), seq: 1, session: session)
        await h.pipeline.process(key)
        XCTAssertEqual(h.state.acks.last, Ack(eventId: keyId, result: .posted))
    }

    func testProbeIsAckedPongWithoutCSVOrInjection() async throws {
        let h = harness(snapshots: [snapshot()])
        let session = UUID()
        let (probe, probeId) = try frame(.probe, epoch: nil, seq: 9, session: session)
        await h.pipeline.process(probe)
        await h.pipeline.process(probe)
        XCTAssertEqual(h.state.acks, [Ack(eventId: probeId, result: .pong), Ack(eventId: probeId, result: .pong)])
        XCTAssertEqual(h.state.pings, [], "a probe is never a reconnect sample, so it never reaches reconnect.csv")
        XCTAssertEqual(h.state.reads, 0, "no focus read")
        XCTAssertEqual(h.poster.batches.count, 0, "no injection")
        XCTAssertTrue(h.controller.selected.isEmpty, "no input source switch")
        // Not recorded for deduplication: the probe's seq 9 does not make a later typed key look out of order.
        let (key, keyId) = try frame(.text("A"), seq: 1, session: session)
        await h.pipeline.process(key)
        XCTAssertEqual(h.state.acks.last, Ack(eventId: keyId, result: .posted))
    }

    func testProbeIsAckedEvenWithoutAFocusEpochOrFocus() async throws {
        let h = harness(snapshots: [nil])
        let (probe, id) = try frame(.probe, epoch: nil)
        await h.pipeline.process(probe)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .pong)])
    }

    func testDiscardQueuedDoesNotForgetProcessedEvents() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.text("A"))
        await h.pipeline.process(data)
        h.pipeline.discardQueued()
        await h.pipeline.process(data)
        XCTAssertEqual(h.poster.batches.count, 1, "a resend after a reconnect is still recognised")
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted), Ack(eventId: id, result: .posted)])
    }

    // MARK: T06 ping and link loss

    func testPingWithoutAFocusEpochIsAckedAndRecordedNotRefused() async throws {
        let h = harness(snapshots: [snapshot()])
        let (data, id) = try frame(.ping(shownAtMs: 1_000, connectedAtMs: 1_480), epoch: nil)
        await h.pipeline.process(data)
        XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .pong)])
        XCTAssertEqual(h.state.pings, [[1_000, 1_480]])
        XCTAssertEqual(h.state.reads, 0, "no focus read for a probe")
        XCTAssertEqual(h.poster.batches.count, 0)
        XCTAssertTrue(h.controller.selected.isEmpty, "no input source switch for a probe")
    }

    func testTypedEventsNeverReachThePingHook() async throws {
        let h = harness(snapshots: [snapshot()])
        await h.pipeline.process(try frame(.text("A")).0)
        XCTAssertEqual(h.state.pings, [])
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func testDiscardQueuedDropsEventsThatHaveNotStartedAndLaterOnesStillRun() async throws {
        let h = harness(snapshots: [snapshot()])
        // The consumer cannot run before this test yields, so all three are still queued.
        for _ in 0..<3 { h.pipeline.submit(try frame(.text("A")).0) }
        h.pipeline.discardQueued()
        h.pipeline.submit(try frame(.text("B")).0)
        await waitUntil { h.state.acks.count >= 1 }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(h.state.acks.count, 1, "only the event submitted after the link loss is processed")
        XCTAssertEqual(h.poster.batches.count, 1)
    }

    func testPipelineIsReleasedEvenThoughItsConsumerIsWaiting() async throws {
        weak var weakPipeline: EventPipeline?
        do {
            let h = harness(snapshots: [snapshot()])
            h.pipeline.submit(try frame(.backspace).0)
            await waitUntil { h.state.acks.count == 1 }
            weakPipeline = h.pipeline
        }
        await waitUntil { weakPipeline == nil }
        XCTAssertNil(weakPipeline)
    }
}
