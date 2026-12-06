import AppKit
import CopyShotCore
import Testing

@testable import CopyShot

/// Usa a janela real e entrega cliques de mouse a ela, sem permissões de automação.
/// Abre a janela por alguns segundos, por isso só roda com `COPYSHOT_GUI_TESTS=1`.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["COPYSHOT_GUI_TESTS"] == "1"))
@MainActor
struct PanelTests {
    /// Centros dos botões, em pontos a partir do canto inferior esquerdo da janela.
    private enum Button {
        static let copy = NSPoint(x: 52, y: 26)
        static let open = NSPoint(x: 140, y: 26)
        static let close = NSPoint(x: 228, y: 26)
    }

    private final class Opened {
        var urls: [URL] = []
    }

    private func makeShot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("copyshot-gui-\(UUID().uuidString).png")
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 500, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.systemTeal.setFill()
        NSRect(x: 0, y: 0, width: 800, height: 500).fill()
        ("Screenshot de teste" as NSString).draw(
            at: NSPoint(x: 160, y: 220),
            withAttributes: [.font: NSFont.boldSystemFont(ofSize: 52), .foregroundColor: NSColor.white])
        NSGraphicsContext.restoreGraphicsState()
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        return url
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
    }

    private func shownPanel(_ controller: ScreenshotPanelController, _ url: URL) async throws -> FloatingPanel {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        controller.show(url)
        for _ in 0..<50 where controller.panel?.isVisible != true { try await pause(0.05) }
        try await pause(0.4)
        return try #require(controller.panel)
    }

    private func click(_ panel: NSPanel, at point: NSPoint) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
            panel.sendEvent(event)
            try await pause(0.08)
        }
        try await pause(0.3)
    }

    private func snapshot(_ panel: NSPanel, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["COPYSHOT_SNAPSHOT_DIR"],
              let view = panel.contentView?.subviews.first,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
    }

    @Test func panelNeverTakesFocusAndSitsAtBottomRight() async throws {
        let controller = ScreenshotPanelController()
        defer { controller.dismiss() }
        let panel = try await shownPanel(controller, try makeShot())
        #expect(!panel.canBecomeKey && !panel.canBecomeMain)
        #expect(!panel.isKeyWindow)
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.level == .floating)
        let screen = try #require(panel.screen)
        #expect(abs(screen.visibleFrame.maxX - panel.frame.maxX - 16) < 1)
        #expect(abs(panel.frame.minY - screen.visibleFrame.minY - 16) < 1)
        try snapshot(panel, name: "painel.png")
    }

    @Test func copyButtonPutsImageOnPasteboardAndKeepsPanel() async throws {
        let pasteboard = NSPasteboard(name: .init("copyshot.gui.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let controller = ScreenshotPanelController(pasteboard: pasteboard)
        defer { controller.dismiss() }
        let url = try makeShot()
        let panel = try await shownPanel(controller, url)

        try await click(panel, at: Button.copy)
        #expect(pasteboard.data(forType: .png) == (try Data(contentsOf: url)))
        #expect(pasteboard.types?.contains(.fileURL) == false)
        #expect(controller.panel != nil)
        #expect(!panel.isKeyWindow)
        try snapshot(panel, name: "painel-copiado.png")
    }

    @Test func openButtonOpensFileAndDismisses() async throws {
        let opened = Opened()
        let controller = ScreenshotPanelController(opener: { opened.urls.append($0) })
        let url = try makeShot()
        let panel = try await shownPanel(controller, url)
        try await click(panel, at: Button.open)
        #expect(opened.urls == [url])
        #expect(controller.panel == nil)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func closeButtonDismissesAndKeepsFile() async throws {
        let controller = ScreenshotPanelController()
        let url = try makeShot()
        let panel = try await shownPanel(controller, url)
        try await click(panel, at: Button.close)
        #expect(controller.panel == nil)
        #expect(!panel.isVisible)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func hoverPausesTheCountdown() async throws {
        let controller = ScreenshotPanelController(lifetime: 1)
        defer { controller.dismiss() }
        let panel = try await shownPanel(controller, try makeShot())
        let hover = try #require(panel.contentView as? HoverEffectView)
        hover.onHover?(true)
        try await pause(1.8)
        #expect(controller.panel != nil)
        hover.onHover?(false)
        try await pause(1.8)
        #expect(controller.panel == nil)
    }

    @Test func newerScreenshotReusesTheSamePanel() async throws {
        let pasteboard = NSPasteboard(name: .init("copyshot.gui.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let controller = ScreenshotPanelController(pasteboard: pasteboard)
        defer { controller.dismiss() }
        let first = try await shownPanel(controller, try makeShot())
        let newer = try makeShot()
        let second = try await shownPanel(controller, newer)
        #expect(first === second)
        try await click(second, at: Button.copy)
        #expect(pasteboard.data(forType: .png) == (try Data(contentsOf: newer)))
    }

    /// Abre o Pré-Visualização de verdade; peça com `COPYSHOT_REAL_PREVIEW=1`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["COPYSHOT_REAL_PREVIEW"] == "1"))
    func openButtonLaunchesPreview() async throws {
        let controller = ScreenshotPanelController()
        let url = try makeShot()
        let panel = try await shownPanel(controller, url)
        try await click(panel, at: Button.open)
        var running = false
        for _ in 0..<50 where !running {
            try await pause(0.2)
            running = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Preview").isEmpty
        }
        #expect(running)
        try await pause(2)
    }
}
