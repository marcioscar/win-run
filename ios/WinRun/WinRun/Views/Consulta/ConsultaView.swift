import SwiftUI
import SwiftData
import UIKit

/// O que a consulta encontrou (da pesquisa com IA ou de um vinho que já está na adega).
struct ResultadoConsulta {
    var nome: String
    var produtor: String
    var safra: Int?
    var tipo: WineType
    var uva: String
    var origem: String
    var classificacao: String
    var precoMedio: Double?
    var precoResumo: String
    var pontuacoes: String
    var avaliacoes: [ExpertReview]
    var dica: String
    var imagem: Data?
    var codigo: String?
    /// pesquisa completa (para cadastrar se comprar)
    var rotulo: RotuloLido?
    /// veio dos dados salvos na adega (sem pesquisa nova)
    var daAdega: Bool

    var nomeCompleto: String { safra.map { "\(nome) \($0)" } ?? nome }

    init(_ r: RotuloLido, codigo: String?) {
        nome = r.nome; produtor = r.produtor; safra = r.safra
        tipo = WineType(rawValue: r.tipo) ?? .tinto
        uva = r.uva
        origem = [r.regiao, r.pais].filter { !$0.isEmpty }.joined(separator: ", ")
        classificacao = r.classificacao
        precoMedio = r.precoMedioBRL; precoResumo = r.precoResumo ?? ""
        pontuacoes = r.pontuacoes; avaliacoes = r.reviews
        dica = r.dicaCompra ?? ""
        self.codigo = codigo; rotulo = r; daAdega = false
    }

    init(_ w: Wine) {
        nome = w.name; produtor = w.producer; safra = w.vintage; tipo = w.wineType
        uva = w.grape
        origem = [w.region, w.country].filter { !$0.isEmpty }.joined(separator: ", ")
        classificacao = w.classification
        precoMedio = w.priceBRL; precoResumo = w.priceSummary
        pontuacoes = w.ratings; avaliacoes = w.reviews
        dica = ""
        imagem = w.bottleImage ?? w.photo
        codigo = w.barcode.isEmpty ? nil : w.barcode
        rotulo = nil; daAdega = true
    }
}

/// Aba "Consultar": na loja, saber o preço, se o vinho é bom e se você já tem ou já bebeu.
struct ConsultaView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Wine.name) private var vinhos: [Wine]

    @State private var texto = ""
    /// o preço digitado fica num objeto à parte: só o campo de preço se redesenha ao digitar
    @State private var precoLoja = PrecoDigitado()
    /// resultado da busca na adega e foto já decodificada (calculados uma vez, não a cada desenho)
    @State private var achadosAdega: [Wine] = []
    @State private var imagemResultado: UIImage?
    @State private var carregando: String?
    @State private var erro: String?
    @State private var resultado: ResultadoConsulta?
    @State private var buscandoFoto = false
    /// preço do Vivino Brasil, mostrado enquanto a IA ainda pesquisa
    @State private var precoRapido: OfertasBrasil?

    @State private var mostrandoCamera = false
    @State private var mostrandoLeitor = false
    @State private var vinhoAberto: Wine?
    @State private var confirmacao: String?
    @FocusState private var focoBusca: Bool

    private func atualizarAchados() {
        guard let r = resultado else { achadosAdega = []; return }
        achadosAdega = BuscaNaAdega.encontrar(nome: r.nome, produtor: r.produtor, codigo: r.codigo,
                                              extras: [r.uva, r.origem, r.classificacao], em: vinhos)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    entrada
                    if let carregando {
                        carregandoView(carregando)
                        if let precoRapido { precoRapidoView(precoRapido) }
                    }
                    if let erro {
                        Label(erro, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .cartaoVidro()
                    }
                    if let resultado, carregando == nil {
                        cabecalho(resultado)
                        adegaCartao(resultado)
                        valeAPena(resultado)
                        acoes(resultado)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.immediately)
            .fundoVinho()
            .navigationTitle("Consultar")
            .onChange(of: resultado?.nome) { atualizarAchados() }
            .onChange(of: resultado?.codigo) { atualizarAchados() }
            .onChange(of: vinhos.count) { atualizarAchados() }
            .onChange(of: resultado?.imagem) { _, dados in
                imagemResultado = dados.flatMap { UIImage(data: $0) }
            }
            .toolbar {
                if resultado != nil || erro != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Nova consulta", systemImage: "arrow.counterclockwise") { limpar() }
                    }
                }
            }
            .fullScreenCover(isPresented: $mostrandoCamera) {
                CameraPicker { imagem in
                    if let jpeg = imagem.jpegForStorage() { Task { await consultarFoto(jpeg) } }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $mostrandoLeitor) {
                LeitorCodigoBarrasSheet { codigo in Task { await consultarCodigo(codigo) } }
            }
            .navigationDestination(item: $vinhoAberto) { WineDetailView(wine: $0) }
        }
    }

    // MARK: - Entrada

    private var entrada: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                botaoGrande("Foto do rótulo", "camera.fill") { mostrandoCamera = true }
                    .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                botaoGrande("Código de barras", "barcode.viewfinder") { mostrandoLeitor = true }
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("ou digite o nome do vinho", text: $texto)
                    .focused($focoBusca)
                    .submitLabel(.search)
                    .onSubmit { Task { await consultarNome() } }
                if !texto.isEmpty {
                    Button("Buscar") { Task { await consultarNome() } }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Tema.vinhoEscuro)
                        .controlSize(.small)
                }
            }
            .padding(12)
            .background(Tema.vidroFume, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(carregando != nil)
    }

    private func botaoGrande(_ titulo: String, _ icone: String, acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            VStack(spacing: 8) {
                Image(systemName: icone).font(.title2)
                Text(titulo).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(Tema.vidroFume, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Tema.dourado)
    }

    private func carregandoView(_ mensagem: String) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            VStack(alignment: .leading, spacing: 2) {
                Text(mensagem).font(.subheadline.weight(.semibold))
                Text("A IA pesquisa preço, críticas e ficha na internet (30 s a 1 min).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .cartaoVidro()
    }

    /// preço real das lojas (Vivino Brasil) enquanto a IA termina — dá para comparar já com o preço da prateleira
    private func precoRapidoView(_ o: OfertasBrasil) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Preço no Brasil", systemImage: "tag")
                .font(.caption.weight(.semibold)).foregroundStyle(Tema.dourado)
            PrecoLojaView(preco: precoLoja, medio: o.mediana)
            Text(o.resumo).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cartaoVidro()
    }

    // MARK: - Resultado

    private func cabecalho(_ r: ResultadoConsulta) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Group {
                if let imagem = imagemResultado {
                    Image(uiImage: imagem).resizable().scaledToFit()
                } else if buscandoFoto {
                    ProgressView()
                } else {
                    Image(systemName: "wineglass.fill").font(.system(size: 44)).foregroundStyle(r.tipo.color)
                }
            }
            .frame(width: 86, height: 210)

            VStack(alignment: .leading, spacing: 6) {
                Text(r.nomeCompleto).font(.title3.weight(.bold))
                if !r.produtor.isEmpty { Text(r.produtor).font(.subheadline).foregroundStyle(.secondary) }
                WineTypeBadge(type: r.tipo)
                if !r.origem.isEmpty { Label(r.origem, systemImage: "globe.europe.africa").font(.footnote) }
                if !r.uva.isEmpty { Label(r.uva, systemImage: "leaf").font(.footnote) }
                if !r.classificacao.isEmpty { Label(r.classificacao, systemImage: "seal").font(.footnote) }
                if r.daAdega {
                    Label("Dados salvos na sua adega", systemImage: "archivebox")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cartaoVidro()
    }

    @ViewBuilder
    private func adegaCartao(_ r: ResultadoConsulta) -> some View {
        let achados = achadosAdega
        VStack(alignment: .leading, spacing: 10) {
            Label("Na sua adega", systemImage: "square.grid.3x3.fill")
                .font(.caption.weight(.semibold)).foregroundStyle(Tema.dourado)
            if achados.isEmpty {
                Text("Você ainda não tem nem registrou este vinho.")
                    .font(.subheadline)
            }
            ForEach(achados) { w in
                Button { vinhoAberto = w } label: {
                    HStack(alignment: .top, spacing: 10) {
                        WineThumbnail(wine: w, size: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(w.displayName).font(.subheadline.weight(.semibold))
                            if w.vintage != nil, r.safra != nil, w.vintage != r.safra {
                                Text("Outra safra (\(w.vintage!))").font(.caption).foregroundStyle(.orange)
                            }
                            Text(situacao(w)).font(.caption).foregroundStyle(.secondary)
                            if let ultima = w.tastings.max(by: { $0.date < $1.date }) {
                                HStack(spacing: 6) {
                                    StarsLabel(rating: Double(ultima.rating), size: 10)
                                    Text("bebido em \(ultima.date.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cartaoVidro()
    }

    private func situacao(_ w: Wine) -> String {
        if w.bottles > 0 {
            let lugares = w.placements.map(\.label).sorted()
            let onde = lugares.isEmpty ? "" : " · " + lugares.prefix(2).joined(separator: ", ") + (lugares.count > 2 ? "…" : "")
            return "Você tem \(w.bottles) garrafa\(w.bottles == 1 ? "" : "s")" + onde
        }
        return w.tastings.isEmpty ? "Cadastrado, sem garrafas" : "Já bebeu (acabaram as garrafas)"
    }

    private func valeAPena(_ r: ResultadoConsulta) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Vale a pena?", systemImage: "hand.thumbsup")
                .font(.caption.weight(.semibold)).foregroundStyle(Tema.dourado)

            // preço da loja × preço médio (subview própria: digitar não redesenha a tela toda)
            PrecoLojaView(preco: precoLoja, medio: r.precoMedio)
            if !r.precoResumo.isEmpty {
                Text(r.precoResumo).font(.caption).foregroundStyle(.secondary)
            }

            if !r.avaliacoes.isEmpty || !r.pontuacoes.isEmpty {
                Divider()
                ForEach(r.avaliacoes.prefix(4), id: \.self) { a in
                    HStack(alignment: .firstTextBaseline) {
                        Text(a.critic).font(.subheadline)
                        Spacer()
                        if !a.score.isEmpty {
                            Text(a.score).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Tema.estrela)
                        }
                    }
                }
                if r.avaliacoes.isEmpty { Text(r.pontuacoes).font(.subheadline) }
            }

            if !r.dica.isEmpty {
                Divider()
                Label {
                    Text(r.dica).font(.subheadline)
                } icon: {
                    Image(systemName: "lightbulb").foregroundStyle(Tema.dourado)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cartaoVidro()
    }

    @ViewBuilder
    private func acoes(_ r: ResultadoConsulta) -> some View {
        let mesmo = achadosAdega.first { $0.vintage == r.safra || r.safra == nil }
        VStack(spacing: 10) {
            if let mesmo {
                Button {
                    mesmo.bottles += 1
                    try? context.save()
                    confirmacao = "Somada 1 garrafa ao \(mesmo.displayName). Agora são \(mesmo.bottles)."
                } label: {
                    Label("Comprei! Somar 1 garrafa", systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Tema.vinhoEscuro)
            } else if let rotulo = r.rotulo {
                Button {
                    let w = Wine(name: rotulo.nome, producer: rotulo.produtor, vintage: rotulo.safra,
                                 wineType: WineType(rawValue: rotulo.tipo) ?? .tinto, grape: rotulo.uva,
                                 country: rotulo.pais, region: rotulo.regiao, bottles: 1)
                    context.insert(w)
                    w.aplicarPesquisa(rotulo)
                    w.bottleImage = r.imagem
                    w.barcode = r.codigo ?? ""
                    if let preco = Fmt.parsePrice(precoLoja.valor), preco > 0 { w.notes = "Comprado por \(Fmt.price(preco))." }
                    try? context.save()
                    vinhoAberto = w
                } label: {
                    Label("Comprei! Adicionar à adega", systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Tema.vinhoEscuro)
            }
            if r.daAdega {
                Button {
                    Task { await consultarNome(r.nome, produtor: r.produtor, safra: r.safra, codigo: r.codigo) }
                } label: {
                    Label("Pesquisar preço e críticas atuais", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            if let confirmacao {
                Label(confirmacao, systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(.green)
            }
        }
        .controlSize(.large)
    }

    // MARK: - Consultas

    private func consultarFoto(_ jpeg: Data) async {
        await executar("Lendo o rótulo e pesquisando…") {
            ResultadoConsulta(try await LeitorRotulo.ler(jpeg: jpeg), codigo: nil)
        }
    }

    private func consultarNome() async {
        let nome = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nome.isEmpty else { return }
        focoBusca = false
        await consultarNome(nome, produtor: "", safra: nil, codigo: nil)
    }

    private func consultarNome(_ nome: String, produtor: String, safra: Int?, codigo: String?) async {
        await executar("Pesquisando \(nome)…") {
            // primeiro o preço real no Vivino Brasil (grátis, poucos segundos): aparece enquanto a IA pesquisa o resto
            carregando = "Procurando o preço de \(nome)…"
            let ofertas = await PrecoVivino.buscar(nome: nome, produtor: produtor)
            precoRapido = ofertas
            carregando = "Pesquisando \(nome)…"
            return ResultadoConsulta(try await LeitorRotulo.pesquisar(nome: nome, produtor: produtor, safra: safra,
                                                                     vivinoConsultado: true, ofertasVivino: ofertas),
                                     codigo: codigo)
        }
    }

    private func consultarCodigo(_ codigo: String) async {
        limpar()
        // já está na adega? mostra na hora, sem gastar nada
        if let meu = vinhos.first(where: { $0.barcode == codigo }) {
            resultado = ResultadoConsulta(meu)
            // e confere o preço atual no Vivino Brasil (grátis), se o vinho tem a página do Vivino
            let paginas = meu.sources.filter { URL(string: $0).map(ImagemGarrafa.ehVivino) ?? false }
            if !paginas.isEmpty,
               let o = await PrecoVivino.buscar(nome: meu.name, produtor: meu.producer, extras: meu.palavrasExtras,
                                                candidatas: paginas),
               resultado?.nome == meu.name {
                resultado?.precoMedio = o.mediana
                resultado?.precoResumo = o.resumo
            }
            return
        }
        carregando = "Consultando o código…"
        guard let produto = await OpenFoodFacts.buscar(codigo: codigo), !produto.nome.isEmpty || !produto.marca.isEmpty else {
            carregando = nil
            erro = "O código \(codigo) não está na base aberta. Fotografe o rótulo ou digite o nome."
            return
        }
        let nome = produto.nome.isEmpty ? produto.marca : produto.nome
        await consultarNome(nome, produtor: produto.marca, safra: nil, codigo: codigo)
    }

    /// Roda a pesquisa, mostra o resultado e busca a foto oficial da garrafa em seguida.
    private func executar(_ mensagem: String, _ pesquisa: () async throws -> ResultadoConsulta) async {
        erro = nil
        confirmacao = nil
        guard ChaveAnthropic.configurada else {
            erro = "Coloque sua chave da Anthropic em Ajustes para pesquisar."
            return
        }
        carregando = mensagem
        precoRapido = nil
        defer { carregando = nil; precoRapido = nil }
        do {
            var r = try await pesquisa()
            if r.imagem == nil, let vivo = resultado, vivo.nome == r.nome { r.imagem = vivo.imagem }
            resultado = r
            if r.imagem == nil, let rotulo = r.rotulo {
                buscandoFoto = true
                Task {
                    defer { buscandoFoto = false }
                    let foto = await ImagemGarrafa.buscar(nome: rotulo.nome, produtor: rotulo.produtor,
                                                          extras: [rotulo.uva, rotulo.regiao, rotulo.pais],
                                                          paginaComFoto: rotulo.paginaComFoto,
                                                          outrasPaginas: rotulo.paginasParaFoto)
                    if let foto, resultado?.nome == rotulo.nome { resultado?.imagem = foto }
                }
            }
        } catch {
            self.erro = error.localizedDescription
        }
    }

    private func limpar() {
        resultado = nil
        erro = nil
        confirmacao = nil
        precoRapido = nil
        precoLoja.valor = ""
    }
}

private extension View {
    /// cartão de vidro fumê (como as listas e a adega)
    func cartaoVidro() -> some View {
        padding(16)
            .background(Tema.vidroFume, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }
}

/// Preço digitado na loja (objeto observável: só quem lê `valor` se redesenha).
@Observable
final class PrecoDigitado {
    var valor = ""
}

/// Campo "Preço na loja" com a comparação ao preço médio. Tem botão OK no teclado.
private struct PrecoLojaView: View {
    @Bindable var preco: PrecoDigitado
    let medio: Double?
    @FocusState private var foco: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Preço na loja").font(.subheadline)
                Spacer()
                TextField("R$", text: $preco.valor)
                    .keyboardType(.decimalPad)
                    .focused($foco)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 110)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
            if let medio {
                LabeledContent("Preço médio no Brasil", value: "≈ \(Fmt.price(medio))").font(.subheadline)
                if let loja = Fmt.parsePrice(preco.valor), loja > 0 { comparacao(loja: loja, medio: medio) }
            }
        }
        .toolbar {
            if foco {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { foco = false }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func comparacao(loja: Double, medio: Double) -> some View {
        let diferenca = loja - medio
        let pct = medio > 0 ? diferenca / medio * 100 : 0
        let barato = diferenca < -0.5
        let caro = pct > 10
        let texto = abs(pct) < 3 ? "No preço médio do mercado"
            : (barato ? "\(Fmt.price(-diferenca)) abaixo da média (\(Int(-pct.rounded()))% mais barato)"
                      : "\(Fmt.price(diferenca)) acima da média (\(Int(pct.rounded()))% mais caro)")
        return Label(texto, systemImage: barato ? "arrow.down.circle.fill" : (caro ? "arrow.up.circle.fill" : "equal.circle.fill"))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(barato ? .green : (caro ? .orange : .secondary))
    }
}
