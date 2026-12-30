import XCTest
@testable import TinyASRStudio

final class LiveAudioRouterTests: XCTestCase {
    private final class Recognizer: @unchecked Sendable {
        var heard: [[Float]] = []
    }

    func testLanguageSwitchLosesAndRepeatsNoChunk() {
        let first = Recognizer()
        let second = Recognizer()
        let router = LiveAudioRouter(session: first, keepsAudio: true)
        router.receive([1]) { $0.heard.append([1]) }

        let replay = router.handOff(to: second, after: 0)
        XCTAssertEqual(replay, [[1]])
        second.heard += replay
        // Arrives while the replay runs: the first recognizer still gets it, and the switch has to catch up.
        router.receive([2]) { $0.heard.append([2]) }

        let rest = router.handOff(to: second, after: 1)
        XCTAssertEqual(rest, [[2]])
        second.heard += rest
        XCTAssertTrue(router.handOff(to: second, after: 2).isEmpty)
        XCTAssertTrue(router.session === second)
        router.receive([3]) { $0.heard.append([3]) }
        router.drain()

        XCTAssertEqual(first.heard, [[1], [2]])
        XCTAssertEqual(second.heard, [[1], [2], [3]])
    }

    func testAudioIsReleasedOnceItIsNoLongerNeeded() {
        let router = LiveAudioRouter(session: Recognizer(), keepsAudio: true)
        router.receive([1]) { _ in }
        router.stopKeepingAudio()
        router.receive([2]) { _ in }

        XCTAssertTrue(router.keptChunks.isEmpty)
    }
}
