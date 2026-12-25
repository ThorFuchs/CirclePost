import Foundation

/// Plain words for what the server reports. An unknown value keeps its
/// protocol name.
extension Phrase {
    public static func operation(_ name: String?) -> Phrase {
        switch name {
        case "discovery": Phrase("Discovery", de: "Erkundung")
        case "provision": Phrase("Create", de: "Anlegen")
        case "activate": Phrase("Activate", de: "Aktivieren")
        case "abort": Phrase("Abort", de: "Abbrechen")
        case "head": Phrase("Read head", de: "Stand lesen")
        case "fetch": Phrase("Fetch", de: "Holen")
        case "append": Phrase("Append", de: "Anhängen")
        case "leave": Phrase("Leave", de: "Verlassen")
        case "rotation-register": Phrase("New key", de: "Neuer Schlüssel")
        case "rotation-confirm": Phrase("Confirm key", de: "Schlüssel bestätigen")
        case let name?: Phrase(name, de: name)
        case nil: Phrase("Unknown request", de: "Unbekannte Anfrage")
        }
    }

    /// One sentence about the outcome of a request.
    static func outcome(status: Int, code: String?, operation: String?) -> Phrase {
        guard let code else {
            return switch (operation, status) {
            case ("append", 201): Phrase("The server stored the message and gave it the next number.",
                                         de: "Der Server hat die Nachricht gespeichert und ihr die nächste Nummer gegeben.")
            case ("append", _): Phrase("The server had this message already and answered with the same receipt.",
                                       de: "Der Server hatte diese Nachricht schon und hat mit derselben Quittung geantwortet.")
            case ("provision", 201): Phrase("The server created the Circle and gave it a random ID. It waits for the members.",
                                            de: "Der Server hat den Circle angelegt und ihm eine zufällige ID gegeben. Er wartet auf die Mitglieder.")
            case ("fetch", _): Phrase("The server handed over the stored messages that this member did not have yet, if there were any.",
                                      de: "Der Server hat die gespeicherten Nachrichten übergeben, die dieses Mitglied noch nicht hatte, falls es welche gab.")
            case ("head", _): Phrase("The server said which number the newest message has.",
                                     de: "Der Server hat gesagt, welche Nummer die neueste Nachricht hat.")
            case ("leave", _): Phrase("The member left. The server closed the Circle for everybody.",
                                      de: "Das Mitglied ist gegangen. Der Server hat den Circle für alle geschlossen.")
            case ("rotation-register", _): Phrase("The member announced a new key, signed with the old one.",
                                                  de: "Das Mitglied hat einen neuen Schlüssel angemeldet, signiert mit dem alten.")
            case ("rotation-confirm", _): Phrase("The member confirmed the new key by signing with it. The old one is no longer valid.",
                                                 de: "Das Mitglied hat den neuen Schlüssel bestätigt, indem es damit signiert hat. Der alte gilt nicht mehr.")
            case ("discovery", _): Phrase("The server said what it offers, for example how long it keeps messages. Anybody may ask that.",
                                          de: "Der Server hat gesagt, was er anbietet, zum Beispiel wie lange er Nachrichten aufbewahrt. Das darf jeder fragen.")
            case ("activate", 200): Phrase("Everybody has confirmed. The Circle is active.",
                                           de: "Alle haben bestätigt. Der Circle ist aktiv.")
            case ("activate", 202): Phrase("The confirmation counts. The server waits for the other members.",
                                           de: "Die Bestätigung zählt. Der Server wartet auf die anderen Mitglieder.")
            default: Phrase("The server answered the request.", de: "Der Server hat die Anfrage beantwortet.")
            }
        }
        switch code.replacingOccurrences(of: "circlepost.", with: "") {
        case "authentication_failed" where operation == "activate":
            return Phrase("The server does not know this Circle yet. The person asked before the inviting person had created it, and asks again.",
                          de: "Der Server kennt diesen Circle noch nicht. Die Person hat gefragt, bevor die einladende Person ihn angelegt hatte, und fragt wieder.")
        case "authentication_failed", "authentication_required":
            return Phrase("The server cannot tell that the request comes from a member. It does not say whether the Circle exists.",
                          de: "Der Server kann nicht erkennen, dass die Anfrage von einem Mitglied kommt. Er sagt nicht, ob es den Circle gibt.")
        case "head_changed":
            return Phrase("Another message was faster. The sender fetches it and tries again.",
                          de: "Eine andere Nachricht war schneller. Der Absender holt sie und versucht es noch einmal.")
        case "circle_closed":
            return Phrase("The Circle is closed. The server stores nothing more in it.",
                          de: "Der Circle ist geschlossen. Der Server speichert darin nichts mehr.")
        case "cursor_expired":
            return Phrase("The person was away too long. The next messages are deleted.",
                          de: "Die Person war zu lange weg. Die nächsten Nachrichten sind gelöscht.")
        case "authorization_key_inactive":
            return Phrase("This key is not valid, or not any more.", de: "Dieser Schlüssel gilt nicht oder nicht mehr.")
        case "member_not_authorized":
            return Phrase("This member may not do this, for example after leaving.",
                          de: "Dieses Mitglied darf das nicht, zum Beispiel nach dem Verlassen.")
        case "rate_limited", "circle_capacity":
            return Phrase("There were too many requests or messages. The sender must wait.",
                          de: "Es waren zu viele Anfragen oder Nachrichten. Der Absender muss warten.")
        case "delivery_service_unavailable":
            return Phrase("The server cannot answer right now.", de: "Der Server kann gerade nicht antworten.")
        default:
            return Phrase("The server refused the request.", de: "Der Server hat die Anfrage abgelehnt.")
        }
    }
}

/// Says which line of the log to look for.
public struct RequestInLog: Equatable, Sendable {
    public let operation: String
    /// The ID in the line. Before the server has created a Circle, that of its
    /// formation.
    public let circleID: String
    public let isRefused: Bool

    init(_ operation: String, in circleID: String, isRefused: Bool) {
        (self.operation, self.circleID, self.isRefused) = (operation, circleID, isRefused)
    }
}

/// What an operator can count, for the whole server.
public struct ServerCounters: Equatable, Sendable {
    public var circles = 0
    public var requests = 0
    /// Messages that the server holds now.
    public var stored = 0
    /// Their encrypted size.
    public var bytes = 0
}

extension Playground {
    public var counters: ServerCounters {
        let circles = server.overview?.circles ?? []
        return ServerCounters(circles: circles.count, requests: server.log.totalRequests,
                              stored: circles.reduce(0) { $0 + Int($1.retainedMessages) },
                              bytes: circles.reduce(0) { $0 + Int($1.retainedPayloadBytes) })
    }

    /// The newest line about such a request.
    public func line(of request: RequestInLog) -> LogLine? {
        server.log.entries.last {
            ($0.event.circleID ?? $0.event.formationID) == request.circleID && $0.event.operation == request.operation && $0.isDenied == request.isRefused
        }.map(line)
    }

    /// The line in which the server stored this message.
    public func line(storing sequence: UInt64, in circleID: String) -> LogLine? {
        server.log.entries.last {
            $0.event.circleID == circleID && $0.event.operation == "append" && $0.event.sequence == sequence && $0.event.status == 201
        }.map(line)
    }
}
