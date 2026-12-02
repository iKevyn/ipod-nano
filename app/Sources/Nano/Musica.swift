import Foundation
import AppKit
import IOKit

/// O app Música guarda a playlist "Nano"; o Finder passa ela pro iPod quando pluga.
struct NanoSong: Identifiable, Equatable {
    let id: String      // persistent ID do Música
    let title: String
    let artist: String
    let seconds: Int
}

enum Musica {
    static let playlist = "Nano"

    @MainActor
    private static func script(_ src: String) throws -> NSAppleEventDescriptor {
        var err: NSDictionary?
        guard let s = NSAppleScript(source: src) else { throw NanoError("AppleScript inválido") }
        let r = s.executeAndReturnError(&err)
        if let err {
            let n = err[NSAppleScript.errorNumber] as? Int ?? 0
            if n == -1743 { throw NanoError("Libera o Nano em Ajustes → Privacidade → Automação → Música") }
            throw NanoError(err[NSAppleScript.errorMessage] as? String ?? "O Música não respondeu")
        }
        return r
    }

    private static func q(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static let garante = """
    if not (exists user playlist "\(playlist)") then make new user playlist with properties {name:"\(playlist)"}
    """

    @MainActor
    static func adicionar(_ file: URL, na playlistNome: String = playlist) throws {
        let nome = playlistNome.trimmingCharacters(in: .whitespacesAndNewlines)
        let alvo = nome.isEmpty ? playlist : nome
        _ = try script("""
        tell application "Music"
            if not (exists user playlist "\(q(alvo))") then make new user playlist with properties {name:"\(q(alvo))"}
            add (POSIX file "\(q(file.path))") to user playlist "\(q(alvo))"
            if "\(q(alvo))" is not "\(q(playlist))" then
                if not (exists user playlist "\(q(playlist))") then make new user playlist with properties {name:"\(q(playlist))"}
                add (POSIX file "\(q(file.path))") to user playlist "\(q(playlist))"
            end if
        end tell
        """)
    }

    @MainActor
    static func musicas() throws -> [NanoSong] {
        let sep = "\u{1F}", row = "\u{1E}"
        let r = try script("""
        tell application "Music"
            \(garante)
            set out to ""
            repeat with t in (tracks of user playlist "\(playlist)")
                set out to out & (persistent ID of t) & "\(sep)" & (name of t) & "\(sep)" & (artist of t) & "\(sep)" & ((duration of t) as integer) & "\(row)"
            end repeat
            return out
        end tell
        """)
        return (r.stringValue ?? "").components(separatedBy: row).compactMap { line in
            let p = line.components(separatedBy: sep)
            guard p.count == 4 else { return nil }
            return NanoSong(id: p[0], title: p[1], artist: p[2], seconds: Int(p[3]) ?? 0)
        }
    }

    /// Onde o Música guardou a faixa. Se for diferente do arquivo baixado,
    /// quer dizer que ele copiou pra biblioteca e o download pode ser apagado.
    @MainActor
    static func localizacao(titulo: String, artista: String) throws -> String? {
        let r = try script("""
        tell application "Music"
            set ts to (every track of library playlist 1 whose name is "\(q(titulo))" and artist is "\(q(artista))")
            if ts is {} then return ""
            try
                return POSIX path of (get location of item 1 of ts)
            on error
                return ""
            end try
        end tell
        """)
        let caminho = r.stringValue ?? ""
        return caminho.isEmpty ? nil : caminho
    }

    /// Tira da biblioteca (some do iPod no próximo sync) e manda o arquivo pro Lixo.
    @MainActor
    static func remover(_ song: NanoSong) throws {
        let r = try script("""
        tell application "Music"
            set ts to (every track of library playlist 1 whose persistent ID is "\(q(song.id))")
            if ts is {} then return ""
            set t to item 1 of ts
            set f to ""
            try
                set f to POSIX path of (get location of t)
            end try
            delete t
            return f
        end tell
        """)
        if let path = r.stringValue, !path.isEmpty {
            try? FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
        }
    }
}

/// iPod plugado no USB (lido do IORegistry, sem depender de montar disco).
enum IPod {
    static func conectado() -> String? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &it) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(it) }
        while true {
            let s = IOIteratorNext(it)
            if s == 0 { break }
            defer { IOObjectRelease(s) }
            if let n = IORegistryEntryCreateCFProperty(s, "USB Product Name" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String, n.lowercased().contains("ipod") {
                return n
            }
        }
        return nil
    }
}
