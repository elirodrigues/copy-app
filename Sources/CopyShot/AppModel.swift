import AppKit
import CopyShotCore
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    private enum Key {
        static let folder = "watchedFolderPath"
        static let paused = "monitoringPaused"
    }

    @Published private(set) var folder: URL
    @Published private(set) var usesSystemFolder: Bool
    @Published private(set) var folderProblem: String?
    @Published private(set) var lastScreenshot: URL?
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published var isPaused: Bool {
        didSet {
            defaults.set(isPaused, forKey: Key.paused)
            restartWatcher()
        }
    }

    private let defaults = UserDefaults.standard
    private let panel = ScreenshotPanelController()
    private var watcher: FolderWatcher?

    init() {
        let custom = UserDefaults.standard.string(forKey: Key.folder)
        usesSystemFolder = custom == nil
        folder = custom.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? Self.systemScreenshotFolder()
        isPaused = UserDefaults.standard.bool(forKey: Key.paused)
    }

    func start() {
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // O usuário pode ter mudado os itens de início nos Ajustes.
            MainActor.assumeIsolated { self?.refreshLoginStatus() }
        }
        restartWatcher()
    }

    // MARK: - Pasta

    /// Pasta configurada no macOS (⌘⇧5 → Opções); o padrão é a Mesa.
    static func systemScreenshotFolder() -> URL {
        if let path = screenCaptureSetting("location") {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    private static func screenCaptureSetting(_ key: String) -> String? {
        CFPreferencesCopyAppValue(key as CFString, "com.apple.screencapture" as CFString) as? String
    }

    func chooseFolder() {
        let openPanel = NSOpenPanel()
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.canCreateDirectories = true
        openPanel.directoryURL = folder
        openPanel.message = "Escolha a pasta onde o macOS salva os screenshots."
        openPanel.prompt = "Monitorar"
        NSApp.activate(ignoringOtherApps: true)
        guard openPanel.runModal() == .OK, let url = openPanel.url else { return }
        defaults.set(url.path, forKey: Key.folder)
        usesSystemFolder = false
        folder = url
        restartWatcher()
    }

    func useSystemFolder() {
        defaults.removeObject(forKey: Key.folder)
        usesSystemFolder = true
        folder = Self.systemScreenshotFolder()
        restartWatcher()
    }

    func revealFolder() {
        NSWorkspace.shared.open(folder)
    }

    private func restartWatcher() {
        watcher?.stop()
        watcher = nil
        folderProblem = nil
        guard !isPaused else { return }

        let watched = folder
        let newWatcher = FolderWatcher(
            directory: watched,
            detector: ScreenshotDetector(customPrefix: Self.screenCaptureSetting("name")),
            onScreenshots: { [weak self] urls in
                MainActor.assumeIsolated { self?.received(urls, from: watched) }
            },
            onState: { [weak self] state in
                MainActor.assumeIsolated {
                    guard let self, self.folder == watched, !self.isPaused else { return }
                    if case .unavailable(let reason) = state {
                        self.folderProblem = reason
                    } else {
                        self.folderProblem = nil
                    }
                }
            }
        )
        watcher = newWatcher
        newWatcher.start()
    }

    private func received(_ urls: [URL], from watched: URL) {
        // Com vários monitores, ⌘⇧3 grava um arquivo por tela; o primeiro é a principal.
        guard !isPaused, watched == folder, let url = urls.first else { return }
        lastScreenshot = url
        panel.show(url)
    }

    func showLastScreenshot() {
        if let lastScreenshot { panel.show(lastScreenshot) }
    }

    // MARK: - Início no login

    var launchesAtLogin: Bool {
        loginStatus == .enabled || loginStatus == .requiresApproval
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Não foi possível alterar o início no login"
            alert.informativeText = error.localizedDescription
                + "\n\nMova o CopyShot.app para a pasta Aplicativos e tente de novo."
            alert.runModal()
        }
        refreshLoginStatus()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func refreshLoginStatus() {
        loginStatus = SMAppService.mainApp.status
    }
}
