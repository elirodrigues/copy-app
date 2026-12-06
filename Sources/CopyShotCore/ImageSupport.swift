import AppKit
import ImageIO
import UniformTypeIdentifiers

public enum ImageSupport {
    private static func source(_ url: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    /// Verifica o cabeçalho e a integridade sem decodificar os pixels.
    public static func isReadable(_ url: URL) -> Bool {
        guard let source = source(url), CGImageSourceGetCount(source) > 0 else { return false }
        return CGImageSourceGetStatus(source) == .statusComplete
            && CGImageSourceCopyPropertiesAtIndex(source, 0, nil) != nil
    }

    /// Miniatura reduzida direto pelo ImageIO, sem manter a imagem inteira na memória.
    public static func thumbnail(of url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = source(url) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    public static func pngData(of url: URL) -> Data? {
        guard let source = source(url), CGImageSourceGetCount(source) > 0 else { return nil }
        switch CGImageSourceGetType(source) as String? {
        case UTType.png.identifier:
            return try? Data(contentsOf: url)
        case UTType.pdf.identifier:
            return rasterizedPDF(url).flatMap { image in
                encodePNG { CGImageDestinationAddImage($0, image, nil) }
            }
        default:
            return encodePNG { CGImageDestinationAddImageFromSource($0, source, 0, nil) }
        }
    }

    private static func encodePNG(_ add: (CGImageDestination) -> Void) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.png.identifier as CFString, 1, nil
        ) else { return nil }
        add(destination)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    /// O ImageIO não converte PDF direto: desenha a primeira página em 2x (Retina).
    private static func rasterizedPDF(_ url: URL, scale: CGFloat = 2) -> CGImage? {
        guard let page = CGPDFDocument(url as CFURL)?.page(at: 1) else { return nil }
        let box = page.getBoxRect(.cropBox)
        guard let context = CGContext(
            data: nil,
            width: Int(box.width * scale), height: Int(box.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.drawPDFPage(page)
        return context.makeImage()
    }

    /// Coloca a imagem (e não o caminho do arquivo) na área de transferência.
    /// PNG vai pronto; TIFF, bem maior, só é gerado se algum app pedir.
    @discardableResult
    public static func copyImage(at url: URL, to pasteboard: NSPasteboard = .general) -> Bool {
        guard let png = pngData(of: url) else { return false }
        let item = NSPasteboardItem()
        guard item.setData(png, forType: .png) else { return false }
        item.setDataProvider(TIFFProvider(png: png), forTypes: [.tiff])
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}

private final class TIFFProvider: NSObject, NSPasteboardItemDataProvider {
    private let png: Data

    init(png: Data) {
        self.png = png
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?,
        item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        guard type == .tiff, let tiff = NSBitmapImageRep(data: png)?.tiffRepresentation else { return }
        item.setData(tiff, forType: .tiff)
    }
}
