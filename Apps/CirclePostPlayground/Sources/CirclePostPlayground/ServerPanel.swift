import PlaygroundKit
import SwiftUI

/// What the server sees, alone or with the names of the app.
struct ServerPanel: View {
    @Bindable var desk: Desk
    var focus: FocusState<Desk.Focus?>.Binding
    @Environment(\.language) private var language

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Server").font(.title3.weight(.semibold))
                Spacer()
                Picker(language("Show", de: "Zeige"), selection: $desk.showsNames) {
                    Text(language("Server only", de: "Nur Server")).tag(false)
                    Text(language("With names", de: "Mit Namen")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            counters
            log
            ScrollView { detail }.frame(minHeight: 150, idealHeight: 230, maxHeight: 260)
        }
        .padding(14)
    }

    private var counters: some View {
        let counters = desk.playground.counters
        return HStack(spacing: 10) {
            counter("\(counters.circles)", "Circles")
            counter("\(counters.requests)", language("requests", de: "Anfragen"))
            counter("\(counters.stored)", language("stored", de: "gespeichert"))
            counter(counters.bytes.formatted(.byteCount(style: .binary, spellsOutZero: false).locale(language.locale)), language("encrypted", de: "verschlüsselt"))
        }
    }

    private func counter(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(Color.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .card()
        .accessibilityElement(children: .combine)
    }

    private var log: some View {
        let all = desk.playground.log
        let routine = all.count(where: \.isRoutine)
        let followed = desk.followedLine
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(language("Show fetches (\(routine))", de: "Abholen zeigen (\(routine))"), isOn: $desk.showsRoutine)
                .toggleStyle(.checkbox)
                .font(.callout)
                .help(language("Lines in which somebody only asked for new messages", de: "Zeilen, in denen jemand nur nach neuen Nachrichten gefragt hat"))
            table(desk.showsRoutine ? all : all.filter { !$0.isRoutine }, followed: followed)
        }
    }

    private func table(_ lines: [LogLine], followed: LogLine?) -> some View {
        ScrollViewReader { place in
            // A table starts with the ideal widths even where they do not fit, so
            // these are the smallest ones. It widens its columns by itself, but not
            // the members, so that more of a long Circle name fits.
            Table(lines, selection: Binding(
                get: { followed?.id },
                set: { desk.followed = $0.map(Desk.Followed.line) })) {
                TableColumn(language("Time", de: "Zeit")) { line in
                    // After a jump of the clock the time of day alone says too little.
                    let style = Date.FormatStyle(locale: language.locale)
                    Text(line.time.formatted(Calendar.current.isDateInToday(line.time)
                        ? style.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits)
                        : style.day().month(.abbreviated))).monospacedDigit().lineLimit(1).inRow()
                }
                .width(62)
                TableColumn("Circle") { IDCell(id: $0.circle.id, name: desk.showsNames ? $0.circle.known?.name : nil) }
                    .width(min: 80, ideal: 80)
                TableColumn(language("Member", de: "Mitglied")) { line in
                    IDCell(id: line.person.id, name: desk.showsNames ? line.person.known?.name : nil)
                }
                .width(min: 80, ideal: 80, max: 84)
                TableColumn(language("Request", de: "Anfrage")) { Text($0.operation.text(language)).inRow().help($0.operation.text(language)) }
                    .width(min: 66, ideal: 66)
                TableColumn("Status") { line in
                    Text("\(line.status)").fontWeight(.semibold)
                        .inRow(line.isTooEarly ? .muted : line.isRefused ? .fail : .good)
                        .help(line.explanation.text(language))
                }
                .width(46)
                TableColumn(language("No.", de: "Nr.")) { Text($0.sequence.map(String.init) ?? "").inRow() }
                    .width(30)
            }
            .focused(focus, equals: .log)
            .frame(minHeight: 160)
            .accessibilityLabel(language("Server log", de: "Serverprotokoll"))
            // The line of a followed message may be far down.
            .onChange(of: followed?.id) { _, id in if let id { place.scrollTo(id) } }
        }
    }

    @ViewBuilder private var detail: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let line = desk.followedLine {
                LineDetail(line: line, trace: desk.playground.trace(line), showsNames: desk.showsNames)
            } else if desk.followed != nil {
                Text(language("This line is not in the log, or not yet.", de: "Diese Zeile steht nicht oder noch nicht im Protokoll."))
                    .foregroundStyle(Color.muted)
            } else {
                Text(language("Choose a line or a message to follow it.", de: "Wähle eine Zeile oder eine Nachricht, um ihr zu folgen."))
                    .foregroundStyle(Color.muted)
            }
            Fact(title: desk.showsNames ? language("Names come from the people in this app", de: "Die Namen kommen von den Personen in dieser App")
                                        : language("This is all the server knows", de: "Mehr weiß der Server nicht")) {
                Text(language(
                    "The server sees which requests belong to one Circle, with IDs, times and sizes. It learns neither names nor text. One person has another ID in every Circle, but network addresses and times could still link them.",
                    de: "Der Server sieht, welche Anfragen zu einem Circle gehören, mit IDs, Zeiten und Größen. Er erfährt weder Namen noch Text. Eine Person hat in jedem Circle eine andere ID, aber Netzwerkadressen und Zeiten könnten sie trotzdem verbinden."))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The start of an ID, after the name if one is known and shown.
private struct IDCell: View {
    let id: String?
    let name: String?
    @Environment(\.language) private var language

    var body: some View {
        if let id {
            // A long name goes before the ID. The chosen line shows both below.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    if let name { Text(name).fontWeight(.semibold).inRow() }
                    Text(id.prefix(4) + "…").font(.callout.monospaced()).inRow(name == nil ? .ink : .muted)
                }
                .fixedSize()
                Text(name ?? String(id.prefix(4))).fontWeight(.semibold).lineLimit(1).inRow()
            }
            .help(name.map { "\($0), \(id)" } ?? id)
        } else {
            Text(language("unknown", de: "unbekannt")).inRow(.muted)
        }
    }
}

private struct LineDetail: View {
    let line: LogLine
    let trace: MessageTrace?
    let showsNames: Bool
    @Environment(\.language) private var language

    var body: some View {
        Fact(title: line.operation.text(language) + ", \(line.status)" + (line.code.map { ", \($0)" } ?? "")) {
            VStack(alignment: .leading, spacing: 6) {
                Text(line.explanation.text(language))
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 2) {
                    GridRow {
                        Text(language("Time", de: "Zeit")).foregroundStyle(Color.muted)
                        Text(line.time.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().second().locale(language.locale)))
                    }
                    row("Circle", line.circle.id)
                    row(language("Member", de: "Mitglied"), line.person.id)
                }
            }
        }
        if let trace {
            if showsNames {
                Fact(title: language("\(trace.sender.name) writes", de: "\(trace.sender.name) schreibt")) { Text(trace.text) }
            }
            Fact(title: language("The server receives \(trace.bytes.count) bytes", de: "Der Server erhält \(trace.bytes.count) Bytes")) {
                Text(trace.bytes.hex).font(.callout.monospaced()).foregroundStyle(Color.muted)
            }
        }
    }

    private func row(_ label: String, _ id: String?) -> some View {
        GridRow {
            Text(label).foregroundStyle(Color.muted)
            Text(id ?? language("unknown", de: "unbekannt")).font(.callout.monospaced())
        }
    }
}

private struct Fact<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout.weight(.semibold)).foregroundStyle(Color.muted)
            content.textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
