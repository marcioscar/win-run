import SwiftUI
import RealityKit
import SwiftData
import UIKit

/// A adega em 3D: gabinete de vidro fumê, prateleiras de madeira com frente de latão,
/// garrafas deitadas com o gargalo para fora (na cor do tipo do vinho) e cestos com as
/// garrafas de lado. Gira e dá zoom com os dedos; tocar numa garrafa (ou num lugar vazio)
/// chama `onTap`, como na `RackView`. O vinho em destaque sai um pouco da prateleira,
/// ganha um halo dourado, e as outras garrafas ficam apagadas.
struct Adega3DView: View {
    let cellar: Cellar
    var highlightedWine: Wine? = nil
    var selected: BottlePlacement? = nil
    var showEmptyHints = false
    var onTap: (_ row: Int, _ column: Int, _ placement: BottlePlacement?) -> Void

    @State private var cache = Cache3D()
    // giro e zoom feitos com os dedos (a câmera fica parada, quem gira é a adega)
    @State private var giro: SIMD2<Float> = [-0.20, 0.20]   // (em torno do eixo vertical, inclinação)
    @State private var giroInicio: SIMD2<Float>?
    @State private var zoom: Float = 1
    @State private var zoomInicio: Float?

    /// muda quando qualquer coisa que aparece na cena muda (para remontar só nessa hora)
    private var assinatura: String {
        let lugares = cellar.placements
            .map { "\($0.row).\($0.column).\($0.wine?.typeRaw ?? "")" }
            .sorted()
            .joined(separator: ",")
        let alvo = highlightedWine.map { "\($0.persistentModelID.hashValue)" } ?? "-"
        let sel = selected.map { "\($0.row).\($0.column)" } ?? "-"
        let fileiras = (0..<cellar.rows).map { "\(cellar.size(ofRow: $0))\(cellar.isBasket($0) ? "c" : "p")" }.joined()
        return "\(fileiras)|\(lugares)|\(alvo)|\(sel)|\(showEmptyHints)"
    }

    var body: some View {
        let chave = assinatura
        GeometryReader { geo in
            let proporcao = Float(max(geo.size.width, 1) / max(geo.size.height, 1))
            RealityView { content in
                content.camera = .virtual
                let raiz = Entity()
                raiz.name = "raiz"
                content.add(raiz)
                for luz in Cena3D.luzes() { content.add(luz) }
                let camera = PerspectiveCamera()
                camera.name = "camera"
                camera.camera.fieldOfViewInDegrees = Cena3D.campoDeVisao
                content.add(camera)
                montar(raiz, chave: chave)
                posicionar(raiz: raiz, camera: camera, proporcao: proporcao)
            } update: { content in
                guard let raiz = content.entities.first(where: { $0.name == "raiz" }),
                      let camera = content.entities.first(where: { $0.name == "camera" }) else { return }
                montar(raiz, chave: chave)
                posicionar(raiz: raiz, camera: camera, proporcao: proporcao)
            }
        }
        .gesture(
            SpatialTapGesture()
                .targetedToAnyEntity()
                .onEnded { valor in tocar(valor.entity) }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { v in
                    let inicio = giroInicio ?? giro
                    giroInicio = inicio
                    giro = [
                        min(max(inicio.x + Float(v.translation.width) / 220, -1.1), 1.1),
                        min(max(inicio.y + Float(v.translation.height) / 300, -0.15), 0.75),
                    ]
                }
                .onEnded { _ in giroInicio = nil }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in
                    let inicio = zoomInicio ?? zoom
                    zoomInicio = inicio
                    zoom = min(max(inicio * Float(v.magnification), 0.8), 3)
                }
                .onEnded { _ in zoomInicio = nil }
        )
        .onTapGesture(count: 2) {
            withAnimation { giro = [-0.20, 0.20]; zoom = 1 }
        }
        .overlay(alignment: .bottom) {
            Text("Arraste para girar · pinça para aproximar · toque duplo volta")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
                .padding(.bottom, 6)
                .allowsHitTesting(false)
        }
    }

    private func montar(_ raiz: Entity, chave: String) {
        guard cache.chave != chave else { return }
        cache.chave = chave
        raiz.children.removeAll()
        let adega = Cena3D.adega(cellar, destaque: highlightedWine, selecionada: selected, mostrarVazios: showEmptyHints)
        // centraliza pelo tamanho real (inclui números e letras) e guarda o tamanho para enquadrar
        let caixa = adega.visualBounds(relativeTo: nil)
        adega.position = -caixa.center
        cache.tamanho = caixa.extents
        raiz.addChild(adega)
    }

    /// Gira a adega e afasta a câmera o suficiente para ela caber inteira na tela.
    private func posicionar(raiz: Entity, camera: Entity, proporcao: Float) {
        raiz.orientation = simd_quatf(angle: giro.y, axis: [1, 0, 0]) * simd_quatf(angle: giro.x, axis: [0, 1, 0])
        let t = cache.tamanho
        // o maior "raio" visto de qualquer ângulo de giro permitido
        let largura = max(t.x, t.z) * 1.08
        let altura = t.y * 1.06 + t.z * 0.35
        let meio = tan(Cena3D.campoDeVisao * .pi / 360)
        let distancia = max(altura / 2 / meio, largura / 2 / (meio * proporcao)) + t.z / 2
        camera.position = [0, 0, distancia / zoom]
        camera.look(at: .zero, from: camera.position, relativeTo: nil)
    }

    /// Sobe pelos pais até achar a garrafa/lugar tocado ("g-3-2" ou "v-3-2").
    private func tocar(_ entidade: Entity) {
        var e: Entity? = entidade
        while let atual = e {
            let partes = atual.name.split(separator: "-")
            if partes.count == 3, partes[0] == "g" || partes[0] == "v",
               let r = Int(partes[1]), let c = Int(partes[2]) {
                onTap(r, c, cellar.placement(row: r, column: c))
                return
            }
            e = atual.parent
        }
    }
}

/// Guarda a última montagem (a RealityView chama `update` a cada mudança da tela).
@Observable
final class Cache3D {
    @ObservationIgnored var chave = ""
    @ObservationIgnored var tamanho: SIMD3<Float> = [0.6, 0.8, 0.4]
}

// MARK: - Montagem da cena

enum Cena3D {
    // medidas em metros (uma garrafa de 750 ml tem ~7,5 cm de diâmetro e ~30 cm)
    static let raio: Float = 0.037
    static let comprimento: Float = 0.30
    static let passoX: Float = 0.088          // de uma garrafa para a outra na prateleira
    static let alturaPrateleira: Float = 0.115 // de uma prateleira para a outra
    static let alturaCestoCamada: Float = 0.078
    static let profundidade: Float = 0.38
    static let campoDeVisao: Float = 30

    static func luzes() -> [Entity] {
        let sol = DirectionalLight()
        sol.light.intensity = 2600
        sol.look(at: .zero, from: [0.6, 1.4, 1.6], relativeTo: nil)

        let contra = DirectionalLight()
        contra.light.intensity = 900
        contra.look(at: .zero, from: [-1.0, 0.4, -0.6], relativeTo: nil)

        // luz quente de LED na frente, como numa adega climatizada
        let frente = PointLight()
        frente.light.color = UIColor(red: 1.0, green: 0.88, blue: 0.70, alpha: 1)
        frente.light.intensity = 4000
        frente.light.attenuationRadius = 3
        frente.position = [0, 0.3, 0.9]
        return [sol, contra, frente]
    }

    static func adega(_ cellar: Cellar, destaque: Wine?, selecionada: BottlePlacement?, mostrarVazios: Bool) -> Entity {
        let adega = Entity()
        let largura = Float(max(cellar.maxShelfSize, 3)) * passoX + 0.06

        // altura de cada fileira (a fileira 0 é a de cima)
        let alturas: [Float] = (0..<cellar.rows).map { r in
            if cellar.isBasket(r) {
                let camadas = camadasDoCesto(cellar.size(ofRow: r), largura: largura).count
                return Float(camadas) * alturaCestoCamada + 0.03
            }
            return alturaPrateleira
        }
        let alturaTotal = alturas.reduce(0, +) + 0.04
        var topo = alturaTotal / 2 - 0.02

        let algumDestaque = destaque != nil
        for r in 0..<cellar.rows {
            let h = alturas[r]
            let base = topo - h       // y do piso desta fileira
            let fileira = Entity()
            fileira.position = [0, base, 0]

            let temDestaque = algumDestaque && (0..<cellar.size(ofRow: r)).contains { c in
                cellar.placement(row: r, column: c)?.wine?.persistentModelID == destaque?.persistentModelID
            }
            // a prateleira com a garrafa procurada sai um pouco, como uma gaveta
            if temDestaque { fileira.position.z += 0.09 }

            fileira.addChild(prateleira(largura: largura, latao: temDestaque, cesto: cellar.isBasket(r)))
            // número da fileira gravado na frente de latão, à esquerda
            fileira.addChild(numeroFileira(r + 1, largura: largura))

            if cellar.isBasket(r) {
                montarCesto(fileira, cellar: cellar, row: r, largura: largura, destaque: destaque, mostrarVazios: mostrarVazios)
            } else {
                montarPrateleira(fileira, cellar: cellar, row: r, destaque: destaque, mostrarVazios: mostrarVazios)
            }
            adega.addChild(fileira)
            topo = base
        }

        // letras das posições embaixo da última prateleira
        if let ultima = (0..<cellar.rows).last(where: { !cellar.isBasket($0) }) {
            let n = cellar.size(ofRow: ultima)
            for c in 0..<n {
                adega.addChild(rotulo(Cellar.columnLetter(c), em: [x(c, de: n), -alturaTotal / 2 - 0.045, profundidade / 2], destaque: false))
            }
        }

        adega.addChild(gabinete(largura: largura, altura: alturaTotal))
        return adega
    }

    private static func x(_ c: Int, de n: Int) -> Float {
        (Float(c) - Float(n - 1) / 2) * passoX
    }

    // MARK: prateleiras

    private static func montarPrateleira(_ fileira: Entity, cellar: Cellar, row r: Int, destaque: Wine?, mostrarVazios: Bool) {
        let n = cellar.size(ofRow: r)
        let y = raio + 0.012
        // base da garrafa: o gargalo passa uns 5 cm da frente da prateleira, como numa adega de verdade
        let fundo = profundidade / 2 + 0.05 - 0.29
        for c in 0..<n {
            let p = cellar.placement(row: r, column: c)
            let lugar = Entity()
            lugar.position = [x(c, de: n), y, 0]
            if let vinho = p?.wine {
                lugar.name = "g-\(r)-\(c)"
                let alvo = destaque?.persistentModelID == vinho.persistentModelID
                let g = garrafa(vinho.wineType, apagada: destaque != nil && !alvo, brilho: alvo)
                // deitada, gargalo para a frente
                g.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                g.position = [0, 0, fundo + (alvo ? 0.07 : 0)]
                lugar.addChild(g)
                // brilho atrás do ombro: o gargalo e a cápsula ficam na frente dele
                if alvo { lugar.addChild(halo(z: fundo + 0.07 + 0.20)) }
            } else {
                lugar.name = "v-\(r)-\(c)"
                lugar.addChild(vazio(mostrar: mostrarVazios, deFrente: true))
            }
            lugar.components.set(CollisionComponent(shapes: [.generateBox(width: passoX, height: alturaPrateleira - 0.01, depth: comprimento)]))
            lugar.components.set(InputTargetComponent())
            fileira.addChild(lugar)
        }
    }

    /// Quantas garrafas vão em cada camada do cesto (de baixo para cima, cada uma com uma a menos, em pirâmide).
    static func camadasDoCesto(_ n: Int, largura: Float) -> [Int] {
        var cabe = max(1, Int((largura - 0.03) / passoX))
        var resto = n, camadas: [Int] = []
        while resto > 0 {
            let k = min(resto, cabe)
            camadas.append(k)
            resto -= k
            cabe = max(1, cabe - 1)
        }
        return camadas.isEmpty ? [0] : camadas
    }

    /// Cesto: garrafas deitadas lado a lado com o gargalo para fora; se não cabem, empilha em pirâmide
    /// (cada garrafa de cima apoiada entre duas de baixo). Todas ficam visíveis e dá para tocar em cada uma.
    private static func montarCesto(_ fileira: Entity, cellar: Cellar, row r: Int, largura: Float, destaque: Wine?, mostrarVazios: Bool) {
        let camadas = camadasDoCesto(cellar.size(ofRow: r), largura: largura)
        let fundo = profundidade / 2 + 0.03 - 0.29
        var c = 0
        for (k, naCamada) in camadas.enumerated() {
            for i in 0..<naCamada {
                let lugar = Entity()
                lugar.position = [x(i, de: naCamada), raio + 0.012 + Float(k) * (alturaCestoCamada - 0.012), 0]
                if let vinho = cellar.placement(row: r, column: c)?.wine {
                    lugar.name = "g-\(r)-\(c)"
                    let alvo = destaque?.persistentModelID == vinho.persistentModelID
                    let g = garrafa(vinho.wineType, apagada: destaque != nil && !alvo, brilho: alvo)
                    g.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                    g.position = [0, 0, fundo + (alvo ? 0.07 : 0)]
                    lugar.addChild(g)
                    if alvo { lugar.addChild(halo(z: fundo + 0.07 + 0.20)) }
                } else {
                    lugar.name = "v-\(r)-\(c)"
                    if k == 0 { lugar.addChild(vazio(mostrar: mostrarVazios, deFrente: true)) }
                    else if mostrarVazios { lugar.addChild(vazio(mostrar: true, deFrente: false)) }
                }
                lugar.components.set(CollisionComponent(shapes: [.generateBox(width: passoX, height: alturaCestoCamada - 0.006, depth: comprimento)]))
                lugar.components.set(InputTargetComponent())
                fileira.addChild(lugar)
                c += 1
            }
        }
    }

    private static func prateleira(largura: Float, latao: Bool, cesto: Bool) -> Entity {
        let e = Entity()
        // ripas de madeira
        let madeira = ModelEntity(mesh: Malhas.shared.caixa(largura, 0.012, profundidade), materials: [Materiais.madeira])
        madeira.position = [0, 0.006, 0]
        e.addChild(madeira)
        // frente de latão (dourada e mais clara na prateleira que saiu)
        let frente = ModelEntity(mesh: Malhas.shared.caixa(largura, 0.022, 0.008),
                                 materials: [latao ? Materiais.douradoAceso : Materiais.latao])
        frente.position = [0, 0.011, profundidade / 2 + 0.004]
        e.addChild(frente)
        if cesto {
            // laterais baixas de arame
            for lado: Float in [-1, 1] {
                let grade = ModelEntity(mesh: Malhas.shared.caixa(0.006, 0.06, profundidade), materials: [Materiais.latao])
                grade.position = [lado * (largura / 2 - 0.003), 0.03, 0]
                e.addChild(grade)
            }
        }
        return e
    }

    private static func gabinete(largura: Float, altura: Float) -> Entity {
        let e = Entity()
        let L = largura + 0.04, A = altura + 0.04, P = profundidade + 0.04
        // fundo escuro
        let fundo = ModelEntity(mesh: Malhas.shared.caixa(L, A, 0.012), materials: [Materiais.fundo])
        fundo.position = [0, 0, -P / 2]
        e.addChild(fundo)
        // laterais, teto e piso de vidro fumê
        for lado: Float in [-1, 1] {
            let v = ModelEntity(mesh: Malhas.shared.caixa(0.008, A, P), materials: [Materiais.vidroFume])
            v.position = [lado * L / 2, 0, 0]
            e.addChild(v)
            let h = ModelEntity(mesh: Malhas.shared.caixa(L, 0.012, P), materials: [Materiais.metalEscuro])
            h.position = [0, lado * A / 2, 0]
            e.addChild(h)
        }
        // moldura da porta (só o contorno, para não esconder as garrafas)
        for lado: Float in [-1, 1] {
            let montante = ModelEntity(mesh: Malhas.shared.caixa(0.018, A, 0.018), materials: [Materiais.metalEscuro])
            montante.position = [lado * L / 2, 0, P / 2]
            e.addChild(montante)
        }
        return e
    }

    private static func numeroFileira(_ n: Int, largura: Float) -> Entity {
        let malha = MeshResource.generateText("\(n)", extrusionDepth: 0.001,
                                              font: .systemFont(ofSize: 0.019, weight: .bold),
                                              alignment: .center)
        let e = ModelEntity(mesh: malha, materials: [Materiais.gravado])
        let b = malha.bounds
        e.position = [-largura / 2 + 0.022 - b.center.x, 0.011 - b.center.y, profundidade / 2 + 0.0085]
        return e
    }

    private static func rotulo(_ texto: String, em p: SIMD3<Float>, destaque: Bool) -> Entity {
        let malha = MeshResource.generateText(texto, extrusionDepth: 0.002,
                                              font: .systemFont(ofSize: 0.032, weight: .semibold),
                                              alignment: .center)
        let e = ModelEntity(mesh: malha, materials: [destaque ? Materiais.douradoAceso : Materiais.textoClaro])
        let b = malha.bounds
        e.position = p - [b.center.x, b.center.y, 0]
        return e
    }

    // MARK: garrafa

    /// Garrafa em pé (base em y = 0, gargalo para +y). Quem chama deita.
    static func garrafa(_ tipo: WineType, apagada: Bool, brilho: Bool) -> Entity {
        let m = Malhas.shared
        let vidro = Materiais.vidro(tipo, apagada: apagada, brilho: brilho)
        let e = Entity()

        let corpo = ModelEntity(mesh: m.corpo, materials: [vidro])
        corpo.position.y = 0.095
        let ombro = ModelEntity(mesh: m.ombro, materials: [vidro])
        ombro.position.y = 0.19
        ombro.scale = [1, 0.75, 1]
        let gargalo = ModelEntity(mesh: m.gargalo, materials: [vidro])
        gargalo.position.y = 0.24
        let capsula = ModelEntity(mesh: m.capsula, materials: [Materiais.capsula(tipo, apagada: apagada)])
        capsula.position.y = 0.268
        let rotulo = ModelEntity(mesh: m.rotulo, materials: [Materiais.papel(apagada: apagada)])
        rotulo.position.y = 0.085
        [corpo, ombro, gargalo, capsula, rotulo].forEach { e.addChild($0) }
        return e
    }

    /// Halo dourado em volta do gargalo da garrafa procurada (de frente para quem olha).
    private static func halo(z: Float) -> Entity {
        let disco = ModelEntity(mesh: Malhas.shared.halo, materials: [Materiais.halo])
        disco.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        disco.position = [0, 0, z]
        return disco
    }

    /// Lugar vazio: um círculo discreto (mais forte quando você está guardando/movendo uma garrafa).
    private static func vazio(mostrar: Bool, deFrente: Bool) -> Entity {
        let disco = ModelEntity(mesh: Malhas.shared.vazio, materials: [mostrar ? Materiais.vazioAceso : Materiais.vazio])
        // deitado sobre a madeira, perto da frente
        disco.position = deFrente ? [0, -raio - 0.004, profundidade / 2 - 0.06] : [0, -raio, 0]
        return disco
    }
}

// MARK: - Malhas e materiais (criados uma vez só)

@MainActor
final class Malhas {
    static let shared = Malhas()
    let corpo = MeshResource.generateCylinder(height: 0.19, radius: Cena3D.raio)
    let ombro = MeshResource.generateSphere(radius: Cena3D.raio)
    let gargalo = MeshResource.generateCylinder(height: 0.085, radius: 0.0135)
    let capsula = MeshResource.generateCylinder(height: 0.045, radius: 0.0148)
    let rotulo = MeshResource.generateCylinder(height: 0.075, radius: Cena3D.raio + 0.0006)
    let halo = MeshResource.generateCylinder(height: 0.001, radius: 0.047)
    let vazio = MeshResource.generateCylinder(height: 0.001, radius: 0.022)
    private var caixas: [String: MeshResource] = [:]

    func caixa(_ l: Float, _ a: Float, _ p: Float) -> MeshResource {
        let k = "\(l)x\(a)x\(p)"
        if let m = caixas[k] { return m }
        let m = MeshResource.generateBox(width: l, height: a, depth: p, cornerRadius: min(l, a, p) * 0.2)
        caixas[k] = m
        return m
    }
}

@MainActor
enum Materiais {
    static func cor(_ tipo: WineType) -> UIColor {
        switch tipo {
        case .tinto: UIColor(red: 0.20, green: 0.03, blue: 0.07, alpha: 1)
        case .branco: UIColor(red: 0.86, green: 0.76, blue: 0.38, alpha: 1)
        case .rose: UIColor(red: 0.96, green: 0.62, blue: 0.66, alpha: 1)
        case .espumante: UIColor(red: 0.16, green: 0.30, blue: 0.14, alpha: 1)
        case .sobremesa: UIColor(red: 0.92, green: 0.64, blue: 0.16, alpha: 1)
        case .fortificado: UIColor(red: 0.36, green: 0.13, blue: 0.05, alpha: 1)
        }
    }

    private static let dourado = UIColor(red: 0.95, green: 0.76, blue: 0.36, alpha: 1)
    private static var vidros: [String: RealityKit.Material] = [:]

    static func vidro(_ tipo: WineType, apagada: Bool, brilho: Bool) -> RealityKit.Material {
        let k = "\(tipo.rawValue)\(apagada)\(brilho)"
        if let m = vidros[k] { return m }
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: cor(tipo))
        m.roughness = 0.12
        m.metallic = 0.0
        m.clearcoat = 1.0
        m.clearcoatRoughness = 0.04
        m.specular = 0.8
        if apagada { m.blending = .transparent(opacity: 0.16) }
        if brilho {
            m.emissiveColor = .init(color: dourado)
            m.emissiveIntensity = 0.35
        }
        vidros[k] = m
        return m
    }

    static func capsula(_ tipo: WineType, apagada: Bool) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        let c: UIColor = switch tipo {
        case .espumante, .sobremesa: dourado
        case .branco: UIColor(red: 0.80, green: 0.80, blue: 0.78, alpha: 1)
        case .rose: UIColor(red: 0.92, green: 0.88, blue: 0.84, alpha: 1)
        default: UIColor(red: 0.42, green: 0.05, blue: 0.10, alpha: 1)
        }
        m.baseColor = .init(tint: c)
        m.metallic = 0.85
        m.roughness = 0.3
        if apagada { m.blending = .transparent(opacity: 0.16) }
        return m
    }

    static func papel(apagada: Bool) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(red: 0.95, green: 0.91, blue: 0.82, alpha: 1))
        m.roughness = 0.85
        if apagada { m.blending = .transparent(opacity: 0.12) }
        return m
    }

    static let madeira: RealityKit.Material = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(red: 0.45, green: 0.30, blue: 0.18, alpha: 1))
        m.roughness = 0.7
        return m
    }()

    static let latao: RealityKit.Material = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(red: 0.72, green: 0.56, blue: 0.32, alpha: 1))
        m.metallic = 0.9
        m.roughness = 0.35
        return m
    }()

    static let douradoAceso: RealityKit.Material = UnlitMaterial(color: dourado)

    static let halo: RealityKit.Material = {
        var m = UnlitMaterial(color: dourado)
        m.blending = .transparent(opacity: 0.32)
        return m
    }()

    static let vazio: RealityKit.Material = {
        var m = UnlitMaterial(color: .white)
        m.blending = .transparent(opacity: 0.10)
        return m
    }()

    static let vazioAceso: RealityKit.Material = {
        var m = UnlitMaterial(color: dourado)
        m.blending = .transparent(opacity: 0.6)
        return m
    }()

    static let fundo: RealityKit.Material = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(white: 0.06, alpha: 1))
        m.roughness = 0.9
        return m
    }()

    static let metalEscuro: RealityKit.Material = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(white: 0.12, alpha: 1))
        m.metallic = 0.8
        m.roughness = 0.4
        return m
    }()

    static let vidroFume: RealityKit.Material = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(white: 0.55, alpha: 1))
        m.roughness = 0.05
        m.blending = .transparent(opacity: 0.12)
        return m
    }()

    /// número "gravado" no latão
    static let gravado: RealityKit.Material = UnlitMaterial(color: UIColor(red: 0.22, green: 0.12, blue: 0.04, alpha: 1))

    static let textoClaro: RealityKit.Material = UnlitMaterial(color: UIColor(white: 1, alpha: 0.7))
}
