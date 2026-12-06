import Foundation

/// Compara o conteúdo da pasta com o que já foi visto e devolve só screenshots novos,
/// completos e ainda não notificados. Não é thread-safe: use a partir de uma única fila.
public final class ScreenshotTracker {
    private struct Pending {
        var size: Int64
        var sizeSince: Date
    }

    public let directory: URL
    private let detector: ScreenshotDetector
    /// Tempo sem mudar de tamanho para considerar o arquivo terminado.
    private let stableInterval: TimeInterval
    /// Tempo parado sem virar um screenshot válido antes de desistir.
    private let giveUpInterval: TimeInterval
    /// Tempo que um nome ausente ainda é lembrado (substituições feitas por sincronizadores).
    private let forgetInterval: TimeInterval

    private var knownIDs = Set<FileInfo.ID>()
    private var knownSignatures = Set<FileInfo.Signature>()
    /// Nome → quando sumiu da pasta (`nil` = presente).
    private var knownNames: [String: Date?] = [:]
    private var pending: [String: Pending] = [:]

    public var hasPending: Bool { !pending.isEmpty }

    public init(
        directory: URL,
        detector: ScreenshotDetector,
        stableInterval: TimeInterval = 0.25,
        giveUpInterval: TimeInterval = 10,
        forgetInterval: TimeInterval = 3
    ) {
        self.directory = directory
        self.detector = detector
        self.stableInterval = stableInterval
        self.giveUpInterval = giveUpInterval
        self.forgetInterval = forgetInterval
    }

    /// Registra tudo que já existe, para nada antigo ser notificado.
    public func prime() throws {
        knownIDs = []
        knownSignatures = []
        knownNames = [:]
        pending = [:]
        for name in try candidateNames() {
            if let info = FileInfo(url: directory.appendingPathComponent(name)) {
                remember(name, info)
            }
        }
    }

    public func scan(now: Date = Date()) throws -> [URL] {
        let names = try candidateNames()
        var ready: [URL] = []

        for name in names {
            let url = directory.appendingPathComponent(name)
            guard let info = FileInfo(url: url) else { continue }

            if isKnown(name, info, now: now) || !detector.isFresh(info, now: now) {
                remember(name, info)
                continue
            }

            var entry = pending[name] ?? Pending(size: info.size, sizeSince: now)
            if entry.size != info.size {
                entry = Pending(size: info.size, sizeSince: now)
            }
            let idle = now.timeIntervalSince(entry.sizeSince)

            if info.size > 0, idle >= stableInterval,
               detector.isScreenshot(url), ImageSupport.isReadable(url) {
                remember(name, info)
                ready.append(url)
            } else if idle >= giveUpInterval {
                remember(name, info)
            } else {
                pending[name] = entry
            }
        }

        forgetMissing(present: Set(names), now: now)
        return ready
    }

    private func candidateNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter(detector.isCandidate(fileName:))
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func isKnown(_ name: String, _ info: FileInfo, now: Date) -> Bool {
        if knownIDs.contains(info.id) { return true }
        if info.size > 0, knownSignatures.contains(info.signature) { return true }
        guard let missingSince = knownNames[name] else { return false }
        guard let since = missingSince else { return true }
        return now.timeIntervalSince(since) <= forgetInterval
    }

    private func remember(_ name: String, _ info: FileInfo) {
        knownIDs.insert(info.id)
        if info.size > 0 { knownSignatures.insert(info.signature) }
        knownNames.updateValue(nil, forKey: name)
        pending[name] = nil
    }

    private func forgetMissing(present: Set<String>, now: Date) {
        for (name, missingSince) in knownNames where !present.contains(name) {
            if let since = missingSince {
                if now.timeIntervalSince(since) > forgetInterval { knownNames[name] = nil }
            } else {
                knownNames.updateValue(now, forKey: name)
            }
        }
        pending = pending.filter { present.contains($0.key) }
    }
}
