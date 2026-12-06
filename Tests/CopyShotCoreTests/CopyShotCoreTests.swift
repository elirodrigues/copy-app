import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CopyShotCore

/// Pasta temporária com ajudantes para imitar o que o macOS grava.
private final class Sandbox {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("copyshot-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func file(_ name: String) -> URL { url.appendingPathComponent(name) }

    @discardableResult
    func writeImage(_ name: String, type: UTType = .png, flagged: Bool = false, width: Int = 40) throws -> URL {
        let target = file(name)
        try imageData(type: type, width: width).write(to: target)
        if flagged { try flag(target) }
        return target
    }

    func flag(_ target: URL, value: Bool = true) throws {
        let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
        let status = data.withUnsafeBytes {
            setxattr(target.path, ScreenshotDetector.attributeName, $0.baseAddress, data.count, 0, 0)
        }
        #expect(status == 0)
    }
}

private func imageData(type: UTType = .png, width: Int = 40) throws -> Data {
    let context = try #require(CGContext(
        data: nil, width: width, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: 30))
    let image = try #require(context.makeImage())
    let output = NSMutableData()
    let destination = try #require(
        CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil)
    )
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return output as Data
}

/// Duas varreduras separadas pelo intervalo de estabilidade, como faz o observador.
private func settle(_ tracker: ScreenshotTracker, at time: Date = Date()) throws -> [String] {
    var found = try tracker.scan(now: time)
    found += try tracker.scan(now: time.addingTimeInterval(0.4))
    return found.map(\.lastPathComponent)
}

private func makeTracker(_ sandbox: Sandbox) throws -> ScreenshotTracker {
    let tracker = ScreenshotTracker(directory: sandbox.url, detector: ScreenshotDetector())
    try tracker.prime()
    return tracker
}

@Suite struct DetectorTests {
    let detector = ScreenshotDetector()

    @Test(arguments: [
        "Screenshot 2026-12-05 at 20.18.33.png",
        "Screenshot 2026-12-05 at 8.18.33\u{202F}PM.png",
        "Screen Shot 2021-01-02 at 10.00.00 (2).png",
        "Captura de Tela 2026-12-05 às 20.18.33.png",
        "Captura de Tela 2026-12-05 às 20.18.33 (2).jpg".decomposedStringWithCanonicalMapping,
    ])
    func acceptsNativeNames(name: String) {
        #expect(detector.matchesScreenshotName(name))
    }

    @Test(arguments: [
        "foto.png", "Screenshot.png", "Screenshot do cliente.png",
        "Captura de Tela 2026-12-05 às 20.18.33 editada.png",
        "Screenshot 2026-12-05 at 20.18.33.mov", "IMG_2026-12-05.jpg",
    ])
    func rejectsOtherNames(name: String) {
        #expect(!detector.matchesScreenshotName(name))
    }

    @Test func honoursCustomPrefix() {
        let custom = ScreenshotDetector(customPrefix: "Tela (x)")
        #expect(custom.matchesScreenshotName("Tela (x) 2026-12-05 às 20.18.33.png"))
    }

    @Test func attributeWinsOverName() throws {
        let box = try Sandbox()
        let flagged = try box.writeImage("qualquer.png", flagged: true)
        let denied = try box.writeImage("Screenshot 2026-12-05 at 20.18.33.png")
        try box.flag(denied, value: false)
        #expect(detector.isScreenshot(flagged))
        #expect(!detector.isScreenshot(denied))
    }
}

@Suite struct TrackerTests {
    @Test func reportsNewScreenshotOnlyOnce() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        try box.writeImage("a.png", flagged: true)
        #expect(try settle(tracker) == ["a.png"])
        #expect(try settle(tracker) == [])
    }

    @Test func ignoresFilesPresentAtStart() throws {
        let box = try Sandbox()
        try box.writeImage("antigo.png", flagged: true)
        let tracker = try makeTracker(box)
        #expect(try settle(tracker) == [])
    }

    @Test func ignoresNonScreenshots() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        try box.writeImage("foto.png")
        try Data("texto".utf8).write(to: box.file("Screenshot 2026-12-05 at 20.18.33.txt"))
        try Data("não é imagem".utf8).write(to: box.file("Screenshot 2026-12-05 at 20.18.34.png"))
        #expect(try settle(tracker) == [])
        #expect(try settle(tracker, at: Date().addingTimeInterval(30)) == [])
        #expect(!tracker.hasPending)
    }

    @Test func ignoresOldScreenshotMovedIn() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        let old = try box.writeImage("velho.png", flagged: true)
        // Recuar a modificação para antes da criação também recua a criação no APFS.
        try FileManager.default.setAttributes(
            [.creationDate: Date(timeIntervalSinceNow: -3600), .modificationDate: Date(timeIntervalSinceNow: -3600)],
            ofItemAtPath: old.path
        )
        #expect(try settle(tracker) == [])
    }

    @Test func renameCopyAndAtomicEditDoNotRepeat() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        let original = try box.writeImage("a.png", flagged: true)
        #expect(try settle(tracker) == ["a.png"])

        let renamed = box.file("b.png")
        try FileManager.default.moveItem(at: original, to: renamed)
        #expect(try settle(tracker) == [])

        try FileManager.default.copyItem(at: renamed, to: box.file("b copia.png"))
        #expect(try settle(tracker) == [])

        // Edição no Pré-Visualização: novo conteúdo trocado atomicamente no mesmo nome.
        try imageData(width: 90).write(to: renamed, options: .atomic)
        try box.flag(renamed)
        #expect(try settle(tracker) == [])
    }

    @Test func reusedNameCountsAgainAfterAWhile() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        let target = try box.writeImage("Screenshot.png", flagged: true)
        #expect(try settle(tracker) == ["Screenshot.png"])
        try FileManager.default.removeItem(at: target)
        _ = try tracker.scan(now: Date())
        try box.writeImage("Screenshot.png", flagged: true, width: 70)
        #expect(try settle(tracker, at: Date().addingTimeInterval(5)) == ["Screenshot.png"])
    }

    @Test func hiddenTemporaryThenRenameIsReported() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        let hidden = try box.writeImage(".a.png", flagged: true)
        #expect(try settle(tracker) == [])
        try FileManager.default.moveItem(at: hidden, to: box.file("a.png"))
        #expect(try settle(tracker) == ["a.png"])
    }

    @Test func waitsForFileStillBeingWritten() throws {
        let box = try Sandbox()
        let tracker = try makeTracker(box)
        let target = box.file("Screenshot 2026-12-05 at 20.18.33.png")
        let data = try imageData(width: 400)
        #expect(FileManager.default.createFile(atPath: target.path, contents: Data()))
        let start = Date()
        #expect(try tracker.scan(now: start) == [])
        #expect(tracker.hasPending)
        try data.write(to: target)
        #expect(try tracker.scan(now: start.addingTimeInterval(0.3)) == [])
        #expect(try tracker.scan(now: start.addingTimeInterval(0.7)).count == 1)
    }

    @Test func missingFolderThrows() {
        let tracker = ScreenshotTracker(
            directory: URL(fileURLWithPath: "/nao/existe"), detector: ScreenshotDetector()
        )
        #expect(throws: (any Error).self) { try tracker.prime() }
    }
}

@Suite @MainActor struct ImageTests {
    @Test(arguments: [UTType.png, .jpeg, .tiff, .heic, .pdf])
    func copiesImageDataNotPath(type: UTType) throws {
        let box = try Sandbox()
        let name = "a." + (type.preferredFilenameExtension ?? "png")
        let url: URL
        if type == .pdf {
            url = box.file(name)
            var bounds = CGRect(x: 0, y: 0, width: 40, height: 30)
            let context = try #require(CGContext(url as CFURL, mediaBox: &bounds, nil))
            context.beginPDFPage(nil)
            context.fill(CGRect(x: 5, y: 5, width: 10, height: 10))
            context.endPDFPage()
            context.closePDF()
        } else {
            url = try box.writeImage(name, type: type)
        }
        let pasteboard = NSPasteboard(name: .init("copyshot.test.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        #expect(ImageSupport.isReadable(url))
        #expect(ImageSupport.thumbnail(of: url, maxPixelSize: 560) != nil)
        #expect(ImageSupport.copyImage(at: url, to: pasteboard))
        let types = pasteboard.types ?? []
        #expect(types.contains(.png))
        #expect(!types.contains(.fileURL))
        #expect(!types.contains(.string))
        #expect(pasteboard.data(forType: .tiff)?.isEmpty == false)
        #expect(NSImage(pasteboard: pasteboard) != nil)
    }

    @Test func originalStaysUntouched() throws {
        let box = try Sandbox()
        let url = try box.writeImage("a.png")
        let before = try Data(contentsOf: url)
        let pasteboard = NSPasteboard(name: .init("copyshot.test.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        #expect(ImageSupport.copyImage(at: url, to: pasteboard))
        #expect(try Data(contentsOf: url) == before)
        #expect(pasteboard.data(forType: .png) == before)
    }
}

@Suite @MainActor struct WatcherTests {
    @Test func deliversThroughRealFileSystemEvents() async throws {
        let box = try Sandbox()
        var found: [String] = []
        var states: [FolderWatcher.State] = []
        let watcher = FolderWatcher(
            directory: box.url, detector: ScreenshotDetector(),
            onScreenshots: { found += $0.map(\.lastPathComponent) },
            onState: { states.append($0) }
        )
        watcher.start()
        defer { watcher.stop() }
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(states == [.watching])

        try box.writeImage("foto.png")
        try box.writeImage("a.png", flagged: true)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        #expect(found == ["a.png"])
    }

    @Test func recoversWhenFolderAppears() async throws {
        let box = try Sandbox()
        let folder = box.file("depois")
        var found = 0
        var states: [FolderWatcher.State] = []
        let watcher = FolderWatcher(
            directory: folder, detector: ScreenshotDetector(),
            onScreenshots: { found += $0.count }, onState: { states.append($0) }
        )
        watcher.start()
        defer { watcher.stop() }
        try await Task.sleep(nanoseconds: 300_000_000)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await Task.sleep(nanoseconds: 5_500_000_000)
        #expect(states.last == .watching)
        try box.writeImage("depois/a.png", flagged: true)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        #expect(found == 1)
    }

    @Test func countdownRestartsAndCancels() async throws {
        var fired = 0
        let timer = CountdownTimer(duration: 0.4) { fired += 1 }
        timer.restart()
        timer.cancel()
        try await Task.sleep(nanoseconds: 700_000_000)
        #expect(fired == 0)
        timer.restart()
        try await Task.sleep(nanoseconds: 900_000_000)
        #expect(fired == 1)
        #expect(!timer.isRunning)
    }
}
