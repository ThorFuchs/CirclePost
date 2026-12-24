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

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(language("New Circle…", de: "Neuer Circle …")) { desk.isChoosingMembers = true }
                .keyboardShortcut("n")
                .disabled(playground.people.isEmpty)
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
        }
        CommandMenu(language("Scenario", de: "Szenario")) {
            ForEach(Scenario.allCases) { scenario in
                Button(scenario.title.text(language)) { desk.begin(scenario) }
            }
            .disabled(playground.people.isEmpty || desk.isPreparingScenario || desk.scenario?.isBusy == true)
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
}
