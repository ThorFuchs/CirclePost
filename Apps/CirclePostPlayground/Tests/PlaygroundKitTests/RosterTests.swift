import PlaygroundKit
import Testing

@Suite struct RosterTests {
    @Test(arguments: [(0, 2), (2, 2), (5, 5), (8, 8), (9, 8)])
    func countStaysWithinACircle(asked: Int, given: Int) {
        #expect(Roster(count: asked).names.count == given)
    }

    @Test func namesAreDistinct() {
        #expect(Set(Roster(count: 8).names).count == 8)
    }
}
