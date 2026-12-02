import SwiftUI
import SwiftData
import Charts
import MapKit

/// Aba "Estatísticas": a adega em números, gráficos e mapa.
struct EstatisticasView: View {
    @Query private var vinhos: [Wine]
    @Query(sort: \Tasting.date) private var degustacoes: [Tasting]

    enum Medida: String, CaseIterable, Identifiable {
        case garrafas = "Garrafas", rotulos = "Rótulos"
        var id: String { rawValue }
    }
    @State private var medida: Medida = .garrafas

    var body: some View {
        NavigationStack {
            ScrollView {
                if vinhos.isEmpty {
                    ContentUnavailableView("Sem dados ainda", systemImage: "chart.pie",
                                           description: Text("Cadastre vinhos para ver as estatísticas da sua adega."))
                        .padding(.top, 80)
                } else {
                    VStack(spacing: 16) {
                        Picker("Contar por", selection: $medida) {
                            ForEach(Medida.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)

                        resumo
                        porTipo
                        mapaPaises
                        barras("Por uva", icone: "leaf", dados: top(agrupar { $0.uvas }, 10))
                        teorAlcoolico
                        barras("Por região", icone: "map", dados: top(agrupar { [$0.region] }, 8))
                        safras
                        secaoDegustacoes
                        degustacoesPorMes
                        ultimasDegustacoes
                        melhores
                    }
                    .padding(16)
                }
            }
            .fundoVinho()
            .navigationTitle("Estatísticas")
            .navigationDestination(for: Wine.self) { WineDetailView(wine: $0) }
        }
    }

    // MARK: - Dados

    struct Item: Identifiable {
        let nome: String
        let valor: Int
        var id: String { nome }
    }

    /// vinhos considerados (por garrafas: só os que têm garrafas)
    private var base: [Wine] { medida == .garrafas ? vinhos.filter { $0.bottles > 0 } : vinhos }
    private func peso(_ w: Wine) -> Int { medida == .garrafas ? w.bottles : 1 }

    /// Soma por chave (sem diferenciar maiúsculas/acentos), do maior para o menor.
    private func agrupar(_ chaves: (Wine) -> [String]) -> [Item] {
        var soma: [String: (nome: String, valor: Int)] = [:]
        for w in base {
            for c in chaves(w) where !c.trimmingCharacters(in: .whitespaces).isEmpty {
                let k = c.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                soma[k, default: (c, 0)].valor += peso(w)
            }
        }
        return soma.values.map { Item(nome: $0.nome, valor: $0.valor) }
            .sorted { $0.valor == $1.valor ? $0.nome < $1.nome : $0.valor > $1.valor }
    }

    private func top(_ itens: [Item], _ n: Int) -> [Item] {
        guard itens.count > n else { return itens }
        let resto = itens.dropFirst(n - 1).reduce(0) { $0 + $1.valor }
        return Array(itens.prefix(n - 1)) + [Item(nome: "Outros", valor: resto)]
    }

    private var unidade: String { medida == .garrafas ? "garrafas" : "rótulos" }

    // MARK: - Resumo

    private var resumo: some View {
        let garrafas = vinhos.reduce(0) { $0 + $1.bottles }
        let valor = vinhos.reduce(0.0) { $0 + ($1.priceBRL ?? 0) * Double($1.bottles) }
        let semPreco = vinhos.filter { $0.bottles > 0 && $0.priceBRL == nil }.count
        let paises = Set(base.map { $0.country.lowercased() }.filter { !$0.isEmpty }).count
        let notas = degustacoes.filter { $0.rating > 0 }.map(\.rating)
        let media = notas.isEmpty ? nil : Double(notas.reduce(0, +)) / Double(notas.count)

        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            numero("\(garrafas)", "garrafas na adega", "wineglass")
            numero("\(vinhos.count)", "rótulos cadastrados", "list.bullet")
            numero(valor > 0 ? Fmt.price(valor).replacingOccurrences(of: ",00", with: "") : "—",
                   semPreco > 0 ? "valor estimado (\(semPreco) sem preço)" : "valor estimado", "banknote")
            numero("\(paises)", paises == 1 ? "país" : "países", "globe.americas")
            numero("\(degustacoes.count)", "degustações", "list.star")
            numero(media.map { String(format: "%.1f ★", $0) } ?? "—", "nota média", "star")
        }
    }

    private func numero(_ valor: String, _ rotulo: String, _ icone: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icone).font(.subheadline).foregroundStyle(Tema.dourado)
            Text(valor).font(.title2.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
            Text(rotulo).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cartao()
    }

    // MARK: - Tipo (rosca)

    private var porTipo: some View {
        let dados = WineType.allCases.map { t in (t, base.filter { $0.wineType == t }.reduce(0) { $0 + peso($1) }) }
            .filter { $0.1 > 0 }
        let total = dados.reduce(0) { $0 + $1.1 }
        return secao("Por tipo", icone: "chart.pie") {
            HStack(spacing: 18) {
                Chart(dados, id: \.0) { tipo, valor in
                    SectorMark(angle: .value(unidade, valor), innerRadius: .ratio(0.62), angularInset: 2)
                        .foregroundStyle(tipo.color)
                        .cornerRadius(4)
                }
                .chartLegend(.hidden)
                .chartBackground { _ in
                    VStack(spacing: 0) {
                        Text("\(total)").font(.title2.weight(.bold))
                        Text(unidade).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 150, height: 150)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(dados, id: \.0) { tipo, valor in
                        HStack(spacing: 8) {
                            Circle().fill(tipo.color).frame(width: 10, height: 10)
                            Text(tipo.label).font(.subheadline)
                            Spacer()
                            Text("\(valor)").font(.subheadline.weight(.semibold).monospacedDigit())
                            Text(total > 0 ? "\(Int((Double(valor) / Double(total) * 100).rounded()))%" : "")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Mapa dos países

    struct PaisNoMapa: Identifiable {
        let nome: String
        let valor: Int
        let coordenada: CLLocationCoordinate2D
        var id: String { nome }
    }

    private var mapaPaises: some View {
        let paises = agrupar { [$0.country] }
        let noMapa = paises.compactMap { p in
            CoordenadasPaises.coordenada(p.nome).map { PaisNoMapa(nome: p.nome, valor: p.valor, coordenada: $0) }
        }
        let maior = Double(paises.first?.valor ?? 1)
        return secao("Países", icone: "globe.americas") {
            if !noMapa.isEmpty {
                Map(initialPosition: .region(regiaoDoMapa(noMapa)), interactionModes: [.zoom, .pan]) {
                    ForEach(noMapa) { p in
                        Annotation(p.nome, coordinate: p.coordenada) {
                            let lado = 20 + 18 * sqrt(Double(p.valor) / maior)
                            Text("\(p.valor)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: lado, height: lado)
                                .background(Tema.vinhoForte.opacity(0.9), in: Circle())
                                .overlay(Circle().strokeBorder(Tema.dourado, lineWidth: 2))
                                .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                        }
                    }
                }
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                .environment(\.colorScheme, .dark)
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            graficoBarras(top(paises, 8))
            let fora = paises.filter { CoordenadasPaises.coordenada($0.nome) == nil }.map(\.nome)
            if !fora.isEmpty {
                Text("Fora do mapa: \(fora.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Região que mostra todos os países (o enquadramento automático falha quando os pontos estão
    /// muito espalhados — ex.: América do Sul e Europa — e o mapa fica só com a grade cinza).
    private func regiaoDoMapa(_ paises: [PaisNoMapa]) -> MKCoordinateRegion {
        let lats = paises.map(\.coordenada.latitude), lons = paises.map(\.coordenada.longitude)
        guard let latMin = lats.min(), let latMax = lats.max(), let lonMin = lons.min(), let lonMax = lons.max() else {
            return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 10, longitude: -20),
                                      span: MKCoordinateSpan(latitudeDelta: 120, longitudeDelta: 160))
        }
        let centro = CLLocationCoordinate2D(latitude: (latMin + latMax) / 2, longitude: (lonMin + lonMax) / 2)
        // margem de 40% e mínimo de 25° (um país só não fica com zoom exagerado); máximo válido para mapa plano
        let latSpan = min(140, max(25, (latMax - latMin) * 1.4))
        let lonSpan = min(300, max(25, (lonMax - lonMin) * 1.4))
        return MKCoordinateRegion(center: centro, span: MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lonSpan))
    }

    // MARK: - Teor alcoólico (histograma)

    private var teorAlcoolico: some View {
        // faixas de 0,5%: 12,0 · 12,5 · 13,0 …
        var faixas: [Double: Int] = [:]
        for w in base { if let t = w.teor { faixas[(t * 2).rounded(.down) / 2, default: 0] += peso(w) } }
        let dados = faixas.sorted { $0.key < $1.key }
        let semTeor = base.filter { $0.teor == nil }.reduce(0) { $0 + peso($1) }
        return secao("Teor alcoólico", icone: "drop") {
            if dados.isEmpty {
                Text("Nenhum vinho com teor alcoólico na ficha.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Chart(dados, id: \.key) { faixa, valor in
                    BarMark(x: .value("Teor", String(format: "%.1f%%", faixa).replacingOccurrences(of: ".", with: ",")),
                            y: .value(unidade, valor))
                        .foregroundStyle(LinearGradient(colors: [Tema.dourado, Tema.vinhoForte], startPoint: .top, endPoint: .bottom))
                        .cornerRadius(4)
                        .annotation(position: .top) {
                            Text("\(valor)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                }
                .chartYAxis(.hidden)
                .frame(height: 170)
                if let media = mediaTeor {
                    Text("Média: \(String(format: "%.1f", media).replacingOccurrences(of: ".", with: ","))% vol"
                         + (semTeor > 0 ? " · \(semTeor) \(unidade) sem teor na ficha" : ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var mediaTeor: Double? {
        let comTeor = base.compactMap { w in w.teor.map { ($0, Double(peso(w))) } }
        let soma = comTeor.reduce(0) { $0 + $1.1 }
        return soma > 0 ? comTeor.reduce(0) { $0 + $1.0 * $1.1 } / soma : nil
    }

    // MARK: - Safras

    private var safras: some View {
        var porAno: [Int: Int] = [:]
        for w in base { if let s = w.vintage { porAno[s, default: 0] += peso(w) } }
        let dados = porAno.sorted { $0.key < $1.key }
        return secao("Safras", icone: "calendar") {
            if dados.isEmpty {
                Text("Nenhum vinho com safra.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Chart(dados, id: \.key) { ano, valor in
                    BarMark(x: .value("Safra", String(ano)), y: .value(unidade, valor))
                        .foregroundStyle(Tema.dourado.gradient)
                        .cornerRadius(4)
                        .annotation(position: .top) {
                            Text("\(valor)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                }
                .chartYAxis(.hidden)
                .frame(height: 160)
                if let antiga = dados.first?.key, let nova = dados.last?.key, antiga != nova {
                    Text("Da safra \(String(antiga)) à \(String(nova))").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Degustações (o que você já bebeu)

    private func agruparDegustacoes(_ chave: (Wine) -> String) -> [Item] {
        var soma: [String: (nome: String, valor: Int)] = [:]
        for d in degustacoes {
            guard let w = d.wine else { continue }
            let c = chave(w)
            guard !c.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let k = c.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            soma[k, default: (c, 0)].valor += 1
        }
        return soma.values.map { Item(nome: $0.nome, valor: $0.valor) }.sorted { $0.valor > $1.valor }
    }

    private var secaoDegustacoes: some View {
        let vinhosDiferentes = Set(degustacoes.compactMap { $0.wine?.persistentModelID }).count
        let gasto = degustacoes.compactMap(\.price).reduce(0, +)
        let comPreco = degustacoes.filter { $0.price != nil }.count
        let porNota = (1...5).map { n in (n, degustacoes.filter { $0.rating == n }.count) }
        let lugares = Dictionary(grouping: degustacoes.map(\.place).filter { !$0.isEmpty }) { $0.lowercased() }
            .max { $0.value.count < $1.value.count }

        return secao("Degustações", icone: "wineglass") {
            if degustacoes.isEmpty {
                Text("Registre o que você bebe na aba Degustações para ver aqui.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    mini("\(degustacoes.count)", "degustações")
                    mini("\(vinhosDiferentes)", "vinhos diferentes")
                    mini(gasto > 0 ? Fmt.price(gasto).replacingOccurrences(of: ",00", with: "") : "—",
                         comPreco < degustacoes.count && gasto > 0 ? "gasto (\(comPreco) com preço)" : "gasto")
                }

                if porNota.contains(where: { $0.1 > 0 }) {
                    Text("Suas notas").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                    Chart(porNota, id: \.0) { nota, n in
                        BarMark(x: .value("Nota", String(repeating: "★", count: nota)), y: .value("Vezes", n))
                            .foregroundStyle(Tema.estrela.gradient)
                            .cornerRadius(4)
                            .annotation(position: .top) {
                                if n > 0 { Text("\(n)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
                            }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 130)
                }

                let tipos = top(agruparDegustacoes { $0.wineType.label }, 5)
                if !tipos.isEmpty {
                    Text("O que você mais bebe").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                    graficoBarras(tipos)
                }
                let paises = top(agruparDegustacoes { $0.country }, 5)
                if !paises.isEmpty {
                    Text("De onde").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                    graficoBarras(paises)
                }
                if let lugar = lugares, lugar.value.count > 1 {
                    Label("Onde mais bebe: \(lugar.value.first ?? "") (\(lugar.value.count)×)", systemImage: "mappin.and.ellipse")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func mini(_ valor: String, _ rotulo: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(valor).font(.headline.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
            Text(rotulo).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Últimas degustações + histórico

    private var ultimasDegustacoes: some View {
        let ultimas = Array(degustacoes.suffix(5).reversed())
        return secao("Últimas degustações", icone: "clock.arrow.circlepath") {
            if ultimas.isEmpty {
                Text("Nenhuma ainda.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(ultimas) { d in
                if let w = d.wine {
                    NavigationLink(value: w) {
                        HStack(spacing: 12) {
                            WineThumbnail(wine: w, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(d.date.formatted(date: .abbreviated, time: .omitted)
                                     + (d.place.isEmpty ? "" : " · \(d.place)"))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if d.rating > 0 { StarsLabel(rating: Double(d.rating), size: 10) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            NavigationLink {
                HistoricoDegustacoesView()
            } label: {
                Label("Ver histórico completo", systemImage: "list.bullet.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Tema.dourado)
            .foregroundStyle(Tema.vinhoEscuro)
            .padding(.top, 4)
        }
    }

    // MARK: - Degustações por mês

    private var degustacoesPorMes: some View {
        let cal = Calendar.current
        let inicio = cal.date(byAdding: .month, value: -11, to: cal.dateInterval(of: .month, for: .now)?.start ?? .now) ?? .now
        let recentes = degustacoes.filter { $0.date >= inicio }
        return secao("Degustações nos últimos 12 meses", icone: "list.star") {
            if recentes.isEmpty {
                Text("Nenhuma degustação registrada no último ano.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Chart(recentes) { d in
                    BarMark(x: .value("Mês", d.date, unit: .month), y: .value("Degustações", 1))
                        .foregroundStyle(Tema.vinhoForte.gradient)
                        .cornerRadius(3)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated))
                    }
                }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 160)
            }
        }
    }

    // MARK: - Melhores avaliados

    /// os 5 vinhos com maior nota média nas suas degustações (empate: o mais degustado)
    private var rankingMelhores: [(Wine, Double)] {
        var lista: [(Wine, Double)] = []
        for w in vinhos {
            if let nota = w.averageRating { lista.append((w, nota)) }
        }
        lista.sort { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.tastings.count > b.0.tastings.count
        }
        return Array(lista.prefix(5))
    }

    private var melhores: some View {
        let ranking = rankingMelhores
        return secao("Seus mais bem avaliados", icone: "rosette") {
            if ranking.isEmpty {
                Text("Registre degustações para ver seu ranking.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(ranking.enumerated()), id: \.offset) { i, item in
                HStack(spacing: 12) {
                    Text("\(i + 1)").font(.headline.monospacedDigit()).foregroundStyle(Tema.dourado).frame(width: 18)
                    WineThumbnail(wine: item.0, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.0.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text([item.0.country, item.0.grape].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    StarsLabel(rating: item.1, size: 11)
                }
            }
        }
    }

    // MARK: - Peças

    private func barras(_ titulo: String, icone: String, dados: [Item]) -> some View {
        secao(titulo, icone: icone) {
            if dados.isEmpty {
                Text("Sem informação na ficha dos vinhos.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                graficoBarras(dados)
            }
        }
    }

    /// Barras horizontais: nome e número em cima, barra proporcional embaixo (fácil de ler no celular).
    private func graficoBarras(_ dados: [Item]) -> some View {
        let maior = CGFloat(dados.filter { $0.nome != "Outros" }.map(\.valor).max() ?? 1)
        return VStack(spacing: 10) {
            ForEach(dados) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.nome).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text("\(item.valor)").font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    GeometryReader { geo in
                        Capsule()
                            .fill(Color.white.opacity(0.07))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(item.nome == "Outros"
                                          ? AnyShapeStyle(Color.gray.opacity(0.5))
                                          : AnyShapeStyle(LinearGradient(colors: [Tema.vinhoForte, Tema.dourado],
                                                                         startPoint: .leading, endPoint: .trailing)))
                                    .frame(width: max(8, geo.size.width * min(1, CGFloat(item.valor) / maior)))
                            }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func secao<C: View>(_ titulo: String, icone: String, @ViewBuilder _ conteudo: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(titulo.uppercased(), systemImage: icone)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Tema.dourado)
            conteudo()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cartao()
    }
}

private extension View {
    func cartao() -> some View {
        padding(16)
            .background(Tema.vidroFume, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }
}
