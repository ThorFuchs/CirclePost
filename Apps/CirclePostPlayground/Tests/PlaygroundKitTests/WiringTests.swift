// Proves that the parts fit: the real server and two real SDK participants in
// one process form a Circle and exchange a message over HTTP. The hand-over of
// envelopes below is test code; step 1 of Docs/Plan.md builds the real one.
import CircleChatKit
import CircleMonitorKit
import CirclePost
import Foundation
import Testing

/// Carries formation envelopes from each device to the other one.
private final class Wire: @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [(from: Int, envelope: Data)] = []

    func put(_ from: Int, _ envelopes: [Data]) { lock.withLock { queue += envelopes.map { (from, $0) } } }
    private func next() -> (from: Int, envelope: Data)? { lock.withLock { queue.isEmpty ? nil : queue.removeFirst() } }

    func deliver(to devices: [ChatDevice]) async {
        while let (from, envelope) = next() {
            let disposition = await devices[1 - from].hub.receive(envelope)
            #expect(disposition == .accepted || disposition == .duplicate)
        }
    }
}

@Suite struct WiringTests {
    @Test(.timeLimit(.minutes(1))) @MainActor
    func serverAndTwoPeopleInOneProcess() async throws {
        var settings = MonitorSettings()
        settings.port = 0
        let server = MonitorModel(settings: settings)
        await server.start()
        let session = try #require(server.phase.session)
        let port = try #require(session.listen.split(separator: ":").last.flatMap { UInt16($0) })
        let transport = try #require(URLSessionTransport(loopbackPort: port))

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("playground-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let wire = Wire()
        var devices: [ChatDevice] = []
        for i in 0..<2 {
            let device = try ChatDevice(
                directory: directory.appendingPathComponent("\(i)"), keys: InMemoryAuthorizationKeyStore(),
                makeClient: { CirclePostClient(origin: try DeliveryOrigin($0), transport: transport) })
            await device.hub.connect { wire.put(i, $0) }
            devices.append(device)
        }
        let (peter, paul) = (devices[0], devices[1])

        let created = try await peter.createCircle(ownLabel: "Peter", otherLabels: ["Paul"], deliveryOrigin: session.origin)
        let id = created.formationID
        let slot = try #require(try await peter.status(id).slots.first { !$0.own })
        let (_, answer) = try await paul.scanInvitation(try await peter.hub.pairingQR(formationID: id, slotID: slot.slotId))
        try await peter.hub.scanResponse(formationID: id, qrText: answer)
        await wire.deliver(to: devices)
        // The record of an invitee has no origin until its status was read.
        _ = try await paul.status(id)
        try await paul.hub.consent(formationID: id)
        await wire.deliver(to: devices)
        try await peter.hub.finalize(formationID: id)
        await wire.deliver(to: devices)

        async let first = peter.activateUntilSettled(id, poll: 1)
        async let second = paul.activateUntilSettled(id, poll: 1)
        let progress = try await [first, second]
        #expect(progress == [.activated, .activated])

        try await peter.chat(id).send("Hello Paul")
        let chat = try await paul.chat(id)
        try await chat.refresh()
        let texts = try await chat.messages().map(\.text)
        #expect(texts == ["Hello Paul"])

        // The server counted one stored message. It gets no names and no text.
        await server.refresh()
        #expect(server.overview?.circles.first?.headSequence == 1)
        await server.stop()
    }
}
