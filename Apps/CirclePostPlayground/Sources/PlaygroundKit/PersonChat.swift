import CircleChatKit
import CirclePost
import Foundation
import Observation

/// One chat window: what one person has in one Circle. An error stays in
/// `problem` until the next action in this window succeeds.
@MainActor @Observable
public final class PersonChat: Identifiable {
    public nonisolated let circleID: String
    public let person: Person
    /// In the order of the server; messages that it does not have come last.
    public private(set) var messages: [ChatMessage] = []
    public private(set) var state: ChatState?
    public private(set) var problem: Phrase?

    private let chat: CircleChat
    private let turn = Turn()

    init(person: Person, chat: CircleChat) {
        self.person = person
        self.chat = chat
        circleID = chat.circleID
    }

    /// Fetches what is new and finishes a send whose outcome was unknown.
    /// A closed Circle has nothing new, and a person who left may not ask.
    public func refresh() async {
        if state?.closed == true { return }
        await perform { try await self.chat.refresh() }
    }

    /// Sends `text`. Without a connection it stays here as not sent. Returns
    /// `false` if the text did not become a message, for example because it is
    /// too long.
    @discardableResult
    public func send(_ text: String) async -> Bool {
        let before = Set(messages.map(\.id))
        await perform { try await self.chat.send(text) }
        return messages.contains { $0.own && $0.text == text && !before.contains($0.id) }
    }

    /// Sends a message again that was not sent. It keeps its ID, so it stays
    /// one message. CircleChatKit has no call for this yet, so this uses the
    /// session below it (ThorFuchs/CirclePost-SDK#30).
    public func sendAgain(_ messageID: ChatMessage.ID) async {
        await perform {
            // Settles an unknown outcome first; the message may be stored.
            try await self.chat.refresh()
            let message = try await self.chat.messages().first { $0.id == messageID }
            guard let message, message.own else { throw PlaygroundError.messageCannotBeSentAgain }
            switch message.delivery {
            case .stored, .sending: return
            case .notSent, .failed: break
            }
            let payload = try ChatPayload.encode(message.text)
            let session = try await self.chat.member.session()
            for _ in 0..<CircleChat.maxAttempts {
                let outcome = try await session.send(payload, intentRef: message.id)
                try await self.chat.refresh()
                // Not accepted: another message took the place in the log.
                guard case .notAccepted = outcome else { return }
            }
        }
    }

    /// Replaces the key with which this person signs requests in this Circle.
    /// The member ID stays.
    public func changeKey() async {
        await perform {
            _ = try await self.chat.member.rotateKey()
            try await self.chat.refresh()
        }
    }

    /// Leaves, which closes the Circle for everybody.
    public func leave() async {
        await perform {
            if case let .pending(reason, _) = try await self.chat.leave() { throw PlaygroundError.leavingUnconfirmed(reason) }
        }
    }

    /// Whether this person can still write here.
    public var canWrite: Bool { state.map { !$0.closed && !$0.leaving && $0.blocked == nil && !$0.historyIncomplete } ?? true }

    /// Why nothing can be written here any more.
    public var notice: Phrase? {
        guard let state else { return nil }
        if state.historyIncomplete || state.blocked != nil {
            return Phrase("\(person.name) was away too long. Messages in between are deleted, so this chat stops here for good. If the Circle is closed later, \(person.name) will not see it. A new Circle helps.",
                          de: "\(person.name) war zu lange weg. Nachrichten dazwischen sind gelöscht, deshalb endet dieser Chat hier für immer. Wird der Circle später geschlossen, sieht \(person.name) das nicht. Ein neuer Circle hilft.")
        }
        if state.closed {
            return Phrase("This Circle is closed. The messages stay readable, but nobody can write any more.",
                          de: "Dieser Circle ist geschlossen. Die Nachrichten bleiben lesbar, aber niemand kann mehr schreiben.")
        }
        return nil
    }

    private func perform(_ work: @MainActor () async throws -> Void) async {
        await turn.run {
            do {
                try await work()
                problem = nil
            } catch {
                problem = .explaining(error)
            }
            do {
                messages = Self.ordered(try await chat.messages())
                state = try await chat.state()
            } catch {
                problem = .explaining(error)
            }
        }
    }

    static func ordered(_ messages: [ChatMessage]) -> [ChatMessage] {
        messages.filter { $0.sequence != nil }.sorted { $0.sequence! < $1.sequence! } + messages.filter { $0.sequence == nil }
    }
}
