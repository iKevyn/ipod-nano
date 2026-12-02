import Foundation

/// Baixa do YouTube a faixa que bate com o Spotify (duração parecida) e grava
/// um .m4a AAC 256k com nome, artista, álbum e capa, do jeito que o iPod gosta.
enum Baixar {
    static let pasta: URL = {
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Nano")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    static func tool(_ name: String) -> String {
        for dir in ["/opt/homebrew/bin", "/usr/local/bin"] where FileManager.default.isExecutableFile(atPath: "\(dir)/\(name)") {
            return "\(dir)/\(name)"
        }
        return "/opt/homebrew/bin/\(name)"
    }

    @discardableResult
    static func run(_ exe: String, _ args: [String]) async -> (code: Int32, out: String) {
        await withCheckedContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = args
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
            p.environment = env
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            p.terminationHandler = { proc in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                cont.resume(returning: (proc.terminationStatus, String(decoding: data, as: UTF8.self)))
            }
            do { try p.run() } catch { cont.resume(returning: (-1, error.localizedDescription)) }
        }
    }

    static func arquivo(for t: SpotifyTrack) -> URL {
        let bad = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let name = "\(t.artist) - \(t.title)".components(separatedBy: bad).joined(separator: " ")
        return pasta.appendingPathComponent(String(name.prefix(150)) + ".m4a")
    }

    static func faixa(_ t: SpotifyTrack, etapa: @escaping @MainActor (String) -> Void) async throws -> URL {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("nano-\(t.id)")
        try? FileManager.default.removeItem(at: tmp)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        await etapa("baixando")
        let ytdlp = tool("yt-dlp")
        let base = ["--no-playlist", "--no-progress", "-f", "bestaudio[ext=m4a]/bestaudio",
                    "-o", tmp.appendingPathComponent("audio.%(ext)s").path]
        let artista = t.artist.components(separatedBy: ", ").first ?? t.artist
        let busca = "\(artista) \(t.title) audio"
        let seg = t.durationMs / 1000
        // 1º: entre os 6 primeiros resultados, o que tem a duração do Spotify (±8s)
        if seg > 0 {
            await run(ytdlp, base + ["--match-filter", "duration>=\(seg - 8) & duration<=\(seg + 8)",
                                     "--max-downloads", "1", "ytsearch6:\(busca)"])
        }
        var audio = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("audio.") }
        // 2º: o primeiro resultado mesmo
        if audio == nil {
            await run(ytdlp, base + ["ytsearch1:\(busca)"])
            audio = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)
                .first { $0.lastPathComponent.hasPrefix("audio.") }
        }
        guard let audio else { throw NanoError("Não achei essa música no YouTube") }

        await etapa("preparando")
        var capa: URL?
        if let c = t.cover, let (data, _) = try? await URLSession.shared.data(from: c) {
            let f = tmp.appendingPathComponent("capa.jpg")
            try? data.write(to: f)
            // 1000px JPEG: nítida no Mac e leve pro iPod (a de 1800 pesa ~1,4MB por faixa)
            await run("/usr/bin/sips", ["-s", "format", "jpeg", "-s", "formatOptions", "90",
                                        "-Z", "1000", f.path, "--out", f.path])
            capa = f
        }
        let out = arquivo(for: t)
        var args = ["-y", "-loglevel", "error", "-i", audio.path]
        if let capa { args += ["-i", capa.path, "-map", "0:a", "-map", "1:v", "-c:v", "copy",
                               "-disposition:v:0", "attached_pic"] }
        else { args += ["-map", "0:a"] }
        // m4a do YouTube já é AAC: só copia (recomprimir gerava chiado/artefato).
        // Outros formatos (opus): encoder da Apple, bem melhor que o aac do ffmpeg.
        if audio.pathExtension.lowercased() == "m4a" { args += ["-c:a", "copy"] }
        else { args += ["-c:a", "aac_at", "-b:a", "256k", "-ar", "44100"] }
        args += [
                 "-metadata", "title=\(t.title)", "-metadata", "artist=\(t.artist)",
                 "-metadata", "album_artist=\(t.albumArtist ?? artistaPrincipal(t))",
                 "-metadata", "album=\(t.album)", "-metadata", "date=\(t.year)",
                 "-metadata", "comment=spotify:\(t.id)",
                 "-metadata", "track=\(t.trackNumber > 0 ? "\(t.trackNumber)/\(t.trackTotal)" : "")",
                 "-metadata", "disc=\(t.trackNumber > 0 ? "1/1" : "")",
                 "-movflags", "+faststart", out.path]
        let r = await run(tool("ffmpeg"), args)
        guard r.code == 0, FileManager.default.fileExists(atPath: out.path) else {
            throw NanoError("Não consegui converter (\(r.out.prefix(80)))")
        }
        return out
    }

    private static func artistaPrincipal(_ t: SpotifyTrack) -> String {
        t.artist.components(separatedBy: ", ").first ?? t.artist
    }
}
