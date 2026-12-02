import Foundation
import ImageIO
import CoreGraphics

/// Recortes da foto oficial da garrafa para o desenho da adega (com cache, para não recortar a cada desenho).
enum ImagensAdega {
    private final class Caixa {
        let imagem: CGImage
        init(_ imagem: CGImage) { self.imagem = imagem }
    }
    private static let cache = NSCache<NSString, Caixa>()

    /// A garrafa inteira (para o cesto, deitada).
    static func garrafa(_ dados: Data) -> CGImage? {
        memorizar(dados, "garrafa") { decodificar(dados) }
    }

    /// Só a garrafa em pé (alta e estreita) serve para deitar no cesto; rótulo solto não.
    static func ehGarrafaEmPe(_ dados: Data) -> Bool {
        guard let g = garrafa(dados) else { return false }
        return Double(g.height) / Double(g.width) >= 1.8
    }

    /// O rótulo recortado no formato do lugar da prateleira (`proporcao` = altura ÷ largura; 1 = quadrado).
    /// Na foto da garrafa em pé, localiza a faixa clara do rótulo e recorta só ela, centralizada.
    static func rotulo(_ dados: Data, proporcao: CGFloat = 1, area: CGRect? = nil) -> CGImage? {
        memorizar(dados, "rotulo-v5-\(proporcao)-\(area.map { "\($0)" } ?? "")") {
            guard let g = decodificar(dados) else { return nil }
            let w = CGFloat(g.width), h = CGFloat(g.height)

            if let area {
                // foto tirada: recorte na largura do rótulo (sem o fundo dos lados)
                let caixa = CGRect(x: area.minX * w, y: area.minY * h, width: area.width * w, height: area.height * h)
                var largura = caixa.width
                var altura = largura * proporcao
                if altura > h { altura = h; largura = altura / proporcao }
                // rótulo mais alto que o espaço: fica com a parte de cima (onde está o nome);
                // mais baixo: centraliza nele
                let y0 = altura <= caixa.height ? caixa.minY : caixa.midY - altura / 2
                let x = min(max(0, caixa.midX - largura / 2), w - largura)
                let y = min(max(0, y0), h - altura)
                return g.cropping(to: CGRect(x: x, y: y, width: largura, height: altura).integral)
            }

            guard h / w >= 1.8 else {
                // já é um rótulo/foto: recorte do centro no formato pedido
                let largura = min(w, h / proporcao), altura = largura * proporcao
                return g.cropping(to: CGRect(x: (w - largura) / 2, y: (h - altura) / 2, width: largura, height: altura).integral)
            }

            // garrafa em pé: faixa do rótulo (ou, se não achar, a região onde ele costuma ficar)
            let faixa = faixaDoRotulo(g) ?? (h * 0.45 ... h * 0.72)
            let alturaRotulo = faixa.upperBound - faixa.lowerBound
            let larguraMax = w * 0.88                     // a garrafa ocupa quase toda a largura da foto

            var altura = alturaRotulo
            var largura = altura / proporcao
            if largura > larguraMax {
                // rótulo mais largo que o espaço: usa a largura toda e centraliza na faixa
                largura = larguraMax
                altura = largura * proporcao
            }
            // rótulo mais alto que o espaço (ex.: Catena): fica com a parte de cima, onde está o nome
            let y = altura >= alturaRotulo
                ? faixa.lowerBound + (alturaRotulo - altura) / 2
                : faixa.lowerBound
            let recorte = CGRect(x: (w - largura) / 2, y: max(0, min(h - altura, y)), width: largura, height: altura)
            return g.cropping(to: recorte.integral)
        }
    }

    /// Procura, de cima para baixo, a faixa mais alta de linhas claras no meio da garrafa (o papel do rótulo).
    /// Devolve o intervalo em pixels (a partir do topo) ou nil se não houver uma faixa clara convincente.
    static func faixaDoRotulo(_ g: CGImage) -> ClosedRange<CGFloat>? {
        let colunas = 40
        let linhas = max(80, Int(Double(colunas) * Double(g.height) / Double(g.width)))
        var px = [UInt8](repeating: 0, count: colunas * linhas * 4)
        guard let ctx = CGContext(data: &px, width: colunas, height: linhas, bitsPerComponent: 8, bytesPerRow: colunas * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(g, in: CGRect(x: 0, y: 0, width: colunas, height: linhas))

        // linha "clara": pelo menos 40% dos pontos do miolo da garrafa (20%–80% da largura) são claros
        // (o texto escuro do rótulo ocupa só parte da linha; o vidro escuro ocupa a linha toda)
        var clara = [Bool](repeating: false, count: linhas)
        for l in 0..<linhas {
            var claros = 0.0, n = 0.0
            for c in (colunas * 2 / 10)..<(colunas * 8 / 10) {
                let i = (l * colunas + c) * 4
                let a = Double(px[i + 3])
                guard a > 160 else { continue }
                let r = Double(px[i]), gg = Double(px[i + 1]), b = Double(px[i + 2])
                let luminancia = (0.299 * r + 0.587 * gg + 0.114 * b) / a   // desfaz o alfa pré-multiplicado
                if luminancia > 0.6 { claros += 1 }
                n += 1
            }
            clara[l] = n > 0 && claros / n >= 0.4
        }
        let tolerancia = max(3, linhas / 20)   // até ~5% da altura de "falha" (letras grandes e escuras)

        // maior sequência de linhas claras, tolerando falhas curtas
        var melhor: (Int, Int)? = nil
        var inicio: Int? = nil, falhas = 0, ultimaClara = 0
        for l in 0...linhas {
            if l < linhas, clara[l] {
                if inicio == nil { inicio = l }
                falhas = 0; ultimaClara = l
            } else if let i = inicio {
                falhas += 1
                if falhas > tolerancia || l == linhas {
                    if (ultimaClara - i) > (melhor.map { $0.1 - $0.0 } ?? 0) { melhor = (i, ultimaClara) }
                    inicio = nil; falhas = 0
                }
            }
        }
        guard let (a, b) = melhor, Double(b - a + 1) / Double(linhas) >= 0.08 else { return nil }
        let escala = CGFloat(g.height) / CGFloat(linhas)
        return (CGFloat(a) * escala) ... (CGFloat(b + 1) * escala)
    }

    private static func decodificar(_ dados: Data) -> CGImage? {
        guard let fonte = CGImageSourceCreateWithData(dados as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(fonte, 0, nil)
    }

    private static func memorizar(_ dados: Data, _ tipo: String, _ criar: () -> CGImage?) -> CGImage? {
        let chave = "\(tipo)-\(dados.count)-\(dados.prefix(256).hashValue)-\(dados.suffix(256).hashValue)" as NSString
        if let pronta = cache.object(forKey: chave) { return pronta.imagem }
        guard let nova = criar() else { return nil }
        cache.setObject(Caixa(nova), forKey: chave)
        return nova
    }
}

extension Wine {
    /// Imagem para o rótulo na adega: a foto oficial da garrafa ou, se não houver, a foto que você tirou.
    var imagemRotulo: Data? { bottleImage ?? photo }

    /// Onde está o rótulo na foto tirada (achado pelo Vision); só vale quando não há foto oficial.
    var areaDoRotulo: CGRect? { bottleImage == nil ? RecorteRotulo.area(rotuloArea) : nil }
}
