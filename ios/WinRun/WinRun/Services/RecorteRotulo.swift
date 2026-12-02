import Foundation
import ImageIO
import Vision

/// Localiza o rótulo numa foto tirada pelo usuário (onde há texto: nome, uva, safra…),
/// para a adega mostrar só o rótulo — sem a mesa, a cozinha ou o vidro da garrafa.
/// Roda no aparelho (Vision), sem internet, fora da thread principal.
nonisolated enum RecorteRotulo {
    /// Área do rótulo, normalizada (0–1) e com origem no canto de cima à esquerda; nil se não achou.
    @concurrent static func area(da foto: Data) async -> CGRect? {
        guard let fonte = CGImageSourceCreateWithData(foto as CFData, nil),
              let imagem = CGImageSourceCreateThumbnailAtIndex(fonte, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1200,
              ] as CFDictionary) else { return nil }

        // 1) texto do rótulo
        let texto = VNRecognizeTextRequest()
        texto.recognitionLevel = .accurate
        texto.usesLanguageCorrection = false
        texto.minimumTextHeight = 0.012
        // 2) reserva: o objeto que mais chama atenção na foto
        let saliencia = VNGenerateObjectnessBasedSaliencyImageRequest()

        let handler = VNImageRequestHandler(cgImage: imagem, options: [:])
        try? handler.perform([texto, saliencia])

        let caixas = (texto.results ?? [])
            .filter { ($0.topCandidates(1).first?.confidence ?? 0) > 0.3 && $0.boundingBox.height > 0.008 }
            .map(\.boundingBox)

        var uniao: CGRect?
        if !caixas.isEmpty {
            uniao = principalGrupo(caixas)
        } else if let objeto = (saliencia.results?.first as? VNSaliencyImageObservation)?.salientObjects?.first {
            uniao = objeto.boundingBox
        }
        guard var area = uniao else { return nil }

        // Vision usa origem embaixo à esquerda → converte para em cima à esquerda
        area = CGRect(x: area.minX, y: 1 - area.maxY, width: area.width, height: area.height)
        // o texto lido pode ser só parte do rótulo: estende enquanto o papel continuar (mesma cor)
        area = estenderPeloPapel(area, imagem)
        // margem em volta (o rótulo é um pouco maior que as letras)
        area = area.insetBy(dx: -area.width * 0.04 - 0.005, dy: -area.height * 0.04 - 0.005)
        area = area.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard area.width > 0.08, area.height > 0.05 else { return nil }
        return area
    }

    /// Estende a área para cima e para baixo enquanto as linhas tiverem a cor do papel do rótulo
    /// (o "CATENA" em letras espaçadas, por exemplo, às vezes não é lido como texto).
    private static func estenderPeloPapel(_ area: CGRect, _ imagem: CGImage) -> CGRect {
        let colunas = 80
        let linhas = max(80, Int(Double(colunas) * Double(imagem.height) / Double(imagem.width)))
        var px = [UInt8](repeating: 0, count: colunas * linhas * 4)
        guard let ctx = CGContext(data: &px, width: colunas, height: linhas, bitsPerComponent: 8, bytesPerRow: colunas * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return area }
        ctx.draw(imagem, in: CGRect(x: 0, y: 0, width: colunas, height: linhas))

        let c0 = max(0, Int(area.minX * CGFloat(colunas))), c1 = min(colunas, max(c0 + 1, Int(area.maxX * CGFloat(colunas))))
        func corDaLinha(_ l: Int) -> (Double, Double, Double) {
            var r = 0.0, g = 0.0, b = 0.0
            for c in c0..<c1 {
                let i = (l * colunas + c) * 4
                r += Double(px[i]); g += Double(px[i + 1]); b += Double(px[i + 2])
            }
            let n = Double(c1 - c0) * 255
            return (r / n, g / n, b / n)
        }
        func distancia(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
            abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2)
        }

        var topo = max(0, Int(area.minY * CGFloat(linhas)))
        var base = min(linhas - 1, Int(area.maxY * CGFloat(linhas)))
        guard base > topo else { return area }
        // cor de referência: a mediana das linhas da área (o papel, não as letras)
        let cores = (topo...base).map(corDaLinha).sorted { ($0.0 + $0.1 + $0.2) < ($1.0 + $1.1 + $1.2) }
        let papel = cores[cores.count / 2]
        let limite = (base - topo) * 2          // no máximo o dobro da altura original para cada lado
        let tolerancia = max(3, linhas / 25)    // falhas curtas (desenho, letra grande, friso) não param a busca
        // anda numa direção enquanto o papel continuar; devolve a última linha que ainda era papel
        func estender(de inicio: Int, passo: Int) -> Int {
            var ultimaBoa = inicio, l = inicio + passo, falhas = 0
            while l >= 0, l < linhas, abs(l - inicio) <= limite {
                if distancia(corDaLinha(l), papel) < 0.35 { ultimaBoa = l; falhas = 0 } else {
                    falhas += 1
                    if falhas > tolerancia { break }
                }
                l += passo
            }
            return ultimaBoa
        }
        topo = estender(de: topo, passo: -1)
        base = estender(de: base, passo: 1)
        return CGRect(x: area.minX, y: CGFloat(topo) / CGFloat(linhas),
                      width: area.width, height: CGFloat(base - topo + 1) / CGFloat(linhas))
    }

    /// União das caixas de texto que formam o rótulo, ignorando texto solto longe dele
    /// (ex.: um contrarrótulo, um jornal na mesa). Fica com o grupo que tem mais texto.
    private static func principalGrupo(_ caixas: [CGRect]) -> CGRect {
        var grupos = caixas.map { (area: $0, peso: $0.width * $0.height) }
        // junta grupos próximos até não mudar mais (as linhas de um rótulo ficam todas juntas)
        var mudou = true
        while mudou {
            mudou = false
            externo: for i in grupos.indices {
                for j in grupos.indices where j > i {
                    if grupos[i].area.insetBy(dx: -0.06, dy: -0.06).intersects(grupos[j].area) {
                        grupos[i] = (grupos[i].area.union(grupos[j].area), grupos[i].peso + grupos[j].peso)
                        grupos.remove(at: j)
                        mudou = true
                        break externo
                    }
                }
            }
        }
        return grupos.max { $0.peso < $1.peso }?.area ?? caixas[0]
    }

    // MARK: - Guardar no vinho (texto simples, para não mudar o banco de dados)

    static func texto(_ area: CGRect?) -> String {
        guard let a = area else { return "-" }   // "-" = já tentou e não achou (não tenta de novo)
        return String(format: "%.4f %.4f %.4f %.4f", a.minX, a.minY, a.width, a.height)
    }

    static func area(_ texto: String) -> CGRect? {
        let n = texto.split(separator: " ").compactMap { Double($0) }
        guard n.count == 4 else { return nil }
        return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    }
}
