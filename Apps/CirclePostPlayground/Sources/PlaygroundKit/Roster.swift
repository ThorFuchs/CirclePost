/// The people of the playground: two to eight, as many as a Circle can hold.
/// A name is a label on this computer. The server never receives it.
public struct Roster: Sendable, Equatable {
    public static let sizes = 2...8
    public static let defaultNames = ["Peter", "Paul", "Mary", "Anna", "Ben", "Emma", "Finn", "Greta"]

    public private(set) var names: [String]

    /// The first `count` default names; a count outside `sizes` is clamped.
    public init(count: Int) {
        names = Array(Self.defaultNames.prefix(min(max(count, Self.sizes.lowerBound), Self.sizes.upperBound)))
    }
}
