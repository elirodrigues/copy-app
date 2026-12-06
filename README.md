# CopyShot

App de barra de menus para macOS: quando um screenshot é salvo (`⌘⇧3`, `⌘⇧4`, `⌘⇧5`), uma pequena janela aparece no canto inferior direito com a miniatura e os botões **Copiar**, **Abrir** e **Fechar**.

Swift + SwiftUI, sem dependências externas, sem rede e **sem permissão de Gravação de Tela**.

## Requisitos

- macOS 13 ou mais novo
- Xcode ou apenas as Command Line Tools (`xcode-select --install`), com Swift 5.9+

## Gerar o `.app`

```bash
./scripts/build-app.sh
```

O resultado fica em `dist/CopyShot.app`, compilado para a arquitetura do Mac que rodou o script.

## Instalar e abrir

```bash
cp -R dist/CopyShot.app /Applications/
```

```bash
open /Applications/CopyShot.app
```

O ícone (visor de câmera) aparece na barra de menus; nada aparece no Dock.

**Primeira execução:** se a pasta de screenshots for protegida (Mesa, Documentos, Downloads, Dropbox, iCloud), o macOS pede autorização de acesso a arquivos. Clique em **Permitir**. Se negar, o menu mostra "Sem acesso à pasta"; use **Escolher pasta…** ou libere em Ajustes do Sistema → Privacidade e Segurança → Arquivos e Pastas.

## Menu

| Item | Função |
|---|---|
| Pasta: … | Pasta monitorada |
| Escolher pasta… | Monitorar outra pasta |
| Usar pasta de screenshots do macOS | Voltar à pasta configurada no sistema (`⌘⇧5` → Opções) |
| Abrir pasta no Finder | |
| Monitorar screenshots | Pausar e retomar |
| Iniciar no login | Registra o app com `ServiceManagement`. Instale em `/Applications` antes |
| Mostrar último screenshot | Reabre a janela |
| Encerrar CopyShot | |

## Comportamento

- A janela não rouba o foco do app em uso e some após **10 s**. O ponteiro sobre ela pausa a contagem; ao sair, recomeça.
- **Copiar** põe a imagem (PNG, com TIFF sob demanda) na área de transferência, nunca o caminho. A janela continua aberta.
- **Abrir** abre no Pré-Visualização e fecha a janela.
- Os arquivos nunca são movidos, alterados ou apagados.
- Um novo screenshot substitui o conteúdo da janela. Com vários monitores, `⌘⇧3` mostra o primeiro arquivo (tela principal).

### O que conta como screenshot

1. Imagem (`png`, `jpg`, `heic`, `tiff`, `gif`, `bmp`, `pdf`) criada ou modificada há menos de 2 minutos; e
2. com o atributo que o próprio macOS grava (`kMDItemIsScreenCapture`) ou, se a pasta perder atributos, com o nome nativo com data e hora (`Captura de Tela 2026-12-05 às 20.18.33.png`, `Screenshot …` etc.).

Arquivos já existentes, temporários ocultos, renomeações, cópias e regravações não geram nova janela.

## Bom saber

- **Atraso de ~5 s:** com a miniatura flutuante nativa ligada, o macOS só grava o arquivo quando ela some. Para a janela aparecer na hora: `⌘⇧5` → Opções → desmarque **Mostrar Miniatura Flutuante**.
- Atalhos com `⌃` (`⌘⌃⇧3`/`4`) copiam direto para a área de transferência, sem arquivo, então não abrem a janela.
- A assinatura é local (ad-hoc). Depois de recompilar, o macOS pode pedir de novo o acesso à pasta. Em outro Mac, compile lá (ou assine e notarize com uma conta de desenvolvedor).

## Testes

Unidade e integração (detecção, duplicatas, área de transferência, eventos reais de pasta):

```bash
./scripts/test.sh
```

Incluindo a janela real e cliques nos botões (ela pisca na tela por ~10 s; não mexa o mouse no canto inferior direito):

```bash
COPYSHOT_GUI_TESTS=1 ./scripts/test.sh
```

Acrescente `COPYSHOT_REAL_PREVIEW=1` para também abrir o Pré-Visualização de verdade.

Ponta a ponta no `.app` (usa pasta temporária; encerre o CopyShot antes):

```bash
./scripts/test-e2e.sh
```

## Estrutura

```
Sources/CopyShotCore/   detecção, monitor da pasta (DispatchSource), imagem/área de transferência, contagem
Sources/CopyShot/       MenuBarExtra, NSPanel flutuante, interface SwiftUI, início no login
Resources/Info.plist    LSUIElement (sem Dock) e textos de permissão
scripts/                build do .app e testes
Tests/                  testes (Swift Testing)
```

## Desinstalar

Desmarque **Iniciar no login**, encerre o app e apague `/Applications/CopyShot.app`.
