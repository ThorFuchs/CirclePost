import Foundation

/// The names of the playground and the size of a Circle: two to eight people.
/// A name is a label on this computer. The server never receives it.
public enum Roster {
    public static let sizes = 2...8
    public static let defaultNames = ["Peter", "Paul", "Mary", "Anna", "Ben", "Emma", "Finn", "Greta"]
    /// The limit of the protocol for a display label.
    public static let maxNameBytes = 128

    static func clamp(_ count: Int) -> Int { min(max(count, sizes.lowerBound), sizes.upperBound) }

    /// `name` without surrounding spaces, if it can be a display label.
    static func checked(_ name: String) throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasControls = name.unicodeScalars.contains { $0.value < 0x20 || (0x7F...0x9F).contains($0.value) }
        guard !name.isEmpty, name.utf8.count <= maxNameBytes, !hasControls else { throw PlaygroundError.invalidName }
        return name
    }

    /// The preset name of the person at `index`, or the first one that nobody
    /// has. There are as many names as people, so one is always free.
    static func freeName(preferred index: Int, taken: [String]) -> String {
        let taken = Set(taken.map { $0.lowercased() })
        return ([defaultNames[index]] + defaultNames).first { !taken.contains($0.lowercased()) } ?? defaultNames[index]
    }
}
