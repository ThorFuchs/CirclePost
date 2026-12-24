import PlaygroundKit
import SwiftUI

struct ContentView: View {
    @Bindable var desk: Desk
    @Environment(\.language) private var language
    @FocusState private var focus: Desk.Focus?

    var body: some View {
        // The footer stands below the split view: as a safe area inset it would
        // cover the lower edge of both panes.
        VStack(spacing: 0) {
            NavigationSplitView {
                Sidebar(desk: desk).navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
            } detail: {
                HSplitView {
                    VStack(spacing: 0) {
                        if let scenario = desk.scenario { ScenarioBar(desk: desk, run: scenario) }
                        ChatArea(desk: desk, focus: $focus)
                    }
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                    ServerPanel(desk: desk, focus: $focus).frame(minWidth: 500, idealWidth: 520, maxWidth: 760, maxHeight: .infinity)
                }
                .background(Color.wash)
            }
            footer
        }
        .foregroundStyle(Color.ink)
        .toolbar { toolbar }
        .sheet(isPresented: $desk.isChoosingMembers) { NewCircleSheet(desk: desk) }
        .alert(language("That did not work", de: "Das hat nicht geklappt"),
               isPresented: Binding(get: { desk.alert != nil }, set: { if !$0 { desk.alert = nil } })) {
            Button("OK") { desk.alert = nil }
        } message: {
            Text(desk.alert?.text(language) ?? "")
        }
        .frame(minWidth: 1120, minHeight: 600)
        .task { await desk.start() }
        .onChange(of: language, initial: true) { desk.use(language) }
        .onChange(of: desk.focus) { _, wanted in
            guard let wanted else { return }
            focus = wanted
            desk.focus = nil
        }
        .onChange(of: desk.playground.circles.map(\.id)) { before, after in
            // A new Circle comes to the front; one that failed goes away.
            if after.count > before.count || !after.contains(where: { $0 == desk.circleID }) { desk.circleID = after.last }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem {
            Picker(language("Chat windows", de: "Chatfenster"), selection: $desk.layout) {
                Text(language("Grid", de: "Raster")).tag(Desk.Layout.grid)
                Text(language("Tabs", de: "Tabs")).tag(Desk.Layout.tabs)
            }
            .pickerStyle(.segmented)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { desk.isChoosingMembers = true } label: {
                Label(language("New Circle", de: "Neuer Circle"), systemImage: "plus").labelStyle(.titleAndIcon)
            }
            .disabled(desk.playground.people.isEmpty)
        }
    }

    private var footer: some View {
        HStack {
            Text(serverState)
            Spacer()
            Text(language("Development preview. For local use, without any claim of conformance or security.",
                          de: "Entwicklungsvorschau. Für lokale Nutzung, ohne Aussage zu Konformität oder Sicherheit."))
        }
        .font(.caption)
        .foregroundStyle(Color.muted)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.wash)
        .overlay(alignment: .top) { Divider() }
    }

    private var serverState: String {
        switch desk.playground.server.phase {
        case let .running(session): language("Server runs locally, \(session.listen)", de: "Server läuft lokal, \(session.listen)")
        case .starting: language("Server starts …", de: "Server startet …")
        case .stopping, .stopped: language("Server stopped", de: "Server gestoppt")
        case .failed: language("Server did not start", de: "Server ist nicht gestartet")
        }
    }
}

struct Sidebar: View {
    @Bindable var desk: Desk
    @Environment(\.language) private var language

    private var playground: Playground { desk.playground }

    var body: some View {
        // A click on empty space keeps the chosen Circle.
        List(selection: Binding(get: { desk.circleID }, set: { if let id = $0 { desk.circleID = id } })) {
            Section("Circles") {
                if playground.circles.isEmpty {
                    Text(language("None yet", de: "Noch keine")).foregroundStyle(Color.muted)
                }
                ForEach(playground.circles) { circle in
                    CircleRow(desk: desk, circle: circle).tag(circle.id)
                }
            }
            Section {
                ForEach(playground.people) { PersonRow(desk: desk, person: $0).selectionDisabled() }
            } header: {
                HStack {
                    Text(language("People", de: "Personen"))
                    Spacer()
                    Stepper(value: Binding(get: { playground.people.count }, set: desk.setPeople), in: Roster.sizes) {
                        Text("\(playground.people.count)").monospacedDigit()
                    }
                    .accessibilityLabel(language("Number of people", de: "Anzahl der Personen"))
                    .disabled(playground.people.isEmpty)
                }
            }
            Section(language("Scenarios", de: "Szenarien")) {
                ForEach(Scenario.allCases) { scenario in
                    Button { desk.begin(scenario) } label: {
                        Text(scenario.title.text(language)).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fontWeight(desk.scenario?.scenario == scenario ? .semibold : nil)
                    .foregroundStyle(desk.scenario?.scenario == scenario ? Color.accent : Color.ink)
                }
                .disabled(playground.people.isEmpty || desk.isPreparingScenario || desk.scenario?.isBusy == true)
            }
        }
        .listStyle(.sidebar)
    }
}

private struct CircleRow: View {
    let desk: Desk
    let circle: PlaygroundCircle
    @Environment(\.language) private var language

    var body: some View {
        HStack {
            NameField(name: circle.name, label: language("Name of the Circle", de: "Name des Circles")) {
                try desk.playground.rename(circle, to: $0)
            }
            Spacer()
            switch circle.stage {
            case .inviting, .activating: ProgressView().controlSize(.small)
            case .interrupted: Image(systemName: "exclamationmark.triangle").inRow(.fail)
            case .active: Text("\(circle.members.count)").inRow(.muted).monospacedDigit()
            }
        }
        .help(circle.members.map(\.name).joined(separator: ", "))
    }
}

private struct PersonRow: View {
    let desk: Desk
    let person: Person
    @Environment(\.language) private var language

    var body: some View {
        let count = desk.playground.circles(of: person).count
        HStack {
            Avatar(person: person)
            NameField(name: person.name, label: language("Name of the person", de: "Name der Person")) {
                try desk.playground.rename(person, to: $0)
            }
            Spacer()
            Text(count == 1 ? "1 Circle" : "\(count) Circles").font(.callout).foregroundStyle(Color.muted)
        }
    }
}

/// A name that can be changed in place with a double click or from the
/// context menu. A refused name says why and stays open.
private struct NameField: View {
    let name: String
    let label: String
    let rename: (String) throws -> Void
    @Environment(\.language) private var language
    @State private var draft: String?
    @State private var problem: Phrase?
    @FocusState private var isFocused: Bool

    var body: some View {
        if let draft {
            VStack(alignment: .leading) {
                TextField(label, text: Binding(get: { draft }, set: { self.draft = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)
                    .onSubmit(save)
                    .onExitCommand { close() }
                    // Not in onAppear: the list still holds the focus of the double click.
                    .task {
                        try? await Task.sleep(for: .milliseconds(50))
                        isFocused = true
                    }
                if let problem { Problem(text: problem.text(language)) }
            }
        } else {
            Text(name)
                .lineLimit(1)
                .inRow()
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { draft = name }
                .contextMenu { Button(language("Rename", de: "Umbenennen")) { draft = name } }
                .accessibilityAction(named: Text(language("Rename", de: "Umbenennen"))) { draft = name }
        }
    }

    private func save() {
        do {
            try rename(draft ?? "")
            close()
        } catch {
            problem = .explaining(error)
            isFocused = true
        }
    }

    private func close() {
        draft = nil
        problem = nil
    }
}

struct NewCircleSheet: View {
    let desk: Desk
    @Environment(\.language) private var language
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var chosen: Set<Person.ID> = []

    private var people: [Person] { desk.playground.people }
    private var members: [Person] { people.filter { chosen.contains($0.id) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(language("New Circle", de: "Neuer Circle")).font(.title2.weight(.semibold))
            TextField(language("Name (optional)", de: "Name (freiwillig)"), text: $name)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                    Toggle(isOn: Binding(get: { chosen.contains(person.id) },
                                         set: { if $0 { chosen.insert(person.id) } else { chosen.remove(person.id) } })) {
                        HStack {
                            Avatar(person: person)
                            Text(person.name)
                            Spacer()
                            if !person.isOnline { Text("Offline").foregroundStyle(Color.fail) }
                            Text("⌘\(index + 1)").foregroundStyle(Color.muted)
                        }
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
            Text(language("The first person invites the others. The members of a Circle never change; other people need a new Circle. The name stays in this app.",
                          de: "Die erste Person lädt die anderen ein. Die Mitglieder eines Circles bleiben immer gleich, andere Personen brauchen einen neuen. Der Name bleibt in dieser App."))
                .font(.callout)
                .foregroundStyle(Color.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(language("Cancel", de: "Abbrechen")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(language("Form Circle", de: "Circle bilden")) {
                    desk.formCircle(name: name, members: members)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(members.count < Roster.sizes.lowerBound)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear { chosen = Set(people.filter(\.isOnline).map(\.id)) }
    }
}
