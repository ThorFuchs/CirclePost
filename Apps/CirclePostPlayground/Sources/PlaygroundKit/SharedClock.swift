import Foundation
import Synchronization

/// The clock of all people. It runs with the clock of the computer plus the
/// same offset as the server's, and goes forward only.
final class SharedClock: Sendable {
    private let offset = Mutex<Int64>(0)

    var now: Int64 { Int64(Date().timeIntervalSince1970) + offset.withLock { $0 } }

    func set(offset new: Int64) { offset.withLock { $0 = max($0, new) } }
}
