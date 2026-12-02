import SwiftUI

// MARK: - Dados do vinho usados nos filtros

extension Wine {
    /// Uvas separadas e limpas ("Tempranillo 70%, Graciano 20%" → ["Tempranillo", "Graciano"]).
    var uvas: [String] {
        grape
            .replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\d+([.,]\d+)?\s*%"#, with: "", options: .regularExpression)
            .components(separatedBy: CharacterSet(charactersIn: ",;/+&"))
            .flatMap { $0.components(separatedBy: " e ") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }
            .filter { $0.count > 2 }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    /// Teor alcoólico em número ("13,5% vol" → 13.5).
    var teor: Double? {
        guard let r = alcohol.range(of: #"\d+([.,]\d+)?"#, options: .regularExpression) else { return nil }
        let v = Double(alcohol[r].replacingOccurrences(of: ",", with: "."))
        return v.flatMap { (5...25).contains($0) ? $0 : nil }
    }

    /// Nota média das degustações (nil se não tem).
    var notaMedia: Double? { averageRating }
}

/// Faixas de teor alcoólico.
enum FaixaTeor: String, CaseIterable, Identifiable {
    case leve, medio, encorpado, alto
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .leve: "Até 12,5%"
        case .medio: "12,5–13,5%"
        case .encorpado: "13,5–14,5%"
        case .alto: "Acima de 14,5%"
        }
    }
    func contem(_ t: Double) -> Bool {
        switch self {
        case .leve: t < 12.5
        case .medio: t >= 12.5 && t < 13.5
        case .encorpado: t >= 13.5 && t < 14.5
        case .alto: t >= 14.5
        }
    }
}

/// Faixas de preço médio (R$).
enum FaixaPreco: String, CaseIterable, Identifiable {
    case ate100, ate200, ate400, mais400
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .ate100: "Até R$ 100"
        case .ate200: "R$ 100–200"
        case .ate400: "R$ 200–400"
        case .mais400: "Acima de R$ 400"
        }
    }
    func contem(_ p: Double) -> Bool {
        switch self {
        case .ate100: p < 100
        case .ate200: p >= 100 && p < 200
        case .ate400: p >= 200 && p < 400
        case .mais400: p >= 400
        }
    }
}

// MARK: - Filtros

struct FiltrosVinhos: Equatable {
    var tipos: Set<WineType> = []
    var paises: Set<String> = []
    var regioes: Set<String> = []
    var uvas: Set<String> = []
    var teores: Set<FaixaTeor> = []
    var precos: Set<FaixaPreco> = []
    var notaMinima = 0
    var soComGarrafas = false

    var quantidade: Int {
        tipos.count + paises.count + regioes.count + uvas.count + teores.count + precos.count
            + (notaMinima > 0 ? 1 : 0) + (soComGarrafas ? 1 : 0)
    }

    private nonisolated static func chave(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Cada grupo vazio aceita tudo; dentro de um grupo, basta bater um (ex.: Chile OU Argentina).
    func aceita(_ w: Wine) -> Bool {
        if !tipos.isEmpty, !tipos.contains(w.wineType) { return false }
        if !paises.isEmpty, !paises.map(Self.chave).contains(Self.chave(w.country)) { return false }
        if !regioes.isEmpty, !regioes.map(Self.chave).contains(Self.chave(w.region)) { return false }
        if !uvas.isEmpty {
            let doVinho = Set(w.uvas.map(Self.chave))
            if doVinho.isDisjoint(with: uvas.map(Self.chave)) { return false }
        }
        if !teores.isEmpty {
            guard let t = w.teor, teores.contains(where: { $0.contem(t) }) else { return false }
        }
        if !precos.isEmpty {
            guard let p = w.priceBRL, precos.contains(where: { $0.contem(p) }) else { return false }
        }
        if notaMinima > 0 {
            guard let n = w.notaMedia, n >= Double(notaMinima) else { return false }
        }
        if soComGarrafas, w.bottles == 0 { return false }
        return true
    }

    /// Etiquetas dos filtros ativos (texto + como tirar).
    var etiquetas: [(texto: String, tirar: (inout FiltrosVinhos) -> Void)] {
        var e: [(String, (inout FiltrosVinhos) -> Void)] = []
        for t in tipos.sorted(by: { $0.label < $1.label }) { e.append((t.label, { $0.tipos.remove(t) })) }
        for p in paises.sorted() { e.append((p, { $0.paises.remove(p) })) }
        for r in regioes.sorted() { e.append((r, { $0.regioes.remove(r) })) }
        for u in uvas.sorted() { e.append((u, { $0.uvas.remove(u) })) }
        for t in FaixaTeor.allCases where teores.contains(t) { e.append((t.nome, { $0.teores.remove(t) })) }
        for p in FaixaPreco.allCases where precos.contains(p) { e.append((p.nome, { $0.precos.remove(p) })) }
        if notaMinima > 0 { e.append(("\(notaMinima)+ estrelas", { $0.notaMinima = 0 })) }
        if soComGarrafas { e.append(("Com garrafas", { $0.soComGarrafas = false })) }
        return e
    }
}

// MARK: - Tela de filtros

struct FiltrosVinhosView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filtros: FiltrosVinhos
    let vinhos: [Wine]

    /// opções que existem nos seus vinhos (com a contagem)
    private func opcoes(_ valores: [String]) -> [(String, Int)] {
        var contagem: [String: (nome: String, n: Int)] = [:]
        for v in valores where !v.trimmingCharacters(in: .whitespaces).isEmpty {
            let k = v.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            contagem[k, default: (v, 0)].n += 1
        }
        return contagem.values.sorted { $0.n == $1.n ? $0.nome < $1.nome : $0.n > $1.n }.map { ($0.nome, $0.n) }
    }

    private var regioesDisponiveis: [Wine] {
        filtros.paises.isEmpty ? vinhos : vinhos.filter { w in
            filtros.paises.contains { $0.caseInsensitiveCompare(w.country) == .orderedSame }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    grupo("Tipo") {
                        ForEach(WineType.allCases.filter { t in vinhos.contains { $0.wineType == t } }) { t in
                            Chip(texto: t.label, contagem: vinhos.filter { $0.wineType == t }.count,
                                 marcado: filtros.tipos.contains(t)) { alternar(&filtros.tipos, t) }
                        }
                    }
                    grupoTexto("País", opcoes(vinhos.map(\.country)), \.paises)
                    grupoTexto("Região", opcoes(regioesDisponiveis.map(\.region)), \.regioes)
                    grupoTexto("Uva", opcoes(vinhos.flatMap(\.uvas)), \.uvas)
                    grupo("Teor alcoólico") {
                        ForEach(FaixaTeor.allCases) { f in
                            let n = vinhos.filter { $0.teor.map(f.contem) ?? false }.count
                            if n > 0 {
                                Chip(texto: f.nome, contagem: n, marcado: filtros.teores.contains(f)) { alternar(&filtros.teores, f) }
                            }
                        }
                    }
                    grupo("Preço médio") {
                        ForEach(FaixaPreco.allCases) { f in
                            let n = vinhos.filter { $0.priceBRL.map(f.contem) ?? false }.count
                            if n > 0 {
                                Chip(texto: f.nome, contagem: n, marcado: filtros.precos.contains(f)) { alternar(&filtros.precos, f) }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        titulo("Nota mínima (suas degustações)")
                        HStack(spacing: 10) {
                            ForEach(0...5, id: \.self) { n in
                                Button {
                                    filtros.notaMinima = n
                                } label: {
                                    Text(n == 0 ? "Todas" : "\(n)★")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(filtros.notaMinima == n ? Tema.dourado : Tema.vidroFume, in: Capsule())
                                        .foregroundStyle(filtros.notaMinima == n ? Tema.vinhoEscuro : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Toggle("Só vinhos com garrafas na adega", isOn: $filtros.soComGarrafas)
                        .tint(Tema.dourado)
                        .padding(14)
                        .background(Tema.vidroFume, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(20)
            }
            .fundoVinho()
            .navigationTitle("Filtros")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Limpar") { filtros = FiltrosVinhos() }
                        .disabled(filtros.quantidade == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ver \(vinhos.filter(filtros.aceita).count)") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: auxiliares

    private func titulo(_ t: String) -> some View {
        Text(t.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(Tema.dourado)
    }

    @ViewBuilder
    private func grupo<C: View>(_ t: String, @ViewBuilder _ conteudo: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            titulo(t)
            FluxoChips { conteudo() }
        }
    }

    @ViewBuilder
    private func grupoTexto(_ t: String, _ itens: [(String, Int)], _ campo: WritableKeyPath<FiltrosVinhos, Set<String>>) -> some View {
        if !itens.isEmpty {
            grupo(t) {
                ForEach(itens, id: \.0) { nome, n in
                    Chip(texto: nome, contagem: n, marcado: filtros[keyPath: campo].contains(nome)) {
                        if filtros[keyPath: campo].contains(nome) { filtros[keyPath: campo].remove(nome) }
                        else { filtros[keyPath: campo].insert(nome) }
                    }
                }
            }
        }
    }

    private func alternar<T: Hashable>(_ conjunto: inout Set<T>, _ valor: T) {
        if conjunto.contains(valor) { conjunto.remove(valor) } else { conjunto.insert(valor) }
    }
}

/// Etiqueta selecionável.
struct Chip: View {
    let texto: String
    var contagem: Int? = nil
    let marcado: Bool
    var acao: () -> Void

    var body: some View {
        Button(action: acao) {
            HStack(spacing: 5) {
                if marcado { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                Text(texto).lineLimit(1)
                if let contagem { Text("\(contagem)").foregroundStyle(marcado ? Tema.vinhoEscuro.opacity(0.6) : .secondary) }
            }
            .font(.subheadline)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(marcado ? Tema.dourado : Tema.vidroFume, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(marcado ? 0 : 0.10)))
            .foregroundStyle(marcado ? Tema.vinhoEscuro : .primary)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: marcado)
    }
}

/// Coloca as etiquetas em linhas, quebrando quando acaba o espaço.
struct FluxoChips: Layout {
    var espaco: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let largura = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, alturaLinha: CGFloat = 0, maiorX: CGFloat = 0
        for v in subviews {
            let t = v.sizeThatFits(.unspecified)
            if x > 0, x + t.width > largura { x = 0; y += alturaLinha + espaco; alturaLinha = 0 }
            x += t.width + espaco
            maiorX = max(maiorX, x - espaco)
            alturaLinha = max(alturaLinha, t.height)
        }
        return CGSize(width: proposal.width ?? maiorX, height: y + alturaLinha)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, alturaLinha: CGFloat = 0
        for v in subviews {
            let t = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + t.width > bounds.maxX { x = bounds.minX; y += alturaLinha + espaco; alturaLinha = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(t))
            x += t.width + espaco
            alturaLinha = max(alturaLinha, t.height)
        }
    }
}
