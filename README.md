# CopyShot

A macOS menu bar app: when a screenshot is saved (`⌘⇧3`, `⌘⇧4`, `⌘⇧5`), a small window appears in the bottom-right corner with a thumbnail and three buttons: **Copy**, **Open** and **Close**.

Swift + SwiftUI, no external dependencies, no network access and **no Screen Recording permission**.

> The app's interface is in Brazilian Portuguese. Labels below are shown as they appear in the app, with the English meaning in parentheses.

## Requirements

- macOS 13 or later
- Xcode or just the Command Line Tools (`xcode-select --install`), with Swift 5.9+

## Build the `.app`

```bash
./scripts/build-app.sh
```

The result is `dist/CopyShot.app`, compiled for the architecture of the Mac that ran the script.

## Install and open

```bash
cp -R dist/CopyShot.app /Applications/
```

```bash
open /Applications/CopyShot.app
```

A camera viewfinder icon appears in the menu bar; nothing appears in the Dock.

**First run:** if your screenshot folder is protected (Desktop, Documents, Downloads, Dropbox, iCloud), macOS asks for file access. Click **Allow**. If you deny it, the menu shows "Sem acesso à pasta" (no access to the folder); use **Escolher pasta…** (Choose folder…) or grant access in System Settings → Privacy & Security → Files & Folders.

## Menu

| Item | What it does |
|---|---|
| Pasta: … (Folder) | Shows the watched folder |
| Escolher pasta… (Choose folder…) | Watch a different folder |
| Usar pasta de screenshots do macOS (Use the macOS screenshot folder) | Go back to the folder configured in the system (`⌘⇧5` → Options) |
| Abrir pasta no Finder (Open folder in Finder) | Opens the watched folder |
| Monitorar screenshots (Watch screenshots) | Pause and resume |
| Iniciar no login (Launch at login) | Registers the app through `ServiceManagement`. Install it in `/Applications` first |
| Mostrar último screenshot (Show last screenshot) | Reopens the window |
| Encerrar CopyShot (Quit CopyShot) | Quits the app |

## Behavior

- The window does not steal focus from the app you are using and disappears after **10 s**. Hovering over it pauses the countdown, which restarts when the pointer leaves.
- **Copiar** (Copy) puts the image itself on the clipboard (PNG, with TIFF on demand), never the file path. The window stays open.
- **Abrir** (Open) opens the image in Preview and closes the window.
- **Fechar** (Close) dismisses the window.
- Files are never moved, modified or deleted.
- A newer screenshot replaces the content of the window. With multiple displays, `⌘⇧3` shows the first file (main display).

### What counts as a screenshot

1. An image (`png`, `jpg`, `heic`, `tiff`, `gif`, `bmp`, `pdf`) created or modified less than 2 minutes ago; and
2. carrying the attribute macOS itself writes (`kMDItemIsScreenCapture`) or, if the folder strips attributes, having the native name with date and time (`Screenshot 2026-12-05 at 20.18.33.png`, `Captura de Tela …` and other localized variants).

Existing files, hidden temporary files, renames, copies and re-saves do not open a new window.

## Good to know

- **~5 s delay:** while the native floating thumbnail is enabled, macOS only writes the file after the thumbnail goes away. To get the window right away: `⌘⇧5` → Options → uncheck **Show Floating Thumbnail**.
- Shortcuts that include `⌃` (`⌘⌃⇧3`/`4`) copy straight to the clipboard without creating a file, so they do not open the window.
- The app is signed locally (ad-hoc). After rebuilding, macOS may ask for folder access again. For another Mac, build it there (or sign and notarize it with a developer account).

## Tests

Unit and integration tests (detection, duplicates, clipboard, real folder events):

```bash
./scripts/test.sh
```

Including the real window and button clicks (it flashes on screen for ~10 s; keep the mouse away from the bottom-right corner):

```bash
COPYSHOT_GUI_TESTS=1 ./scripts/test.sh
```

Add `COPYSHOT_REAL_PREVIEW=1` to also open the real Preview app.

End-to-end test on the `.app` (uses a temporary folder; quit CopyShot first):

```bash
./scripts/test-e2e.sh
```

## Project layout

```
Sources/CopyShotCore/   detection, folder watcher (DispatchSource), image/clipboard, countdown
Sources/CopyShot/       MenuBarExtra, floating NSPanel, SwiftUI interface, launch at login
Resources/Info.plist    LSUIElement (no Dock icon) and permission prompts
scripts/                .app build and tests
Tests/                  tests (Swift Testing)
```

## Uninstall

Uncheck **Iniciar no login** (Launch at login), quit the app and delete `/Applications/CopyShot.app`.
