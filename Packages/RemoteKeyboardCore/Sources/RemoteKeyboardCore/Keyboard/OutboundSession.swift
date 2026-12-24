import Foundation

/// What the keyboard has on its way to the Mac: the sender that numbers the events and the frames not yet handed to
/// the radio. The two are kept or replaced together: the frames belong to events of that sender's session.
public struct OutboundSession: Sendable {
    public var sender = EventSender(sessionId: UUID())
    public var queue = NotifyQueue()

    public init() {}

    /// Another keyboard controller takes over, or the appearance ends.
    ///
    /// On a live link nothing changes: the Mac pins the first session id a connection carries, and dropping the
    /// queued frames would leave it with half a message. Without one, both start fresh and what the old sender never
    /// got an answer for is returned, so the caller can give the draft's text back.
    public mutating func handOver(linkCanSendEvents: Bool) -> EventSender.Unconfirmed {
        if linkCanSendEvents { return EventSender.Unconfirmed(count: 0, draft: []) }
        let unanswered = sender.linkLost()
        sender = EventSender(sessionId: UUID())
        queue.removeAll()
        return unanswered
    }
}
