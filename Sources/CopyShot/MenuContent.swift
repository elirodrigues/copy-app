import SwiftUI

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Text("Pasta: \((model.folder.path as NSString).abbreviatingWithTildeInPath)")
        if let problem = model.folderProblem {
            Text("⚠️ Sem acesso à pasta: \(problem)")
        }

        Button("Escolher pasta…") { model.chooseFolder() }
        Button("Usar pasta de screenshots do macOS") { model.useSystemFolder() }
            .disabled(model.usesSystemFolder && model.folderProblem == nil)
        Button("Abrir pasta no Finder") { model.revealFolder() }

        Divider()

        Toggle("Monitorar screenshots", isOn: Binding(
            get: { !model.isPaused },
            set: { model.isPaused = !$0 }
        ))
        Toggle("Iniciar no login", isOn: Binding(
            get: { model.launchesAtLogin },
            set: { model.setLaunchAtLogin($0) }
        ))
        if model.loginStatus == .requiresApproval {
            Button("Aprovar nos Ajustes do Sistema…") { model.openLoginItemsSettings() }
        }
        Button("Mostrar último screenshot") { model.showLastScreenshot() }
            .disabled(model.lastScreenshot == nil)

        Divider()

        Button("Encerrar CopyShot") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
