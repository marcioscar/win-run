import Foundation

/// Produto encontrado no Open Food Facts (base aberta e gratuita; fotos CC BY-SA).
nonisolated struct ProdutoAberto: Sendable {
    let codigo: String
    let nome: String
    let marca: String
    let urlImagem: URL?
}

/// Consulta pelo código de barras na base aberta Open Food Facts. Não precisa de chave e não custa nada.
/// A cobertura de vinhos é parcial (melhor em vinhos de supermercado).
nonisolated enum OpenFoodFacts {
    private static let agente = "WinRun/1.0 (app pessoal de adega)"

    /// nil se o código não estiver na base (ou se a consulta falhar)
    @concurrent static func buscar(codigo: String) async -> ProdutoAberto? {
        let numeros = codigo.filter(\.isNumber)
        guard (8...14).contains(numeros.count),
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(numeros).json"
                            + "?fields=code,product_name,product_name_pt,brands,image_front_url") else { return nil }
        var pedido = URLRequest(url: url, timeoutInterval: 15)
        pedido.setValue(agente, forHTTPHeaderField: "User-Agent")

        struct Resposta: Decodable {
            struct Produto: Decodable {
                let product_name: String?
                let product_name_pt: String?
                let brands: String?
                let image_front_url: String?
            }
            let status: Int?
            let product: Produto?
        }
        guard let (dados, resposta) = try? await URLSession.shared.data(for: pedido),
              (resposta as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(Resposta.self, from: dados),
              r.status == 1, let p = r.product else { return nil }

        let nome = limparNome(p.product_name_pt?.nonEmpty ?? p.product_name ?? "")
        let marca = (p.brands ?? "").split(separator: ",").first.map {
            String($0).replacingOccurrences(of: "xx:", with: "").trimmingCharacters(in: .whitespaces)
        } ?? ""
        guard !nome.isEmpty || !marca.isEmpty else { return nil }
        return ProdutoAberto(codigo: numeros, nome: nome, marca: marca,
                             urlImagem: p.image_front_url.flatMap(URL.init(string:)))
    }

    /// Baixa a foto do rótulo na maior resolução disponível (já reduzida para guardar).
    @concurrent static func baixarImagem(_ url: URL) async -> Data? {
        // ".../front_es.4.400.jpg" → ".../front_es.4.full.jpg" (original); se falhar, usa a de 400 px
        let texto = url.absoluteString
        let original = texto.replacingOccurrences(of: #"\.(\d+)\.(100|200|400)\.jpg$"#, with: ".$1.full.jpg",
                                                  options: .regularExpression)
        for candidata in [original, texto] {
            guard let u = URL(string: candidata) else { continue }
            var pedido = URLRequest(url: u, timeoutInterval: 20)
            pedido.setValue(agente, forHTTPHeaderField: "User-Agent")
            if let (dados, resposta) = try? await URLSession.shared.data(for: pedido),
               (resposta as? HTTPURLResponse)?.statusCode == 200, dados.count < 12_000_000,
               let pronta = ImagemGarrafa.preparar(dados) {
                return pronta
            }
        }
        return nil
    }

    /// Tira volume e sobras do nome ("Casillero Diablo Shiraz 0,75L (CL)" → "Casillero Diablo Shiraz").
    static func limparNome(_ nome: String) -> String {
        var s = nome
        for padrao in [#"\(\s*[A-Z]{2}\s*\)"#, #"\b\d+([.,]\d+)?\s?(ml|cl|l|lt|litros?)\b"#, #"\bgarrafa\b"#, #"\bbotella\b"#] {
            s = s.replacingOccurrences(of: padrao, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return s.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–·,."))
    }
}

nonisolated private extension String {
    var nonEmpty: String? { trimmingCharacters(in: .whitespaces).isEmpty ? nil : self }
}
