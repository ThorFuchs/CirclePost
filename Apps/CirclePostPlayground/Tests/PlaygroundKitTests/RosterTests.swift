import Testing
@testable import PlaygroundKit

@Suite struct RosterTests {
    @Test(arguments: [(0, 2), (2, 2), (5, 5), (8, 8), (9, 8)])
    func countStaysWithinACircle(asked: Int, given: Int) {
        #expect(Roster.clamp(asked) == given)
    }

    @Test func thereIsAPresetNameForEverybody() {
        #expect(Set(Roster.defaultNames).count == Roster.sizes.upperBound)
        #expect(Roster.freeName(preferred: 1, taken: ["paul"]) == "Peter")
    }

    @Test func aNameIsADisplayLabel() throws {
        #expect(try Roster.checked("  Zoë ") == "Zoë")
        for bad in ["", "  ", "a\u{7}b", String(repeating: "ä", count: 65)] {
            #expect(throws: PlaygroundError.invalidName) { try Roster.checked(bad) }
        }
    }

    @Test func theFirstSupportedLanguageWins() {
        #expect(Language.preferred(["fr-FR", "de-DE", "en"]) == .german)
        #expect(Language.preferred(["fr-FR"]) == .english)
    }
}
