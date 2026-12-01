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
    static func rotulo(_ dados: Data, proporcao: CGFloat = 1) -> CGImage? {
        memorizar(dados, "rotulo-\(proporcao)") {
            guard let g = decodificar(dados) else { return nil }
            let w = CGFloat(g.width), h = CGFloat(g.height)
            var largura: CGFloat
            let centroY: CGFloat
            if h / w >= 1.8 {
                // garrafa em pé: o rótulo costuma ficar entre 45% e 80% da altura, com o nome na parte de cima
                largura = w * 0.9
                centroY = h * (proporcao > 1 ? 0.6 : 0.55)
            } else {
                // já é um rótulo/foto: recorte do centro
                largura = min(w, h / proporcao)
                centroY = h / 2
            }
            var altura = largura * proporcao
            if altura > h { altura = h; largura = h / proporcao }
            let recorte = CGRect(x: (w - largura) / 2, y: max(0, min(h - altura, centroY - altura / 2)),
                                 width: largura, height: altura)
            return g.cropping(to: recorte.integral)
        }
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
