import AppKit
import PlaygroundKit
import SwiftUI

extension EnvironmentValues {
    @Entry var language = Language.english
}

/// The colours of `frame/palette.json` in this repository.
extension Color {
    static let ink = Color(light: 0x291A22, dark: 0xF7EAF0)
    static let muted = Color(light: 0x6A5561, dark: 0xC9B3BE)
    static let accent = Color(light: 0x9E1B5B, dark: 0xFFA9CC)
    static let accentSoft = Color(light: 0xF8E3ED, dark: 0x44232F)
    static let wash = Color(light: 0xFDF8FA, dark: 0x1F161B)
    static let surface = Color(light: 0xFFFFFF, dark: 0x2A1E25)
    static let line = Color(light: 0xECD5E0, dark: 0x4D3642)
    static let bubble = Color(light: 0xFAF0F5, dark: 0x181115)
    static let fail = Color(light: 0xA63A12, dark: 0xFFA585)
    static let good = Color(light: 0x1F6F4A, dark: 0x8FD6B0)
    /// Text on `accent` or on the colour of a person.
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x1F161B)

    /// One colour per person. Each has a contrast of at least 5 to 1 on
    /// `surface` and `bubble`. The name always stands next to it.
    private static let people = [
        Color(light: 0x9E1B5B, dark: 0xFFA9CC), Color(light: 0x256C8C, dark: 0x8CCBE8),
        Color(light: 0x684A9C, dark: 0xC9B2F5), Color(light: 0x1F6F4A, dark: 0x8FD6B0),
        Color(light: 0x9A5312, dark: 0xF2BD85), Color(light: 0x4A5A9E, dark: 0xAEBCF7),
        Color(light: 0x7A6200, dark: 0xE0C766), Color(light: 0x8A3A3A, dark: 0xF5AAA4),
    ]

    static func person(_ person: Person) -> Color { people[person.id % people.count] }

    private init(light: Int, dark: Int) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        })
    }
}

/// The first letter of a name in the colour of the person.
struct Avatar: View {
    let person: Person

    var body: some View {
        Text(person.name.prefix(1).uppercased())
            .font(.callout.weight(.semibold))
            .foregroundStyle(Color.onAccent)
            .frame(width: 26, height: 26)
            .background(Color.person(person), in: Circle())
            .accessibilityHidden(true)
    }
}

/// An error in plain words, where it happened.
struct Problem: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(Color.fail)
            // A list would cut it after one line.
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

/// The colour of a text in a list or table. On the strong background of a
/// chosen row with the keyboard focus, only white can be read.
private struct RowColor: ViewModifier {
    let color: Color
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View { content.foregroundStyle(prominence == .increased ? Color.white : color) }
}

extension View {
    func inRow(_ color: Color = .ink) -> some View { modifier(RowColor(color: color)) }

    func card() -> some View {
        background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.line))
    }
}
