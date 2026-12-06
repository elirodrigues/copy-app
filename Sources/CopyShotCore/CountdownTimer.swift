import Foundation

/// Contagem regressiva que pausa durante a interação e recomeça do zero depois dela.
@MainActor
public final class CountdownTimer {
    private let duration: TimeInterval
    private let onExpire: () -> Void
    private var timer: Timer?

    public init(duration: TimeInterval, onExpire: @escaping () -> Void) {
        self.duration = duration
        self.onExpire = onExpire
    }

    public var isRunning: Bool { timer != nil }

    public func restart() {
        cancel()
        let newTimer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.timer = nil
                self?.onExpire()
            }
        }
        // `.common`: continua contando com um menu aberto.
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    public func cancel() {
        timer?.invalidate()
        timer = nil
    }
}
