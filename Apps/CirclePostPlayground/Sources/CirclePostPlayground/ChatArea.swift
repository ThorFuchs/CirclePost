import PlaygroundKit
import SwiftUI

/// The chat windows of the chosen Circle.
struct ChatArea: View {
    @Bindable var desk: Desk
    var focus: FocusState<Desk.Focus?>.Binding
    @Environment(\.language) private var language

    var body: some View {
        if let circle = desk.circle {
            switch circle.stage {
            case .inviting:
                progress(language("The invitations go from hand to hand. The server knows nothing yet.",
                                  de: "Die Einladungen gehen von Hand zu Hand. Der Server weiß noch nichts."))
            case .activating:
                progress(language("Everybody confirms the Circle at the server.", de: "Alle bestätigen den Circle beim Server."))
            case let .interrupted(problem):
                VStack(spacing: 14) {
                    Problem(text: problem.text(language))
                    Button(language("Try Again", de: "Erneut versuchen")) { desk.resume(circle) }
                }
                .padding(24)
                .frame(maxWidth: 420, maxHeight: .infinity)
            case .active:
                switch desk.layout {
                case .grid: grid(circle)
                case .tabs: tabs(circle)
                }
            }
        } else {
            ContentUnavailableView {
                Label(language("No Circle yet", de: "Noch kein Circle"), systemImage: "circle.hexagongrid")
            } description: {
                Text(language("A Circle is a closed chat of two to eight people.", de: "Ein Circle ist ein geschlossener Chat für zwei bis acht Personen."))
            } actions: {
                Button(language("New Circle", de: "Neuer Circle")) { desk.isChoosingMembers = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(desk.playground.people.isEmpty)
            }
        }
    }

    private func progress(_ text: String) -> some View {
        VStack(spacing: 14) {
            ProgressView()
            Text(text).foregroundStyle(Color.muted).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func grid(_ circle: PlaygroundCircle) -> some View {
        GeometryReader { area in
            let gap: CGFloat = 14
            // 250 points per chat, so that two fit next to each other at the default size.
            let columns = min(circle.chats.count, max(1, Int((area.size.width - gap) / (250 + gap))), circle.chats.count > 4 ? 4 : 2)
            let rows = (circle.chats.count + columns - 1) / columns
            let height = max(250, (area.size.height - gap * CGFloat(rows + 1)) / CGFloat(rows))
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns), spacing: gap) {
                    ForEach(circle.chats) { ChatWindow(desk: desk, circle: circle, chat: $0, focus: focus).frame(height: height) }
                }
                .padding(gap)
            }
        }
    }

    private func tabs(_ circle: PlaygroundCircle) -> some View {
        let front = circle.chats.first { $0.person.id == desk.personID } ?? circle.chats[0]
        return VStack(spacing: 14) {
            Picker(language("Person", de: "Person"), selection: Binding(get: { front.person.id }, set: { desk.personID = $0 })) {
                ForEach(circle.members) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            ChatWindow(desk: desk, circle: circle, chat: front, focus: focus).id(front.id)
        }
        .padding(14)
    }
}

/// What one person sees and writes.
struct ChatWindow: View {
    let desk: Desk
    let circle: PlaygroundCircle
    let chat: PersonChat
    var focus: FocusState<Desk.Focus?>.Binding
    @Environment(\.language) private var language

    private var person: Person { chat.person }
    private var draftKey: Desk.DraftKey { .init(circleID: chat.circleID, personID: person.id) }
    private var draft: String { desk.drafts[draftKey] ?? "" }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            messages
            composer
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language("Chat of \(person.name)", de: "Chat von \(person.name)"))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Avatar(person: person)
            Text(person.name).font(.headline).lineLimit(1)
            Spacer()
            Toggle(isOn: desk.online(person)) {
                Text(person.isOnline ? "Online" : "Offline")
                    .font(.callout)
                    .foregroundStyle(person.isOnline ? Color.muted : Color.fail)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var messages: some View {
        ScrollViewReader { place in
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(chat.lines) { line in
                        Bubble(line: line, sender: line.sender.flatMap(circle.person(memberID:)), isFollowed: isFollowed(line)) {
                            if let sequence = line.sequence { desk.followed = .message(circleID: chat.circleID, sequence: sequence) }
                        } sendAgain: {
                            desk.sendAgain(line, as: person, in: circle)
                        }
                    }
                }
                .padding(12)
                .id("messages")
            }
            .defaultScrollAnchor(.bottom)
            .defaultScrollAnchor(.top, for: .alignment)
            // The anchor alone stays at the top when the messages outgrow the window.
            .onChange(of: chat.lines.last) { place.scrollTo("messages", anchor: .bottom) }
        }
        .frame(maxHeight: .infinity)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let notice = chat.notice {
                Text(notice.text(language)).font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            } else if let problem = chat.problem {
                Problem(text: problem.text(language))
            }
            HStack {
                TextField(language("Message as \(person.name)", de: "Nachricht als \(person.name)"), text: Binding(get: { draft }, set: { desk.drafts[draftKey] = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .focused(focus, equals: .chat(person.id))
                    .onSubmit(send)
                Button(language("Send", de: "Senden"), systemImage: "arrow.up.circle.fill", action: send)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .font(.title2)
                    .foregroundStyle(draft.isEmpty || !chat.canWrite ? Color.muted.opacity(0.5) : Color.accent)
                    .disabled(draft.isEmpty)
            }
            .disabled(!chat.canWrite)
        }
        .padding(12)
    }

    private func send() {
        guard !draft.isEmpty else { return }
        desk.send(draft, as: person, in: circle)
        desk.drafts[draftKey] = nil
    }

    private func isFollowed(_ line: ChatLine) -> Bool {
        guard let followed = desk.followedLine, let sequence = line.sequence else { return false }
        return followed.sequence == sequence && followed.circle.known === circle
    }
}

private struct Bubble: View {
    let line: ChatLine
    let sender: Person?
    let isFollowed: Bool
    let follow: () -> Void
    let sendAgain: () -> Void
    @Environment(\.language) private var language

    var body: some View {
        VStack(alignment: line.isOwn ? .trailing : .leading, spacing: 3) {
            Button(action: follow) {
                VStack(alignment: .leading, spacing: 2) {
                    if !line.isOwn, let sender {
                        Text(sender.name).font(.callout.weight(.semibold)).foregroundStyle(Color.person(sender))
                    }
                    Text(line.text).multilineTextAlignment(.leading).foregroundStyle(isFilled ? Color.onAccent : Color.ink)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(isFilled ? Color.accent : line.isOwn ? Color.clear : Color.bubble, in: shape)
                .overlay { if line.isOwn && !isFilled { shape.strokeBorder(Color.accent, style: StrokeStyle(dash: [4, 3])) } }
                .overlay { if isFollowed { shape.inset(by: -3).strokeBorder(Color.accent, lineWidth: 2) } }
            }
            .buttonStyle(.plain)
            .help(line.sequence == nil ? "" : language("Show in the server log", de: "Im Serverprotokoll zeigen"))
            if line.isOwn { state }
        }
        .frame(maxWidth: .infinity, alignment: line.isOwn ? .trailing : .leading)
        .padding(line.isOwn ? .leading : .trailing, 32)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12) }
    private var isFilled: Bool { line.isOwn && line.state == .stored }

    private var state: some View {
        HStack(spacing: 6) {
            Text(line.state.phrase.text(language)).foregroundStyle(line.canBeSentAgain ? Color.fail : Color.muted)
            if line.canBeSentAgain {
                Button(language("Send Again", de: "Erneut senden"), action: sendAgain).buttonStyle(.link).foregroundStyle(Color.accent)
            }
        }
        .font(.caption)
    }
}
