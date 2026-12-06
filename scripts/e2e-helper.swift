// Ajudante do teste de ponta a ponta: cria screenshots falsos e inspeciona janelas.
// Não captura a tela: lê apenas posição e tamanho das janelas, o que não exige permissão.
import AppKit

let args = Array(CommandLine.arguments.dropFirst())

func writeShot(to path: String, flagged: Bool) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 500, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.systemTeal.setFill()
    NSRect(x: 0, y: 0, width: 800, height: 500).fill()
    ("Screenshot de teste" as NSString).draw(
        at: NSPoint(x: 160, y: 220),
        withAttributes: [.font: NSFont.boldSystemFont(ofSize: 52), .foregroundColor: NSColor.white])
    NSGraphicsContext.current?.flushGraphics()

    // Como o macOS: grava um temporário oculto, marca o atributo e renomeia.
    let target = URL(fileURLWithPath: path)
    let temp = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent)-tmp")
    try! rep.representation(using: .png, properties: [:])!.write(to: temp)
    if flagged {
        let value = try! PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0)
        _ = value.withUnsafeBytes {
            setxattr(temp.path, "com.apple.metadata:kMDItemIsScreenCapture", $0.baseAddress, value.count, 0, 0)
        }
    }
    try! FileManager.default.moveItem(at: temp, to: target)
}

func panelBounds(pid: Int) -> CGRect? {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    for window in list
    where window[kCGWindowOwnerPID as String] as? Int == pid
        && window[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow)) {
        return CGRect(dictionaryRepresentation: window[kCGWindowBounds as String] as! CFDictionary)
    }
    return nil
}

switch args.first {
case "shot":
    writeShot(to: args[1], flagged: args[2] == "flagged")
case "panel":
    if let b = panelBounds(pid: Int(args[1])!) {
        print("\(Int(b.minX)) \(Int(b.minY)) \(Int(b.width)) \(Int(b.height))")
    } else {
        print("none")
    }
case "lifetime":
    // Cria um screenshot e cronometra, em milissegundos, quando a janela aparece e some.
    let pid = Int(args[1])!
    let start = Date()
    writeShot(to: args[2], flagged: true)
    while panelBounds(pid: pid) == nil, -start.timeIntervalSinceNow < 5 { usleep(20_000) }
    guard panelBounds(pid: pid) != nil else { print("none"); break }
    let shown = Date()
    while panelBounds(pid: pid) != nil, -shown.timeIntervalSinceNow < 25 { usleep(20_000) }
    print("\(Int(shown.timeIntervalSince(start) * 1000)) \(Int(-shown.timeIntervalSinceNow * 1000))")
case "corner":
    // Folga entre o painel e o canto inferior direito da área útil da tela que o contém.
    guard let b = panelBounds(pid: Int(args[1])!) else { print("none"); break }
    let primaryHeight = NSScreen.screens[0].frame.height
    let frame = NSRect(x: b.minX, y: primaryHeight - b.maxY, width: b.width, height: b.height)
    guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(frame) }) else { print("none"); break }
    print("\(Int(screen.visibleFrame.maxX - frame.maxX)) \(Int(frame.minY - screen.visibleFrame.minY))")
case "front":
    print(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?")
case "policy":
    let policy = NSRunningApplication(processIdentifier: pid_t(args[1])!)?.activationPolicy
    print(policy == .accessory ? "accessory" : policy == .regular ? "regular" : "other")
case "capture-access":
    print(CGPreflightScreenCaptureAccess())
case "clipboard-types":
    print((NSPasteboard.general.types ?? []).map(\.rawValue).joined(separator: " "))
default:
    fputs("comando desconhecido\n", stderr)
    exit(2)
}
