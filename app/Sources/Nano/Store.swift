import Foundation
import AppKit

struct Pedido: Identifiable, Equatable {
    enum Etapa: Equatable { case fila, lendo, baixando, preparando, pronto, erro(String) }
    let id: String            // id da faixa no Spotify, ou caminho do arquivo local
    var title: String
    var artist: String
    var cover: URL?
    var etapa: Etapa
    var local: URL? = nil
    var playlist: String = Musica.playlist
    var album: AlbumInfo? = nil
    var faixa = 0
}

@MainActor
final class Store: ObservableObject {
    @Published var pedidos: [Pedido] = []
    @Published var noNano: [NanoSong] = []
    @Published var ipod: String?
    @Published var aviso: String?
    @Published var busca = ""

    private var rodando = 0
    private let simultaneos = 3
    private var timer: Timer?

    init() {
        ipod = IPod.conectado()
        if ipod != nil { Self.ligarFinderDevices() }
        // a janela precisa aparecer antes do AppleScript: se o macOS pedir
        // permissão de Automação, o prompt tem que estar na tela pra ser aceito
        Task { @MainActor [weak self] in
            self?.recarregar()
            self?.ipod = IPod.conectado()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let agora = IPod.conectado()
                if agora != self.ipod {
                    // o serviço que mostra o iPod no Finder às vezes fica parado
                    if agora != nil { Self.ligarFinderDevices() }
                    self.ipod = agora
                }
            }
        }
    }

    static func ligarFinderDevices() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = ["kickstart", "gui/\(getuid())/com.apple.AMPDevicesAgent"]
        try? p.run()
    }

    var ativos: [Pedido] { pedidos.filter { $0.etapa != .pronto } }
    var filtradas: [NanoSong] {
        let b = busca.trimmingCharacters(in: .whitespaces).lowercased()
        guard !b.isEmpty else { return noNano }
        return noNano.filter { $0.title.lowercased().contains(b) || $0.artist.lowercased().contains(b) }
    }
    var duracaoTotal: String {
        let s = noNano.reduce(0) { $0 + $1.seconds }
        return s >= 3600 ? "\(s / 3600)h\(String(format: "%02d", s % 3600 / 60))" : "\(s / 60) min"
    }

    func recarregar() {
        do { noNano = try Musica.musicas(); aviso = nil }
        catch { aviso = error.localizedDescription }
    }

    // MARK: entrada

    /// Texto colado: links do Spotify (faixas, álbuns, playlists).
    func colar(_ texto: String) {
        let refs = Spotify.refs(in: texto)
        guard !refs.isEmpty else {
            aviso = "Não achei link do Spotify aí. No Spotify: seleciona as músicas, ⌘C e cola aqui."
            return
        }
        aviso = nil
        Task {
            for ref in refs {
                do {
                    let (nome, ids, album) = try await Spotify.expand(ref)
                    let playlist: String
                    if case .playlist = ref, let nome, !nome.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        playlist = nome
                    } else {
                        playlist = Musica.playlist
                    }
                    for (n, id) in ids.enumerated() { enfileirar(id, playlist: playlist, album: album, faixa: n + 1) }
                } catch {
                    aviso = error.localizedDescription
                }
            }
        }
    }

    func colarDaAreaDeTransferencia() {
        guard let s = NSPasteboard.general.string(forType: .string) else {
            aviso = "A área de transferência está vazia"
            return
        }
        colar(s)
    }

    func tocandoAgora() {
        guard let id = Spotify.nowPlayingID() else {
            aviso = "Nada tocando no Spotify agora"
            return
        }
        enfileirar(id, playlist: Musica.playlist)
    }

    /// Arquivos de áudio arrastados: vão direto pro Música.
    func arquivos(_ urls: [URL]) {
        let ok = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "alac"]
        for u in urls where ok.contains(u.pathExtension.lowercased()) {
            do {
                try Musica.adicionar(u)
                pedidos.insert(Pedido(id: u.path, title: u.deletingPathExtension().lastPathComponent,
                                      artist: "do Mac", cover: nil, etapa: .pronto, local: u), at: 0)
            } catch { aviso = error.localizedDescription }
        }
        recarregar()
    }

    private func enfileirar(_ id: String, playlist: String, album: AlbumInfo? = nil, faixa: Int = 0) {
        if let i = pedidos.firstIndex(where: { $0.id == id }) {
            if case .erro = pedidos[i].etapa {
                pedidos[i].playlist = playlist
                pedidos[i].etapa = .fila
                proximo()
            }
            return
        }
        pedidos.append(Pedido(id: id, title: "Lendo do Spotify…", artist: "", cover: nil, etapa: .fila,
                              playlist: playlist, album: album, faixa: faixa))
        proximo()
    }

    func tentarDeNovo(_ p: Pedido) {
        guard let i = pedidos.firstIndex(of: p) else { return }
        pedidos[i].etapa = .fila
        proximo()
    }

    func limparProntos() { pedidos.removeAll { $0.etapa == .pronto } }

    // MARK: fila

    private func set(_ id: String, _ f: (inout Pedido) -> Void) {
        if let i = pedidos.firstIndex(where: { $0.id == id }) { f(&pedidos[i]) }
    }

    private func proximo() {
        while rodando < simultaneos, let p = pedidos.first(where: { $0.etapa == .fila }) {
            rodando += 1
            set(p.id) { $0.etapa = .lendo }
            Task { await processar(p.id); rodando -= 1; proximo() }
        }
    }

    private func processar(_ id: String) async {
        let pedido = pedidos.first(where: { $0.id == id })
        let playlist = pedido?.playlist ?? Musica.playlist
        do {
            var t = try await Spotify.track(id)
            if let a = pedido?.album {
                t.album = a.name
                t.albumArtist = a.artist
                if let c = a.cover { t.cover = c }
                t.trackNumber = pedido?.faixa ?? 0
                t.trackTotal = a.total
            }
            set(id) { $0.title = t.title; $0.artist = t.artist; $0.cover = t.cover }
            // já está no Nano? não baixa de novo
            if noNano.contains(where: { $0.title == t.title && $0.artist == t.artist }) {
                // garante que também está na playlist correta do Spotify
                if playlist != Musica.playlist, let loc = (try? Musica.localizacao(titulo: t.title, artista: t.artist)) ?? nil {
                    try? Musica.adicionar(URL(fileURLWithPath: loc), na: playlist)
                }
                set(id) { $0.etapa = .pronto }
                return
            }
            let arquivo = Baixar.arquivo(for: t)
            let file = FileManager.default.fileExists(atPath: arquivo.path)
                ? arquivo
                : try await Baixar.faixa(t) { [weak self] e in
                    self?.set(id) { $0.etapa = e == "baixando" ? .baixando : .preparando }
                }
            try Musica.adicionar(file, na: playlist)
            // o Música copiou pra biblioteca? então o .m4a baixado é só sobra
            if let guardado = (try? Musica.localizacao(titulo: t.title, artista: t.artist)) ?? nil,
               URL(fileURLWithPath: guardado).standardizedFileURL != file.standardizedFileURL {
                try? FileManager.default.removeItem(at: file)
            }
            set(id) { $0.etapa = .pronto }
            recarregar()
        } catch {
            set(id) { $0.etapa = .erro(error.localizedDescription) }
        }
    }

    func remover(_ s: NanoSong) {
        do { try Musica.remover(s); recarregar() }
        catch { aviso = error.localizedDescription }
    }

    /// Abre o Finder (o iPod aparece na barra lateral, em Locais).
    func abrirFinder() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
    }
}
