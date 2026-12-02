import Foundation
import AppKit

/// O que o Spotify sabe de uma faixa, lido das páginas públicas (sem login, sem API).
struct SpotifyTrack: Equatable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var year: String
    var durationMs: Int
    var cover: URL?
    var albumArtist: String? = nil
    var trackNumber = 0, trackTotal = 0
}

/// Álbum inteiro: tudo que deixa as faixas agrupadas e bonitas no iPod.
struct AlbumInfo: Equatable {
    let name: String
    let artist: String
    let cover: URL?
    let total: Int
}

enum SpotifyRef: Equatable {
    case track(String), album(String), playlist(String)
}

enum Spotify {
    private static let ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// Links copiados do Spotify (⌘A ⌘C numa playlist dá um por linha) ou spotify:track:...
    static func refs(in text: String) -> [SpotifyRef] {
        let pattern = #"(?:open\.spotify\.com/(?:intl-[a-z]+/)?|spotify:)(track|album|playlist)[/:]([A-Za-z0-9]{22})"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var out: [SpotifyRef] = []
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let kind = ns.substring(with: m.range(at: 1)), id = ns.substring(with: m.range(at: 2))
            let ref: SpotifyRef = kind == "track" ? .track(id) : kind == "album" ? .album(id) : .playlist(id)
            if !out.contains(ref) { out.append(ref) }
        }
        return out
    }

    /// simples = UA mínimo: com UA de navegador completo o Spotify manda o
    /// player web sem as meta tags (onde está o nome do álbum).
    private static func page(_ url: String, simples: Bool = false) async throws -> String {
        var req = URLRequest(url: URL(string: url)!)
        req.setValue(simples ? "Mozilla/5.0" : ua, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        let (data, _) = try await URLSession.shared.data(for: req)
        return String(decoding: data, as: UTF8.self)
    }

    private static func entity(_ kind: String, _ id: String) async throws -> [String: Any] {
        let html = try await page("https://open.spotify.com/embed/\(kind)/\(id)")
        guard let start = html.range(of: #"<script id="__NEXT_DATA__" type="application/json">"#),
              let end = html.range(of: "</script>", range: start.upperBound..<html.endIndex),
              let json = try JSONSerialization.jsonObject(
                  with: Data(html[start.upperBound..<end.lowerBound].utf8)) as? [String: Any],
              let props = json["props"] as? [String: Any],
              let pp = props["pageProps"] as? [String: Any],
              let state = pp["state"] as? [String: Any],
              let data = state["data"] as? [String: Any],
              let entity = data["entity"] as? [String: Any]
        else { throw NanoError("O Spotify não respondeu esse link") }
        return entity
    }

    /// IDs das faixas de um álbum/playlist (+ nome dele).
    static func expand(_ ref: SpotifyRef) async throws -> (name: String?, ids: [String], album: AlbumInfo?) {
        switch ref {
        case .track(let id): return (nil, [id], nil)
        case .album(let id), .playlist(let id):
            let kind: String = { if case .album = ref { return "album" } else { return "playlist" } }()
            let e = try await entity(kind, id)
            let list = (e["trackList"] as? [[String: Any]]) ?? []
            let ids = list.compactMap { ($0["uri"] as? String)?.components(separatedBy: ":").last }
                .filter { $0.count == 22 }
            var album: AlbumInfo?
            if case .album = ref {
                let images = ((e["visualIdentity"] as? [String: Any])?["image"] as? [[String: Any]]) ?? []
                let biggest = images.max { ($0["maxWidth"] as? Int ?? 0) < ($1["maxWidth"] as? Int ?? 0) }
                album = AlbumInfo(name: limpo((e["name"] as? String) ?? ""),
                                  artist: (e["subtitle"] as? String)?.components(separatedBy: ", ").first ?? "",
                                  cover: capaGrande(biggest?["url"] as? String),
                                  total: ids.count)
            }
            return (e["name"] as? String, ids, album)
        }
    }

    /// A capa 640px do embed tem uma versão 1800px no mesmo hash.
    static func capaGrande(_ url: String?) -> URL? {
        guard let url, let r = url.range(of: "ab67616d") else { return url.flatMap(URL.init(string:)) }
        let hash = url[r.lowerBound...].dropFirst(16)
        return URL(string: "https://i.scdn.co/image/ab67616d000082c1" + hash)
    }

    /// Tira "- Remastered 2009", "(2012 Remaster)", "(US Release)"… do nome.
    static func limpo(_ s: String) -> String {
        var t = s
        let padroes = [
            #"\s+-\s+(\d{4}\s+)?(Digital\s+)?Remaster(ed)?(\s+\d{4})?(\s+Version)?$"#,
            #"\s+[\(\[](\d{4}\s+)?(Digital\s+)?Remaster(ed)?(\s+\d{4})?(\s+Version)?[\)\]]$"#,
            #"\s+[\(\[]US Release[\)\]]$"#,
        ]
        for p in padroes { t = t.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive]) }
        return t.trimmingCharacters(in: .whitespaces)
    }

    static func track(_ id: String) async throws -> SpotifyTrack {
        let e = try await entity("track", id)
        let artists = ((e["artists"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
        let images = ((e["visualIdentity"] as? [String: Any])?["image"] as? [[String: Any]]) ?? []
        let biggest = images.max { ($0["maxWidth"] as? Int ?? 0) < ($1["maxWidth"] as? Int ?? 0) }
        var t = SpotifyTrack(
            id: id,
            title: limpo((e["name"] as? String) ?? (e["title"] as? String) ?? "Sem nome"),
            artist: artists.joined(separator: ", "),
            album: "",
            year: String(((e["releaseDate"] as? [String: Any])?["isoString"] as? String ?? "").prefix(4)),
            durationMs: (e["duration"] as? Int) ?? 0,
            cover: (biggest?["url"] as? String).flatMap(URL.init(string:)))
        // nome do álbum: só a página normal tem ("Artista · Álbum · Song · 1976")
        if let html = try? await page("https://open.spotify.com/track/\(id)", simples: true),
           let r = html.range(of: #"<meta property="og:description" content=""#),
           let end = html.range(of: "\"", range: r.upperBound..<html.endIndex) {
            let parts = html[r.upperBound..<end.lowerBound]
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&#x27;", with: "'")
                .components(separatedBy: " · ")
            if parts.count >= 4 { t.album = parts[1]; if t.year.isEmpty { t.year = parts.last ?? "" } }
        }
        if t.album.isEmpty { t.album = t.title }
        return t
    }

    /// Faixa tocando agora no Spotify do Mac.
    static func nowPlayingID() -> String? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
        else { return nil }
        let out = NSAppleScript(source: "tell application \"Spotify\" to id of current track")?
            .executeAndReturnError(nil).stringValue
        return out?.components(separatedBy: ":").last.flatMap { $0.count == 22 ? $0 : nil }
    }
}

struct NanoError: LocalizedError {
    let msg: String
    init(_ m: String) { msg = m }
    var errorDescription: String? { msg }
}
