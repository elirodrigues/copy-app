import Foundation

/// Observa uma pasta com `DispatchSource`. Sem eventos, não consome CPU:
/// só há temporizador enquanto um arquivo está sendo gravado ou a pasta está indisponível.
public final class FolderWatcher {
    public enum State: Equatable {
        case watching
        case unavailable(String)
    }

    private let directory: URL
    private let tracker: ScreenshotTracker
    private let queue = DispatchQueue(label: "copyshot.folder-watcher", qos: .userInitiated)
    private let onScreenshots: ([URL]) -> Void
    private let onState: (State) -> Void

    // Estado acessado apenas em `queue`.
    private var source: DispatchSourceFileSystemObject?
    private var tickScheduled = false
    private var stopped = false

    /// Os callbacks chegam na fila principal.
    public init(
        directory: URL,
        detector: ScreenshotDetector,
        onScreenshots: @escaping ([URL]) -> Void,
        onState: @escaping (State) -> Void
    ) {
        self.directory = directory
        self.tracker = ScreenshotTracker(directory: directory, detector: detector)
        self.onScreenshots = onScreenshots
        self.onState = onState
    }

    deinit { source?.cancel() }

    public func start() {
        queue.async { [weak self] in self?.attach() }
    }

    /// Não bloqueia: a fila pode estar parada esperando o usuário autorizar o acesso à pasta.
    public func stop() {
        queue.async {
            self.stopped = true
            self.detach()
        }
    }

    private func attach() {
        guard !stopped, source == nil else { return }

        let descriptor = open(directory.path, O_EVTONLY)
        guard descriptor >= 0 else {
            return retryLater(reason: String(cString: strerror(errno)))
        }

        let newSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .extend, .attrib, .link, .rename, .delete, .revoke],
            queue: queue
        )
        newSource.setCancelHandler { close(descriptor) }
        newSource.setEventHandler { [weak self] in
            guard let self, let current = self.source else { return }
            if !current.data.isDisjoint(with: [.rename, .delete, .revoke]) {
                self.detach()
                self.retryLater(reason: "a pasta foi movida ou removida")
            } else {
                self.scan()
            }
        }

        // Ativa antes do retrato inicial: nada que chegar no meio se perde.
        source = newSource
        newSource.resume()
        do {
            try tracker.prime()
        } catch {
            detach()
            return retryLater(reason: error.localizedDescription)
        }
        report(.watching)
    }

    private func detach() {
        source?.cancel()
        source = nil
    }

    private func retryLater(reason: String) {
        report(.unavailable(reason))
        queue.asyncAfter(deadline: .now() + 5) { [weak self] in self?.attach() }
    }

    private func scan() {
        guard !stopped, source != nil else { return }
        do {
            let found = try tracker.scan()
            if !found.isEmpty {
                DispatchQueue.main.async { [onScreenshots] in onScreenshots(found) }
            }
        } catch {
            detach()
            return retryLater(reason: error.localizedDescription)
        }
        if tracker.hasPending, !tickScheduled {
            tickScheduled = true
            queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.tickScheduled = false
                self?.scan()
            }
        }
    }

    private func report(_ state: State) {
        DispatchQueue.main.async { [onState] in onState(state) }
    }
}
