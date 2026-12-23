import Foundation

/// Builds the events of one keyboard appearance and counts the ones the Receiver has not answered yet.
///
/// A key is pending from `make` until its ack arrives. When the link drops, `linkLost()` reports how many keys are
/// still unconfirmed and forgets them: they are never sent again, because the Receiver may or may not have typed them.
/// The events made from the draft are also kept, text included, in memory only and only until their ack, so that the
/// caller can put that text back in the draft for the user to check.
public struct EventSender: Sendable {
    /// What `linkLost()` found unanswered: every typed key, and among them the draft's events in the order they were made.
    public struct Unconfirmed: Equatable, Sendable {
        public let count: Int
        public let draft: [EventKind]

        public init(count: Int, draft: [EventKind]) {
            self.count = count
            self.draft = draft
        }
    }

    public let sessionId: UUID
    private var seq: UInt64 = 0
    private var pending: Set<UUID> = []
    /// The unanswered events that came from the draft, oldest first.
    private var pendingDraft: [(id: UUID, kind: EventKind)] = []

    public init(sessionId: UUID) {
        self.sessionId = sessionId
    }

    /// Typed keys sent and not yet acknowledged. Probes are not counted.
    public var pendingCount: Int { pending.count }

    /// Numbers the event from 1 within the session. A probe carries no focus epoch whatever is passed.
    public mutating func make(_ kind: EventKind, focusEpoch: UInt64?, fromDraft: Bool = false) -> KeyboardEvent {
        seq += 1
        let event = KeyboardEvent(
            protocolVersion: KeyboardEvent.currentVersion, eventId: UUID(), sessionId: sessionId, seq: seq,
            focusEpoch: kind.carriesFocusEpoch ? focusEpoch : nil, kind: kind)
        if kind.carriesFocusEpoch {
            pending.insert(event.eventId)
            if fromDraft { pendingDraft.append((id: event.eventId, kind: kind)) }
        }
        return event
    }

    /// Any answer, including a refusal, settles the key: the Receiver handled it.
    public mutating func acknowledged(_ ack: Ack) {
        settle(ack.eventId)
    }

    /// An event made but never handed to the radio (encoding failed). It is not pending, and when it is the newest
    /// its number is reused so the Receiver sees no gap.
    public mutating func unsent(_ event: KeyboardEvent) {
        settle(event.eventId)
        if event.seq == seq { seq -= 1 }
    }

    /// The link went away. Returns the keys that never got an answer and clears them; nothing is resent.
    public mutating func linkLost() -> Unconfirmed {
        let unconfirmed = Unconfirmed(count: pending.count, draft: pendingDraft.map { $0.kind })
        pending.removeAll()
        pendingDraft.removeAll()
        return unconfirmed
    }

    private mutating func settle(_ eventId: UUID) {
        guard pending.remove(eventId) != nil else { return }
        pendingDraft.removeAll { $0.id == eventId }
    }
}
