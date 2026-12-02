import Foundation

/// Ofertas de lojas brasileiras para um vinho, lidas da página do Vivino Brasil (preço real, em reais).
nonisolated struct OfertasBrasil: Sendable {
    let lojas: [(loja: String, preco: Double)]
    let safra: Int?
    let pagina: String

    var mediana: Double {
        let v = lojas.map(\.preco).sorted()
        return v.count % 2 == 1 ? v[v.count / 2] : (v[v.count / 2 - 1] + v[v.count / 2]) / 2
    }

    /// "Vivino Brasil (safra 2024): Mistral R$ 222,69 · Videiras do Mundo R$ 211,56 (de R$ 210 a R$ 259)"
    var resumo: String {
        let ordenadas = lojas.sorted { $0.preco < $1.preco }
        let lista = ordenadas.prefix(4).map { "\($0.loja) \(Fmt.price($0.preco))" }.joined(separator: " · ")
        let faixa = ordenadas.count > 1
            ? " (de \(Fmt.price(ordenadas.first!.preco)) a \(Fmt.price(ordenadas.last!.preco)))" : ""
        let safraTexto = safra.map { " (safra \($0))" } ?? ""
        return "Vivino Brasil\(safraTexto): \(lista)\(faixa)."
    }
}

/// Lê as ofertas brasileiras da página do vinho no Vivino. Grátis, sem IA.
/// Só use com página que já foi conferida como sendo deste vinho (ImagemGarrafa.paginaVivinoConfere).
nonisolated enum PrecoVivino {
    private static let agente = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    @concurrent static func ofertas(pagina: String) async -> OfertasBrasil? {
        // qualquer endereço do vinho (/en/…, /GB/en/…) → versão brasileira
        guard let m = pagina.range(of: #"/([^/?#]+)/w/(\d+)"#, options: .regularExpression) else { return nil }
        let caminho = String(pagina[m])
        guard let url = URL(string: "https://www.vivino.com/BR/pt-BR" + caminho) else { return nil }
        var pedido = URLRequest(url: url, timeoutInterval: 20)
        pedido.setValue(agente, forHTTPHeaderField: "User-Agent")
        pedido.setValue("pt-BR,pt;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let (dados, resposta) = try? await URLSession.shared.data(for: pedido),
              (resposta as? HTTPURLResponse)?.statusCode == 200,
              let texto = String(data: dados, encoding: .utf8) else { return nil }
        let s = texto.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&")

        // cada loja: "merchant":{"id":220,"name":"Mistral" … "prices":[{… "amount":222.69, … "currency":{"code":"BRL" … "volume_ml":750
        var lojas: [String: Double] = [:]
        let partes = s.components(separatedBy: "\"merchant\":{\"id\":").dropFirst()
        for parte in partes {
            guard let nome = parte.range(of: #""name":"([^"]+)""#, options: .regularExpression)
                    .map({ String(parte[$0]).replacingOccurrences(of: "\"name\":\"", with: "").dropLast() })
                    .map(String.init) else { continue }
            let trecho = String(parte.prefix(5000))
            guard trecho.contains("\"volume_ml\":750"),
                  let p = trecho.range(of: #""amount":([0-9.]+),"type":"\w+","currency":\{"code":"BRL""#, options: .regularExpression),
                  let valor = Double(String(trecho[p]).split(separator: ",").first?.replacingOccurrences(of: "\"amount\":", with: "") ?? ""),
                  valor > 10 else { continue }
            let loja = limparLoja(nome)
            if lojas[loja] == nil { lojas[loja] = valor }
        }
        guard !lojas.isEmpty else { return nil }

        let safra = s.range(of: #""vintage":\{"id":\d+,"year":(\d{4})"#, options: .regularExpression)
            .flatMap { Int(String(s[$0]).suffix(4)) }
        return OfertasBrasil(lojas: lojas.map { ($0.key, $0.value) }, safra: safra, pagina: url.absoluteString)
    }

    /// "Price Parity - 2313 - Porto di Vino" → "Porto di Vino"
    private static func limparLoja(_ nome: String) -> String {
        nome.replacingOccurrences(of: #"^Price Parity\s*-\s*\d+\s*-\s*"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Procura a página do vinho no Vivino (conferida pelo nome) e lê as ofertas brasileiras.
    @concurrent static func buscar(nome: String, produtor: String, extras: [String] = [], candidatas: [String] = []) async -> OfertasBrasil? {
        guard let pagina = await paginaConfirmada(nome: nome, produtor: produtor, extras: extras, candidatas: candidatas) else { return nil }
        return await ofertas(pagina: pagina)
    }

    /// Página do Vivino deste vinho que passa na conferência de nome (entre as candidatas ou na busca do Vivino).
    static func paginaConfirmada(nome: String, produtor: String, extras: [String] = [], candidatas: [String]) async -> String? {
        for c in candidatas {
            if let u = URL(string: c), ImagemGarrafa.ehVivino(u),
               ImagemGarrafa.paginaVivinoConfere(u, nome: nome, produtor: produtor, extras: extras) { return c }
        }
        return await ImagemGarrafa.buscarNoVivino(nome: nome, produtor: produtor, extras: extras).first?.absoluteString
    }
}
