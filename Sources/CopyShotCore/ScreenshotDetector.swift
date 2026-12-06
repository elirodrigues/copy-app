import Foundation

/// Decide se um arquivo é um screenshot recém-salvo pelo macOS.
///
/// Critério principal: o atributo estendido que o próprio macOS grava
/// (`kMDItemIsScreenCapture`), independente de idioma e nome.
/// Reserva: nome padrão do macOS com data e hora, para pastas que perdem atributos.
public struct ScreenshotDetector {
    public static let attributeName = "com.apple.metadata:kMDItemIsScreenCapture"

    public static let supportedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp", "pdf",
    ]

    static let defaultPrefixes = [
        "Screenshot", "Screen Shot", "Captura de Tela", "Captura de tela", "Captura de ecrã",
        "Captura de pantalla", "Bildschirmfoto", "Capture d’écran", "Schermata",
    ]

    /// Idade máxima (criação ou modificação) para um arquivo contar como novo.
    public var freshness: TimeInterval
    private let namePattern: NSRegularExpression

    /// - Parameter customPrefix: valor de `com.apple.screencapture name`, se o usuário definiu.
    public init(customPrefix: String? = nil, freshness: TimeInterval = 120) {
        self.freshness = freshness
        var prefixes = Self.defaultPrefixes
        if let customPrefix, !customPrefix.isEmpty { prefixes.append(customPrefix) }
        let alternatives = prefixes
            .map { NSRegularExpression.escapedPattern(for: $0.precomposedStringWithCanonicalMapping) }
            .joined(separator: "|")
        let extensions = Self.supportedExtensions.sorted().joined(separator: "|")
        // Ex.: "Captura de Tela 2026-12-05 às 20.18.33 (2).png"
        let pattern = "^(?:\(alternatives)) \\d{4}-\\d{2}-\\d{2} \\S+ \\d{1,2}\\.\\d{2}\\.\\d{2}"
            + "(?:\\s?[AP]M)?(?: \\(\\d+\\))?\\.(?:\(extensions))$"
        // O padrão é montado só com texto escapado; falhar aqui seria erro de programação.
        namePattern = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    /// Arquivo visível com extensão de imagem. Temporários ocultos do macOS ficam de fora.
    public func isCandidate(fileName: String) -> Bool {
        !fileName.hasPrefix(".")
            && Self.supportedExtensions.contains((fileName as NSString).pathExtension.lowercased())
    }

    public func isFresh(_ info: FileInfo, now: Date) -> Bool {
        now.timeIntervalSince(max(info.created, info.modified)) <= freshness
    }

    public func isScreenshot(_ url: URL) -> Bool {
        if let flag = Self.screenCaptureAttribute(of: url) { return flag }
        return matchesScreenshotName(url.lastPathComponent)
    }

    public func matchesScreenshotName(_ fileName: String) -> Bool {
        let name = fileName.precomposedStringWithCanonicalMapping
        let range = NSRange(name.startIndex..., in: name)
        return namePattern.firstMatch(in: name, range: range) != nil
    }

    /// `nil` quando o atributo não existe ou não pôde ser lido.
    public static func screenCaptureAttribute(of url: URL) -> Bool? {
        let size = getxattr(url.path, attributeName, nil, 0, 0, 0)
        guard size > 0 else { return nil }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes {
            getxattr(url.path, attributeName, $0.baseAddress, size, 0, 0)
        }
        guard read == size,
              let value = try? PropertyListSerialization.propertyList(from: data, format: nil)
        else { return nil }
        return value as? Bool
    }
}
