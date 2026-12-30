import Foundation

/// Feeds captured chunks, in order, to the current recognizer of one recording and keeps
/// the audio so a language switch can replay it without losing what arrives meanwhile.
final class LiveAudioRouter<Session: AnyObject>: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.tinyasr.studio.coordinator", qos: .userInteractive)
    // Guards the three fields below, so callers on the main thread never wait for recognition.
    private let lock = NSLock()
    private var current: Session
    private var chunks: [[Float]] = []
    private var keepsAudio: Bool

    init(session: Session, keepsAudio: Bool) {
        self.current = session
        self.keepsAudio = keepsAudio
    }

    var session: Session {
        lock.withLock { current }
    }

    var keptChunks: [[Float]] {
        lock.withLock { chunks }
    }

    func receive(_ chunk: [Float], push: @escaping (Session) -> Void) {
        let target = lock.withLock {
            if keepsAudio { chunks.append(chunk) }
            return current
        }
        queue.async { push(target) }
    }

    /// Returns the kept chunks past `replayed`. When there are none, later chunks go to `next`.
    func handOff(to next: Session, after replayed: Int) -> [[Float]] {
        lock.withLock {
            let pending = Array(chunks.dropFirst(replayed))
            if pending.isEmpty { current = next }
            return pending
        }
    }

    func stopKeepingAudio() {
        lock.withLock {
            keepsAudio = false
            chunks = []
        }
    }

    /// Blocks until every chunk received so far has been pushed.
    func drain() {
        queue.sync {}
    }
}
