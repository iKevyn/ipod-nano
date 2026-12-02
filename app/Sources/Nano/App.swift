import AppKit
import SwiftUI

@main
struct Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var store: Store!
    var window: NSWindow!

    func applicationDidFinishLaunching(_ n: Notification) {
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            snapshot(para: CommandLine.arguments[i + 1],
                     escuro: CommandLine.arguments.contains("--dark"))
            exit(0)
        }

        store = Store()
        buildMenu()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 430, height: 660),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Nano"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 400, height: 560)
        window.contentView = NSHostingView(rootView: RootView(store: store))
        window.setFrameAutosaveName("NanoMain2")
        if !window.setFrameUsingName("NanoMain") { window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // teste: open -a Nano --args --colar "<links>"
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--colar"), i + 1 < args.count { store.colar(args[i + 1]) }

        // ⌘V em qualquer lugar da janela (fora do campo de busca) cola os links
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "v",
                  !(NSApp.keyWindow?.firstResponder is NSTextView) else { return e }
            self.store.colarDaAreaDeTransferencia()
            return nil
        }
    }

    /// Renderiza a interface num PNG (só pra conferir o layout sem abrir a janela).
    @MainActor
    private func snapshot(para caminho: String, escuro: Bool) {
        let s = Store()
        s.noNano = [
            NanoSong(id: "1", title: "505", artist: "Arctic Monkeys", seconds: 253),
            NanoSong(id: "2", title: "Dreams", artist: "Fleetwood Mac", seconds: 257),
            NanoSong(id: "3", title: "Pink + White", artist: "Frank Ocean", seconds: 184),
            NanoSong(id: "4", title: "Tempo Perdido", artist: "Legião Urbana", seconds: 303),
            NanoSong(id: "5", title: "Sofia", artist: "Clairo", seconds: 188),
            NanoSong(id: "6", title: "The Less I Know the Better", artist: "Tame Impala", seconds: 216),
            NanoSong(id: "7", title: "O Descobridor dos Sete Mares", artist: "Tim Maia", seconds: 281),
            NanoSong(id: "8", title: "Nights", artist: "Frank Ocean", seconds: 307)
        ]
        s.pedidos = [
            Pedido(id: "a", title: "Midnight City", artist: "M83", cover: nil, etapa: .baixando),
            Pedido(id: "b", title: "Sunset Lover", artist: "Petit Biscuit", cover: nil, etapa: .preparando),
            Pedido(id: "c", title: "Velha Infância", artist: "Tribalistas", cover: nil, etapa: .pronto)
        ]
        let view = RootView(store: s, semRolagem: true)
            .frame(width: 430, height: 660)
            .environment(\.colorScheme, escuro ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let img = renderer.nsImage,
              let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("snapshot falhou\n".utf8))
            return
        }
        try? png.write(to: URL(fileURLWithPath: caminho))
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !store.pedidos.contains { if case .erro = $0.etapa { return false }; return $0.etapa != .pronto }
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Esconder Nano", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Sair do Nano", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Editar")
        edit.addItem(withTitle: "Recortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Colar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Selecionar Tudo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let winItem = NSMenuItem(); main.addItem(winItem)
        let win = NSMenu(title: "Janela")
        win.addItem(withTitle: "Fechar", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: "Minimizar", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = win
        NSApp.mainMenu = main
    }
}
