import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Busca a foto "oficial" da garrafa nas páginas que a pesquisa encontrou.
/// Prioridade: foto da garrafa do Vivino (fundo transparente) → imagem principal (og:image) de outras páginas.
/// Não usa a IA: o próprio app abre as páginas e baixa a imagem.
nonisolated enum ImagemGarrafa {
    private static let agente = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// Procura a foto da garrafa deste vinho e devolve a imagem já reduzida, pronta para guardar; nil se não achou.
    /// - Páginas do Vivino só valem se o endereço for deste vinho (ver `paginaVivinoConfere`).
    /// - `paginaComFoto` é a página que a IA indicou como sendo deste vinho (loja ou produtor).
    /// Melhor ficar sem foto do que mostrar a garrafa de outro vinho.
    static func buscar(nome: String, produtor: String, paginaComFoto: String?, outrasPaginas: [String]) async -> Data? {
        let urls = ([paginaComFoto] + outrasPaginas)
            .compactMap { $0.flatMap { URL(string: $0.trimmingCharacters(in: .whitespaces)) } }
            .filter { $0.scheme == "https" || $0.scheme == "http" }
        let vivino = urls.filter { ehVivino($0) && paginaVivinoConfere($0, nome: nome, produtor: produtor) }
        let confiavel = paginaComFoto
            .flatMap { URL(string: $0.trimmingCharacters(in: .whitespaces)) }
            .flatMap { ehVivino($0) ? nil : $0 }
        // Vivino primeiro (garrafa recortada); para assim que achar uma garrafa
        let ordenadas = vivino + (confiavel.map { [$0] } ?? [])

        var paginasVistas = Set<String>()
        var imagensVistas = Set<String>()
        var reserva: Data?
        for pagina in ordenadas {
            guard paginasVistas.count < 6, imagensVistas.count < 10,
                  paginasVistas.insert(pagina.absoluteString).inserted,
                  let html = await baixarTexto(pagina) else { continue }
            for url in extrairImagens(html: html, base: pagina).prefix(3)
            where imagensVistas.insert(url.absoluteString).inserted {
                guard let dados = await baixar(url, limite: 6_000_000),
                      let (largura, altura) = dimensoes(dados), altura >= 250, largura >= 60 else { continue }
                let proporcao = altura / largura
                if proporcao >= 1.8 {
                    return preparar(dados)          // garrafa em pé: o ideal
                }
                // reserva: imagem estreita e em pé, como um rótulo (fotos de ambiente costumam ser mais largas)
                if proporcao >= 1.6, reserva == nil {
                    reserva = preparar(dados)
                }
            }
        }
        return reserva
    }

    // MARK: - Conferir se a página é deste vinho

    static func ehVivino(_ url: URL) -> Bool { url.host()?.contains("vivino.com") == true }

    /// O endereço do Vivino traz produtor + nome do vinho (ex.: /en/catena-malbec/w/1873).
    /// Vale se todo o nome do vinho está no endereço e o endereço não tem palavra que não seja
    /// do nome ou do produtor ("catena-zapata-d-v-catena-malbec-malbec" não é "Catena Malbec").
    static func paginaVivinoConfere(_ url: URL, nome: String, produtor: String) -> Bool {
        let partes = url.pathComponents
        guard let i = partes.firstIndex(of: "w"), i > 0 else { return false }
        let doEndereco = palavras(partes[i - 1])
        let doNome = palavras(nome)
        let permitidas = Set(doNome + palavras(produtor))
        guard !doNome.isEmpty, !doEndereco.isEmpty else { return false }
        return Set(doNome).isSubset(of: Set(doEndereco)) && Set(doEndereco).isSubset(of: permitidas)
    }

    /// minúsculas, sem acento, só letras e números
    static func palavras(_ texto: String) -> [String] {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    // MARK: - Encontrar imagens no HTML

    static func extrairImagens(html: String, base: URL) -> [URL] {
        var achadas: [String] = []

        // 1) Vivino: foto da garrafa ("pb" = product bottle), na maior resolução disponível
        let vivino = capturas(#"images\.vivino\.com/thumbs/[A-Za-z0-9_-]+_pb_x(\d+)\.png"#, em: html, grupoInteiro: true)
        if let maior = vivino.max(by: { resolucaoVivino($0) < resolucaoVivino($1) }) {
            achadas.append("https://" + maior)
        }

        // 2) imagem de compartilhamento da página (og:image / twitter:image), nas duas ordens de atributo
        let nomes = #"(?:og:image(?::secure_url)?|twitter:image(?::src)?)"#
        achadas += capturas(#"<meta[^>]*?(?:property|name)\s*=\s*["']"# + nomes + #"["'][^>]*?content\s*=\s*["']([^"']+)["']"#, em: html)
        achadas += capturas(#"<meta[^>]*?content\s*=\s*["']([^"']+)["'][^>]*?(?:property|name)\s*=\s*["']"# + nomes + #"["']"#, em: html)

        // 3) dados estruturados de produto: "image": "https://..."
        achadas += capturas(#""image"\s*:\s*"(https?:[^"]+)""#, em: html)

        return achadas.compactMap { texto in
            let limpo = texto
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "\\/", with: "/")
            let absoluto = limpo.hasPrefix("//") ? "https:" + limpo : limpo
            return URL(string: absoluto, relativeTo: base)?.absoluteURL
        }
    }

    private static func resolucaoVivino(_ s: String) -> Int {
        Int(s.split(separator: "x").last?.replacingOccurrences(of: ".png", with: "") ?? "") ?? 0
    }

    private static func capturas(_ padrao: String, em texto: String, grupoInteiro: Bool = false) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: padrao, options: [.caseInsensitive]) else { return [] }
        let ns = texto as NSString
        return regex.matches(in: texto, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let r = grupoInteiro ? m.range : m.range(at: 1)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    // MARK: - Rede

    private static func requisicao(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 12)
        r.setValue(agente, forHTTPHeaderField: "User-Agent")
        r.setValue("pt-BR,pt;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        return r
    }

    private static func baixar(_ url: URL, limite: Int) async -> Data? {
        guard let (dados, resposta) = try? await URLSession.shared.data(for: requisicao(url)),
              (resposta as? HTTPURLResponse)?.statusCode == 200,
              dados.count <= limite else { return nil }
        return dados
    }

    private static func baixarTexto(_ url: URL) async -> String? {
        guard let dados = await baixar(url, limite: 4_000_000) else { return nil }
        return String(data: dados, encoding: .utf8) ?? String(data: dados, encoding: .isoLatin1)
    }

    // MARK: - Imagem

    static func dimensoes(_ dados: Data) -> (CGFloat, CGFloat)? {
        guard let fonte = CGImageSourceCreateWithData(dados as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(fonte, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
              let h = props[kCGImagePropertyPixelHeight] as? CGFloat else { return nil }
        return (w, h)
    }

    /// Reduz para no máximo 900 px; mantém PNG quando tem transparência (garrafa recortada), senão JPEG.
    static func preparar(_ dados: Data) -> Data? {
        guard let fonte = CGImageSourceCreateWithData(dados as CFData, nil),
              let imagem = CGImageSourceCreateThumbnailAtIndex(fonte, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 900,
              ] as CFDictionary) else { return nil }

        let alfa = imagem.alphaInfo
        let temTransparencia = !(alfa == .none || alfa == .noneSkipFirst || alfa == .noneSkipLast)
        let tipo = (temTransparencia ? UTType.png : UTType.jpeg).identifier as CFString

        let saida = NSMutableData()
        guard let destino = CGImageDestinationCreateWithData(saida, tipo, 1, nil) else { return nil }
        CGImageDestinationAddImage(destino, imagem, temTransparencia ? nil : [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destino) else { return nil }
        return saida as Data
    }
}
