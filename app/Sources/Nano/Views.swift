import SwiftUI
import UniformTypeIdentifiers

extension Color {
    static let rosa = Color(red: 0.95, green: 0.45, blue: 0.64)
    static let rosaClaro = Color.rosa.opacity(0.14)
    static let rosaForte = Color(red: 0.82, green: 0.29, blue: 0.49)
}

final class Flag: ObservableObject { @Published var on = false }

enum Aba: Hashable { case tudo, adicionar, biblioteca }
enum Ordem: Hashable { case recente, az, artista }

final class UIState: ObservableObject {
    @Published var aba: Aba = .tudo
    @Published var ordem: Ordem = .recente
    @Published var aberta = false
    @Published var importando = false
}

// MARK: - raiz

struct RootView: View {
    @ObservedObject var store: Store
    /// só pro snapshot em PNG: o ImageRenderer não desenha dentro de ScrollView
    var semRolagem = false
    @StateObject private var drop = Flag()
    @StateObject private var ui = UIState()

    private var mostraAdd: Bool { ui.aba != .biblioteca }
    private var mostraLista: Bool { ui.aba != .adicionar }

    @ViewBuilder private var conteudo: some View {
        VStack(spacing: 8) {
            if mostraAdd {
                AddCard(store: store, dropping: drop.on, importando: $ui.importando)
                if !store.pedidos.isEmpty {
                    Fila(store: store, aberta: $ui.aberta)
                }
            }
            if mostraLista {
                Busca(store: store)
                Filtros(ordem: $ui.ordem)
                Lista(store: store, ordem: ui.ordem)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    var body: some View {
        ZStack {
            Fundo()

            VStack(spacing: 0) {
                BarraTopo(store: store)
                Hero(store: store)
                Abas(aba: $ui.aba, pedidos: store.pedidos.count, musicas: store.noNano.count)

                if let a = store.aviso {
                    Aviso(texto: a) { store.aviso = nil }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                }

                if semRolagem {
                    conteudo
                } else {
                    ScrollView { conteudo }
                        .scrollIndicators(.never)
                }

                Dock(store: store)
            }
        }
        .frame(minWidth: 400, minHeight: 560)
        .tint(.rosa)
        .fileImporter(isPresented: $ui.importando,
                      allowedContentTypes: [.audio],
                      allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { store.arquivos(urls) }
        }
        .onDrop(of: [.fileURL], isTargeted: Binding(get: { drop.on }, set: { drop.on = $0 })) { items in
            for item in items {
                _ = item.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { MainActor.assumeIsolated { store.arquivos([url]) } }
                }
            }
            return true
        }
    }
}

// MARK: - fundo

struct Fundo: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            Circle().fill(Color.rosa.opacity(scheme == .dark ? 0.20 : 0.30))
                .frame(width: 340, height: 340).blur(radius: 90)
                .offset(x: -150, y: -240)
            Circle().fill(Color(red: 0.45, green: 0.55, blue: 1).opacity(scheme == .dark ? 0.15 : 0.22))
                .frame(width: 320, height: 320).blur(radius: 100)
                .offset(x: 180, y: -170)
            Circle().fill(Color(red: 1, green: 0.72, blue: 0.50).opacity(scheme == .dark ? 0.09 : 0.18))
                .frame(width: 330, height: 330).blur(radius: 110)
                .offset(x: 150, y: 280)
        }
        .ignoresSafeArea()
    }
}

// MARK: - topo

struct NanoShape: View {
    var size: CGFloat = 30
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.66, blue: 0.78), .rosa, .rosaForte],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            VStack(spacing: size * 0.08) {
                RoundedRectangle(cornerRadius: size * 0.06, style: .continuous)
                    .fill(.white.opacity(0.95))
                    .frame(width: size * 0.38, height: size * 0.58)
                Circle().stroke(.white.opacity(0.9), lineWidth: max(1, size * 0.03))
                    .frame(width: size * 0.12, height: size * 0.12)
            }
        }
        .frame(width: size * 0.56, height: size)
        .shadow(color: Color.rosa.opacity(0.35), radius: size * 0.18, y: size * 0.08)
    }
}

struct BarraTopo: View {
    @ObservedObject var store: Store

    var body: some View {
        HStack(spacing: 6) {
            Spacer()
            HStack(spacing: 5) {
                Circle()
                    .fill(store.ipod == nil ? Color.secondary.opacity(0.5) : Color.green)
                    .frame(width: 5, height: 5)
                Text(store.ipod == nil ? "desconectado" : "conectado")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(Capsule().fill(.ultraThinMaterial))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))

            BotaoIcone(sistema: "arrow.clockwise", ajuda: "Recarregar do app Música") {
                store.recarregar()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .frame(height: 36)
    }
}

struct BotaoIcone: View {
    let sistema: String
    var ajuda: String = ""
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            Image(systemName: sistema)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(.ultraThinMaterial))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .help(ajuda)
    }
}

struct Hero: View {
    @ObservedObject var store: Store

    var body: some View {
        HStack(spacing: 9) {
            NanoShape(size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Nano").font(.system(size: 16, weight: .semibold))
                Text("\(store.noNano.count) músicas · \(store.duracaoTotal)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 9)
    }
}

struct Abas: View {
    @Binding var aba: Aba
    let pedidos: Int
    let musicas: Int

    var body: some View {
        HStack(spacing: 2) {
            item(.tudo, "Tudo", nil)
            item(.adicionar, "Adicionar", pedidos > 0 ? pedidos : nil)
            item(.biblioteca, "No Nano", musicas > 0 ? musicas : nil)
        }
        .padding(3)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private func item(_ valor: Aba, _ titulo: String, _ n: Int?) -> some View {
        let on = aba == valor
        return Button {
            withAnimation(.snappy(duration: 0.22)) { aba = valor }
        } label: {
            HStack(spacing: 4) {
                Text(titulo).font(.system(size: 11, weight: on ? .semibold : .medium))
                if let n {
                    Text("\(n)")
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(on ? Color.rosa.opacity(0.18) : Color.primary.opacity(0.06)))
                        .foregroundStyle(on ? Color.rosaForte : Color.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 23)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(on ? Color.primary : Color.secondary)
        .background {
            if on {
                Capsule().fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
            }
        }
    }
}

struct Aviso: View {
    let texto: String
    let fechar: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 11)).foregroundStyle(Color.rosa)
            Text(texto)
                .font(.system(size: 10.5))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: fechar) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.rosa.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.rosa.opacity(0.18), lineWidth: 0.5))
    }
}

// MARK: - adicionar

struct AddCard: View {
    @ObservedObject var store: Store
    let dropping: Bool
    @Binding var importando: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.rosa.opacity(0.15))
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rosaForte)
                }
                .frame(width: 30, height: 30)
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.rosa.opacity(0.22), lineWidth: 0.5))

                VStack(alignment: .leading, spacing: 1) {
                    Text(dropping ? "Solta aqui" : "Cole ou arraste músicas")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Spotify, link de playlist ou arquivos do Mac.")
                        .font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)

                Text("⌘V")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.05)))

                Button { store.colarDaAreaDeTransferencia() } label: {
                    Text("Colar")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 26)
                        .background(Capsule().fill(LinearGradient(colors: [Color(red: 1, green: 0.66, blue: 0.78), .rosa],
                                                                 startPoint: .top, endPoint: .bottom)))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                        .shadow(color: Color.rosa.opacity(0.35), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                .help("Colar do Spotify (⌘V)")
            }

            HStack(spacing: 5) {
                PillBotao(titulo: "Tocando agora", sistema: "music.note") { store.tocandoAgora() }
                PillBotao(titulo: "Arquivos", sistema: "arrow.down.doc") { importando = true }
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.ultraThinMaterial))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(dropping ? Color.rosa : Color.primary.opacity(0.07), lineWidth: dropping ? 1.5 : 0.5)
        )
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(dropping ? Color.rosa.opacity(0.10) : .clear)
        )
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}

struct PillBotao: View {
    let titulo: String
    var sistema: String? = nil
    var proeminente = false
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            HStack(spacing: 4) {
                if let sistema {
                    Image(systemName: sistema).font(.system(size: 10, weight: .semibold))
                }
                Text(titulo).font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(proeminente ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 23)
            .background(Capsule().fill(proeminente ? AnyShapeStyle(Color.rosa) : AnyShapeStyle(.ultraThinMaterial)))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(proeminente ? 0 : 0.07), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - fila

struct Fila: View {
    @ObservedObject var store: Store
    @Binding var aberta: Bool

    private var prontos: Int { store.pedidos.filter { $0.etapa == .pronto }.count }
    private var ativo: Pedido? { store.ativos.first }

    var body: some View {
        VStack(spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.2)) { aberta.toggle() }
            } label: {
                HStack(spacing: 8) {
                    if ativo != nil {
                        ProgressView().controlSize(.mini).frame(width: 14)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13)).foregroundStyle(.green)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(ativo?.title ?? "Tudo pronto")
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                        Text(subtitulo)
                            .font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)

                    Text("\(prontos)/\(store.pedidos.count)")
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundStyle(.secondary)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(aberta ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if aberta {
                VStack(spacing: 2) {
                    ForEach(store.pedidos) { p in
                        PedidoLinha(store: store, p: p)
                    }
                }
                .padding(.top, 4)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.5)
                }
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
    }

    private var subtitulo: String {
        guard let a = ativo else { return "\(prontos) música\(prontos == 1 ? "" : "s") no Nano" }
        let etapa: String
        switch a.etapa {
        case .fila: etapa = "na fila"
        case .lendo: etapa = "lendo do Spotify"
        case .baixando: etapa = "baixando"
        case .preparando: etapa = "pondo capa"
        case .pronto: etapa = "pronto"
        case .erro(let m): etapa = m
        }
        let n = store.ativos.count
        return "\(etapa) · \(n) na fila"
    }
}

struct PedidoLinha: View {
    @ObservedObject var store: Store
    let p: Pedido

    var body: some View {
        HStack(spacing: 7) {
            CapaPedido(url: p.cover, titulo: p.title, size: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.title).font(.system(size: 10.5, weight: .medium)).lineLimit(1)
                if case .erro(let m) = p.etapa {
                    Text(m).font(.system(size: 9)).foregroundStyle(.red).lineLimit(1)
                } else if !p.artist.isEmpty {
                    let detalhe = p.playlist != Musica.playlist ? "\(p.artist) · \(p.playlist)" : p.artist
                    Text(detalhe).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)

            switch p.etapa {
            case .fila:
                Text("na fila").font(.system(size: 9)).foregroundStyle(.tertiary)
            case .lendo, .baixando, .preparando:
                HStack(spacing: 4) {
                    ProgressView().controlSize(.mini)
                    Text(rotulo).font(.system(size: 9)).foregroundStyle(.secondary)
                }
            case .pronto:
                Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(.green)
            case .erro:
                Button("De novo") { store.tentarDeNovo(p) }
                    .buttonStyle(.plain)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Color.rosa)
            }
        }
        .frame(height: 26)
    }

    private var rotulo: String {
        switch p.etapa {
        case .lendo: "lendo"
        case .baixando: "baixando"
        case .preparando: "pondo capa"
        default: ""
        }
    }
}

// MARK: - biblioteca

struct Busca: View {
    @ObservedObject var store: Store

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
            TextField("Buscar no Nano", text: $store.busca)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
            if !store.busca.isEmpty {
                Button { store.busca = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 10)).foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
    }
}

struct Filtros: View {
    @Binding var ordem: Ordem

    var body: some View {
        HStack(spacing: 4) {
            botao(.recente, "Tudo")
            botao(.az, "A–Z")
            botao(.artista, "Artista")
            Spacer()
        }
    }

    private func botao(_ valor: Ordem, _ titulo: String) -> some View {
        let on = ordem == valor
        return Button {
            withAnimation(.snappy(duration: 0.18)) { ordem = valor }
        } label: {
            Text(titulo)
                .font(.system(size: 10, weight: on ? .semibold : .medium))
                .foregroundStyle(on ? Color.rosaForte : Color.secondary)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(on ? Color.rosa.opacity(0.14) : Color.primary.opacity(0.04)))
        }
        .buttonStyle(.plain)
    }
}

struct Lista: View {
    @ObservedObject var store: Store
    let ordem: Ordem

    private var musicas: [NanoSong] {
        let base = store.filtradas
        switch ordem {
        case .recente:
            return base
        case .az:
            return base.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artista:
            return base.sorted {
                let a = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                if a == .orderedSame {
                    return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }
                return a == .orderedAscending
            }
        }
    }

    var body: some View {
        if musicas.isEmpty {
            VStack(spacing: 8) {
                NanoShape(size: 34).opacity(0.35)
                Text(store.busca.isEmpty
                     ? "Nada ainda. Cola umas músicas aí em cima."
                     : "Nada encontrado. Tenta outro nome.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 34)
        } else {
            LazyVStack(spacing: 1) {
                ForEach(musicas) { s in
                    SongLinha(store: store, song: s)
                }
            }
            .padding(.bottom, 4)
        }
    }
}

struct SongLinha: View {
    @ObservedObject var store: Store
    let song: NanoSong
    @StateObject private var hover = Flag()

    var body: some View {
        HStack(spacing: 8) {
            CapaMini(titulo: song.title)
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                Text(song.artist).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if hover.on {
                Button { store.remover(song) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)
                .help("Tirar do Nano")
            } else {
                Text(tempo(song.seconds))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 33)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(hover.on ? Color.primary.opacity(0.04) : .clear))
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .contextMenu {
            Button("Tirar do Nano", role: .destructive) { store.remover(song) }
        }
    }
}

// MARK: - capas

struct CapaMini: View {
    let titulo: String
    var size: CGFloat = 24

    static let paleta: [LinearGradient] = [
        LinearGradient(colors: [Color(red: 1.00, green: 0.62, blue: 0.75), Color(red: 0.76, green: 0.33, blue: 0.54)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.56, green: 0.70, blue: 1.00), Color(red: 0.29, green: 0.39, blue: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 1.00, green: 0.79, blue: 0.54), Color(red: 0.88, green: 0.44, blue: 0.23)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.55, green: 0.89, blue: 0.77), Color(red: 0.18, green: 0.61, blue: 0.49)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.78, green: 0.65, blue: 1.00), Color(red: 0.46, green: 0.33, blue: 0.79)], startPoint: .topLeading, endPoint: .bottomTrailing)
    ]

    private var indice: Int {
        let soma = titulo.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return abs(soma) % CapaMini.paleta.count
    }

    private var inicial: String {
        titulo.first.map { String($0).uppercased() } ?? "♪"
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(CapaMini.paleta[indice])
            Text(inicial)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.28), lineWidth: 0.5))
    }
}

struct CapaPedido: View {
    let url: URL?
    let titulo: String
    var size: CGFloat = 24

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    CapaMini(titulo: titulo, size: size)
                }
            } else {
                CapaMini(titulo: titulo, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

// MARK: - dock

struct Dock: View {
    @ObservedObject var store: Store

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(Color.rosa.opacity(0.15))
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.rosaForte)
            }
            .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 0) {
                Text(store.ipod == nil ? "Nano desconectado" : "Pronto pra sincronizar")
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                Text(store.ipod == nil ? "Conecte o cabo pra passar as músicas" : "O Finder aplica sozinho ao plugar")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            Button { store.abrirFinder() } label: {
                Text("Abrir Finder")
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 11).padding(.trailing, 5).padding(.vertical, 5)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        .padding(.horizontal, 12)
        .padding(.bottom, 11)
    }
}

// MARK: - util

func tempo(_ s: Int) -> String {
    String(format: "%d:%02d", s / 60, s % 60)
}
