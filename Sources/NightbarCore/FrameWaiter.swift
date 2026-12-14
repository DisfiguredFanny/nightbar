import AppKit

/// Waits for a screen to show new frames, counted by a display link that follows the screen's
/// refresh, whatever its rate.
@MainActor
final class FrameWaiter: NSObject {
    private var remainingFrames: Int
    private var continuation: CheckedContinuation<Void, Never>?
    private var displayLink: CADisplayLink?
    private var timeoutTimer: Timer?

    private init(frames: Int) {
        remainingFrames = frames
        super.init()
    }

    /// Returns once `screen` has shown `frames` new frames, or after `timeout` seconds at most, as
    /// a screen that stops refreshing, such as one being disconnected, shows none.
    static func wait(frames: Int, on screen: NSScreen, timeout: TimeInterval) async {
        let waiter = FrameWaiter(frames: frames)
        await withCheckedContinuation { continuation in
            waiter.start(on: screen, timeout: timeout, continuation: continuation)
        }
    }

    private func start(on screen: NSScreen, timeout: TimeInterval, continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
        let displayLink = screen.displayLink(target: self, selector: #selector(frameDidShow))
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
        let timeoutTimer = Timer(timeInterval: timeout, repeats: false) { [weak self] _ in
            // A timer on the main run loop fires on the main thread.
            MainActor.assumeIsolated { self?.finish() }
        }
        RunLoop.main.add(timeoutTimer, forMode: .common)
        self.timeoutTimer = timeoutTimer
    }

    /// The display link calls it on the main run loop for each frame the screen shows.
    @objc private func frameDidShow(_: CADisplayLink) {
        remainingFrames -= 1
        if remainingFrames <= 0 {
            finish()
        }
    }

    /// Stops counting and lets the waiting task go on. The display link holds the waiter until
    /// then.
    private func finish() {
        displayLink?.invalidate()
        displayLink = nil
        timeoutTimer?.invalidate()
        timeoutTimer = nil
        continuation?.resume()
        continuation = nil
    }
}
