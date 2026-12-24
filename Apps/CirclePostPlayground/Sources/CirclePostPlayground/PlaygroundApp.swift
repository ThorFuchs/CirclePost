import AppKit
import PlaygroundKit
import SwiftUI

@main
struct PlaygroundApp: App {
    var body: some Scene {
        WindowGroup("CirclePost Playground") {
            StartView().onAppear {
                // `swift run` starts a bare program without an app bundle.
                NSApplication.shared.setActivationPolicy(.regular)
                NSApplication.shared.activate()
            }
        }
    }
}

/// The scaffold: it starts the real server and lists the people. The core can
/// form Circles and chat; the windows for that come next (Docs/Plan.md).
struct StartView: View {
    @State private var playground = Playground()
    @State private var problem: Phrase?

    var body: some View {
        Form {
            Section("Server") {
                switch playground.server.phase {
                case .running(let session): LabeledContent("Listening on", value: session.listen)
                case .failed(let reason): Label(reason, systemImage: "exclamationmark.triangle")
                case .stopped: Text("Stopped")
                case .starting, .stopping: ProgressView()
                }
            }
            Section("People") {
                ForEach(playground.people) { Text($0.name) }
            }
            if let problem { Label(problem.text(.preferred()), systemImage: "exclamationmark.triangle") }
            Text("Development preview. Circles and chats have no window yet.").foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 480)
        .task {
            do { try await playground.start() } catch { problem = .explaining(error) }
        }
    }
}
