import SwiftUI

struct ScreenshotView: View {
    let thumbnail: CGImage
    let fileName: String
    let copy: () -> Bool
    let open: () -> Void
    let close: () -> Void

    @State private var copyResult: Bool?

    var body: some View {
        VStack(spacing: 8) {
            Image(decorative: thumbnail, scale: 2)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 256, height: 150)
                .background(Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Miniatura do screenshot")

            Text(fileName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 256)

            HStack(spacing: 6) {
                button(copyTitle, copyResult == true ? "checkmark" : "doc.on.doc") {
                    copyResult = copy()
                }
                button("Abrir", "eye", action: open)
                button("Fechar", "xmark", action: close)
            }
            .frame(width: 256)
        }
        .padding(12)
    }

    private var copyTitle: String {
        switch copyResult {
        case .none: return "Copiar"
        case .some(true): return "Copiado"
        case .some(false): return "Falhou"
        }
    }

    private func button(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelButtonStyle())
    }
}

/// Estilo próprio: botões padrão ficam apagados em janelas que não são a ativa.
private struct PanelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.2 : 0.09),
                in: RoundedRectangle(cornerRadius: 7)
            )
    }
}
