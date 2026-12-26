import AppKit
import PlaygroundKit
import SwiftUI

@main
struct PlaygroundApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("language") private var language = Language.preferred()

    var body: some Scene {
        Window("CirclePost Playground", id: "main") {
            ContentView(desk: delegate.desk)
                .environment(\.language, language)
                .tint(.accent)
        }
        .defaultSize(width: 1360, height: 820)
        .commands { PlaygroundCommands(desk: delegate.desk, language: $language) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let desk = Desk()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `swift run` starts a bare program without an app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Stops the server and deletes the data first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            do { try await desk.stop() } catch {
                let language = Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .preferred()
                let alert = NSAlert()
                alert.messageText = language("The data could not be deleted.", de: "Die Daten konnten nicht gelöscht werden.")
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

/// Everything the window can do is in the menu bar too, for the keyboard.
struct PlaygroundCommands: Commands {
    @Bindable var desk: Desk
    @Binding var language: Language

    private var playground: Playground { desk.playground }
    /// Who can still write in the chosen Circle.
    private var writers: [PersonChat] { (desk.circle?.chats ?? []).filter(\.canWrite) }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(language("About CirclePost Playground", de: "Über CirclePost Playground"), action: showAbout)
        }
        CommandGroup(replacing: .help) {
            if let page = URL(string: "https://thorfuchs.github.io/CirclePost/playground/") {
                Link(language("Playground on the Web", de: "Playground im Web"), destination: page)
            }
            // `swift run` starts a program without these files.
            if let notices = Bundle.main.url(forResource: "THIRD-PARTY-NOTICES", withExtension: "txt") {
                Button(language("Licences", de: "Lizenzen")) { NSWorkspace.shared.open(notices) }
            }
        }
        CommandGroup(replacing: .newItem) {
            Button(language("New Circle…", de: "Neuer Circle …")) { desk.isChoosingMembers = true }
                .keyboardShortcut("n")
                .disabled(playground.people.isEmpty)
            Divider()
            Button(language("Restart Server", de: "Server neu starten")) { desk.restartServer() }
                .disabled(!playground.server.phase.isRunning)
            Button(language("Start Over…", de: "Von vorn beginnen …")) { desk.asksToStartOver = true }
                .disabled(!desk.canStartOver)
        }
        CommandGroup(before: .toolbar) {
            Picker(language("Chat Windows", de: "Chatfenster"), selection: $desk.layout) {
                Text(language("Grid", de: "Raster")).tag(Desk.Layout.grid).keyboardShortcut("g", modifiers: [.command, .shift])
                Text(language("Tabs", de: "Tabs")).tag(Desk.Layout.tabs).keyboardShortcut("t", modifiers: [.command, .shift])
            }
            .pickerStyle(.inline)
            Picker(language("Server Log", de: "Serverprotokoll"), selection: $desk.showsNames) {
                Text(language("Server Only", de: "Nur Server")).tag(false).keyboardShortcut("s", modifiers: [.command, .shift])
                Text(language("With Names", de: "Mit Namen")).tag(true).keyboardShortcut("a", modifiers: [.command, .shift])
            }
            .pickerStyle(.inline)
            Toggle(language("Show Fetches", de: "Abholen zeigen"), isOn: $desk.showsRoutine)
            Button(language("Go to Server Log", de: "Zum Serverprotokoll")) { desk.focus = .log }
                .keyboardShortcut("l")
            Picker(language("Language", de: "Sprache"), selection: $language) {
                Text("English").tag(Language.english)
                Text("Deutsch").tag(Language.german)
            }
            Divider()
        }
        CommandMenu(language("Circle", de: "Circle")) {
            ForEach(playground.circles) { circle in
                Toggle(circle.name, isOn: Binding(get: { desk.circleID == circle.id }, set: { if $0 { desk.circleID = circle.id } }))
            }
            Divider()
            Button(language("Next Circle", de: "Nächster Circle")) { desk.selectNextCircle() }
                .keyboardShortcut("]")
                .disabled(playground.circles.count < 2)
            Divider()
            Menu(language("New Key for", de: "Neuer Schlüssel für")) {
                ForEach(writers) { chat in
                    Button(chat.person.name) { if let circle = desk.circle { desk.changeKey(of: chat.person, in: circle) } }
                }
            }
            .disabled(writers.isEmpty)
            Menu(language("Leave as", de: "Verlassen als")) {
                ForEach(writers) { chat in
                    Button(language("\(chat.person.name)…", de: "\(chat.person.name) …")) {
                        if let circle = desk.circle { desk.leaving = .init(person: chat.person, circle: circle) }
                    }
                }
            }
            .disabled(writers.isEmpty)
        }
        CommandMenu(language("Scenario", de: "Szenario")) {
            ForEach(Scenario.Group.allCases) { group in
                Section(group.title.text(language)) {
                    ForEach(group.scenarios) { scenario in
                        Button(scenario.title.text(language)) { desk.begin(scenario) }
                    }
                }
            }
            .disabled(playground.people.isEmpty || !desk.canStartOver)
            Divider()
            Button(language("Next Step", de: "Nächster Schritt")) { desk.nextStep() }
                .keyboardShortcut(.return)
                .disabled(desk.scenario.map { $0.isBusy || $0.isFinished } ?? true)
            Button(language("End Scenario", de: "Szenario beenden")) { desk.endScenario() }
                .keyboardShortcut(".", modifiers: [.command, .shift])
                .disabled(desk.scenario.map(\.isBusy) ?? true)
        }
        CommandMenu(language("People", de: "Personen")) {
            // The number keys go to the chat windows of the chosen Circle.
            ForEach(Array((desk.circle?.members ?? []).enumerated()), id: \.element.id) { index, person in
                Button(language("Write as \(person.name)", de: "Als \(person.name) schreiben")) { desk.write(as: person) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
            Divider()
            ForEach(playground.people) { person in
                Toggle(language("\(person.name) Is Online", de: "\(person.name) ist online"), isOn: desk.online(person))
            }
            Divider()
            Button(language("Add Person", de: "Person hinzufügen")) { desk.setPeople(playground.people.count + 1) }
                .disabled(playground.people.isEmpty || playground.people.count >= Roster.sizes.upperBound)
            Button(language("Remove Last Person", de: "Letzte Person entfernen")) { desk.setPeople(playground.people.count - 1) }
                .disabled(playground.people.count <= Roster.sizes.lowerBound)
        }
    }

    private func showAbout() {
        let commit = Bundle.main.object(forInfoDictionaryKey: "CirclePostCommit") as? String
        let note = language("Development preview. For local use, without any claim of conformance or security.",
                            de: "Entwicklungsvorschau. Für lokale Nutzung, ohne Aussage zu Konformität oder Sicherheit.")
        let credits = NSAttributedString(string: note + (commit.map { "\n\nCommit \($0)" } ?? ""), attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor,
        ])
        NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApplication.shared.activate()
    }
}
