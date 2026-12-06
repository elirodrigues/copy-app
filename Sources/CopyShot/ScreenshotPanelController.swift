import AppKit
import CopyShotCore
import SwiftUI

/// Dona da janela flutuante: cria sob demanda e libera ao dispensar.
@MainActor
final class ScreenshotPanelController {
    private static let margin: CGFloat = 16

    private(set) var panel: FloatingPanel?
    private var requestID = 0
    private let lifetime: TimeInterval
    private let pasteboard: NSPasteboard
    private let opener: (URL) -> Void
    private lazy var countdown = CountdownTimer(duration: lifetime) { [weak self] in
        self?.expire()
    }

    /// Os parâmetros existem para os testes; o app usa os padrões.
    init(
        lifetime: TimeInterval = 10,
        pasteboard: NSPasteboard = .general,
        opener: @escaping (URL) -> Void = ScreenshotPanelController.openInPreview
    ) {
        self.lifetime = lifetime
        self.pasteboard = pasteboard
        self.opener = opener
    }

    func show(_ url: URL) {
        requestID += 1
        let request = requestID
        Task {
            let image = await Task.detached(priority: .userInitiated) {
                ImageSupport.thumbnail(of: url, maxPixelSize: 560)
            }.value
            // Um screenshot mais novo (ou um "Fechar") vence este.
            guard request == requestID, let image else { return }
            present(url, thumbnail: image)
        }
    }

    func dismiss() {
        requestID += 1
        countdown.cancel()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }

    private func present(_ url: URL, thumbnail: CGImage) {
        let view = ScreenshotView(
            thumbnail: thumbnail,
            fileName: url.lastPathComponent,
            copy: { [weak self] in self?.copy(url) ?? false },
            open: { [weak self] in
                self?.opener(url)
                self?.dismiss()
            },
            close: { [weak self] in self?.dismiss() }
        )
        // `id` zera o estado ("Copiado") quando a janela é reaproveitada.
        let host = FirstMouseHostingView(rootView: AnyView(view.id(requestID)))
        let size = host.fittingSize

        let background = HoverEffectView(frame: NSRect(origin: .zero, size: size))
        background.onHover = { [weak self] inside in
            if inside { self?.countdown.cancel() } else { self?.countdown.restart() }
        }
        host.frame = background.bounds
        host.autoresizingMask = [.width, .height]
        background.addSubview(host)

        let window = panel ?? FloatingPanel()
        panel = window
        window.contentView = background
        window.setFrame(NSRect(origin: Self.origin(for: size), size: size), display: true)
        // Aparece sem ativar o app nem tirar o foco de quem está em uso.
        window.orderFrontRegardless()
        window.invalidateShadow()
        countdown.restart()
    }

    /// Canto inferior direito da tela onde está o ponteiro, acima do Dock.
    private static func origin(for size: NSSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
        let area = screen?.visibleFrame ?? .zero
        return NSPoint(x: area.maxX - size.width - margin, y: area.minY + margin)
    }

    private func copy(_ url: URL) -> Bool {
        ImageSupport.copyImage(at: url, to: pasteboard)
    }

    nonisolated static func openInPreview(_ url: URL) {
        let workspace = NSWorkspace.shared
        if let preview = workspace.urlForApplication(withBundleIdentifier: "com.apple.Preview") {
            workspace.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
        } else {
            workspace.open(url)
        }
    }

    private func expire() {
        // Ponteiro parado sobre a janela conta como interação.
        if let panel, NSMouseInRect(NSEvent.mouseLocation, panel.frame, false) {
            countdown.restart()
        } else {
            dismiss()
        }
    }
}
