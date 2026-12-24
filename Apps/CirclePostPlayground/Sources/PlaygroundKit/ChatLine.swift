import CircleChatKit
import Foundation

/// One message as a chat window shows it.
public struct ChatLine: Identifiable, Equatable, Sendable {
    public enum State: Sendable {
        /// Only here; the server does not have it.
        case notSent
        /// Sent, but no answer arrived. The next fetch settles it.
        case unresolved
        /// In the log of the server. Says nothing about who has read it.
        case stored
        /// Other messages were faster every time.
        case overtaken

        public var phrase: Phrase {
            switch self {
            case .notSent: Phrase("Not sent", de: "Nicht gesendet")
            case .unresolved: Phrase("Sent, no answer yet", de: "Gesendet, noch keine Antwort")
            case .stored: Phrase("Stored", de: "Gespeichert")
            case .overtaken: Phrase("Not stored", de: "Nicht gespeichert")
            }
        }
    }

    public let id: String
    /// The place in the log of the Circle, once the server has the message.
    public let sequence: UInt64?
    /// The member ID of the sender.
    public let sender: String?
    public let isOwn: Bool
    public let text: String
    public let state: State

    public var canBeSentAgain: Bool { isOwn && (state == .notSent || state == .overtaken) }

    init(_ message: ChatMessage) {
        id = message.id
        sequence = message.sequence
        sender = message.sender
        isOwn = message.own
        text = message.text
        state = switch message.delivery {
        case .notSent: .notSent
        case .sending: .unresolved
        case .stored: .stored
        case .failed: .overtaken
        }
    }
}

extension PersonChat {
    public var lines: [ChatLine] { messages.map(ChatLine.init) }
}

extension Data {
    /// Two hexadecimal digits per byte with spaces in between.
    public var hex: String {
        map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined(separator: " ")
    }
}
