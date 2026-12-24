import AppKit
import CircleMonitorKit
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

/// The scaffold: it starts the real server and lists the people. Circles and
/// chats are not built yet (Docs/Plan.md).
struct StartView: View {
    // Any free port, so that Circle Monitor can run next to it.
    @State private var server = MonitorModel(settings: {
        var settings = MonitorSettings()
        settings.port = 0
        return settings
    }())
    @State private var count = 4

    var body: some View {
        Form {
            Section("Server") {
                switch server.phase {
                case .running(let session): LabeledContent("Listening on", value: session.listen)
                case .failed(let reason): Label(reason, systemImage: "exclamationmark.triangle")
                case .stopped: Text("Stopped")
                case .starting, .stopping: ProgressView()
                }
            }
            Section("People") {
                Stepper("\(count) people", value: $count, in: Roster.sizes)
                ForEach(Roster(count: count).names, id: \.self) { Text($0) }
            }
            Text("Development preview. Circles and chats are not built yet.").foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 480)
        .task { await server.start() }
    }
}
