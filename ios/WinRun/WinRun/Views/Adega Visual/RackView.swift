import SwiftUI
import SwiftData

private let dourado = Color(red: 0.82, green: 0.55, blue: 0.10)

/// A adega vista de frente: fileiras numeradas, posições com letras, e cada garrafa
/// como o fundo da garrafa na prateleira, na cor do tipo do vinho.
struct RackView: View {
    let cellar: Cellar
    /// garrafas deste vinho ficam em destaque (as outras ficam apagadas)
    var highlightedWine: Wine? = nil
    var selected: BottlePlacement? = nil
    /// destaca os lugares vazios (ao mover ou guardar uma garrafa)
    var showEmptyHints = false
    var onTap: (_ row: Int, _ column: Int, _ placement: BottlePlacement?) -> Void

    @AppStorage("painelAdega") private var painelRaw = PainelAdega.vidro.rawValue
    @AppStorage("estiloGarrafa") private var estiloRaw = EstiloGarrafa.retrato.rawValue

    // margens: fora do painel e dentro dele
    static let margemExterna: CGFloat = 12
    static let margemInterna: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let n = CGFloat(max(cellar.maxShelfSize, 2))
            let rotulo = RackGrid.larguraRotulo
            let disponivel = geo.size.width - 2 * Self.margemExterna - 2 * Self.margemInterna - rotulo
            // garrafa + espaço (20% da garrafa) preenchendo a largura
            let ideal = disponivel / (n * 1.2)
            let slot = min(88, max(34, ideal))
            RackGrid(cellar: cellar, highlightedWine: highlightedWine, selected: selected,
                     showEmptyHints: showEmptyHints, onTap: onTap,
                     slot: slot, cabeNaLargura: ideal >= 34,
                     painel: PainelAdega(rawValue: painelRaw) ?? .vidro,
                     estilo: EstiloGarrafa(rawValue: estiloRaw) ?? .redondo)
        }
    }
}

/// O desenho da adega, com o tamanho da garrafa já calculado.
private struct RackGrid: View {
    let cellar: Cellar
    var highlightedWine: Wine?
    var selected: BottlePlacement?
    var showEmptyHints: Bool
    var onTap: (_ row: Int, _ column: Int, _ placement: BottlePlacement?) -> Void
    let slot: CGFloat
    let cabeNaLargura: Bool
    var painel: PainelAdega = .vidro
    var estilo: EstiloGarrafa = .redondo

    static let larguraRotulo: CGFloat = 0
    private var gap: CGFloat { (slot * 0.2).rounded() }
    private var labelWidth: CGFloat { Self.larguraRotulo }
    private var fonteRotulo: Font { .system(size: max(11, slot * 0.26), weight: .semibold) }

    var body: some View {
        let porLugar = Dictionary(cellar.placements.map { ("\($0.row)-\($0.column)", $0) },
                                  uniquingKeysWith: { primeiro, _ in primeiro })

        Group {
            if cabeNaLargura {
                // se a adega inteira cabe na altura, as fileiras se espalham e preenchem a tela;
                // se não cabe, rola na vertical
                ViewThatFits(in: .vertical) {
                    painel(porLugar, expandir: true)
                    ScrollView(.vertical, showsIndicators: false) {
                        painel(porLugar, expandir: false)
                    }
                }
            } else {
                ScrollView([.horizontal, .vertical], showsIndicators: false) {
                    painel(porLugar, expandir: false)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selected?.persistentModelID)
    }

    private func painel(_ porLugar: [String: BottlePlacement], expandir: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<cellar.rows, id: \.self) { r in
                Group {
                    if cellar.isBasket(r) {
                        cesto(r, porLugar)
                    } else {
                        prateleira(r, porLugar)
                    }
                }
                // ao expandir, cada fileira ganha uma fatia da altura e a garrafa "assenta" na prateleira
                .frame(maxHeight: expandir ? .infinity : nil, alignment: .bottom)
            }
        }
        .padding(RackView.margemInterna)
        .environment(\.colorScheme, painel.claro ? .light : .dark)
        .frame(maxWidth: cabeNaLargura ? .infinity : nil, alignment: .center)   // grade centralizada no painel
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: painel.fundo,
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    // reflexo do vidro: brilho diagonal sutil no alto
                    if painel == .vidro {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.02), .clear],
                                                 startPoint: .topLeading, endPoint: UnitPoint(x: 0.6, y: 0.35)))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(painel.borda, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
        )
        .padding(RackView.margemExterna)
    }

    /// largura total do desenho (a prateleira mais larga)
    private var larguraUtil: CGFloat {
        let n = CGFloat(max(cellar.maxShelfSize, 2))
        return n * slot + (n - 1) * gap
    }

    private func estado(_ p: BottlePlacement?) -> (selecionada: Bool, destacada: Bool, apagada: Bool) {
        let destacada = p != nil && highlightedWine != nil
            && p?.wine?.persistentModelID == highlightedWine?.persistentModelID
        return (p != nil && p?.persistentModelID == selected?.persistentModelID,
                destacada,
                highlightedWine != nil && p != nil && !destacada)
    }

    // MARK: - Prateleira (garrafas de frente)

    private func prateleira(_ r: Int, _ porLugar: [String: BottlePlacement]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: gap) {
                ForEach(0..<cellar.size(ofRow: r), id: \.self) { c in
                    let p = porLugar["\(r)-\(c)"]
                    let e = estado(p)
                    BottleSlot(wine: p?.wine, estilo: estilo, isSelected: e.selecionada, isHighlighted: e.destacada,
                               isDimmed: e.apagada, showEmptyHint: showEmptyHints,
                               codigo: "\(Cellar.columnLetter(c))\(r + 1)")
                        .frame(width: slot, height: slot * estilo.proporcao)
                        .contentShape(Rectangle())
                        .onTapGesture { onTap(r, c, p) }
                        .accessibilityElement()
                        .accessibilityLabel(rotuloAcessivel(r, c, p))
                        .accessibilityAddTraits(.isButton)
                }
            }
            // a prateleira (sempre na largura da adega)
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Tema.latao, Color(red: 0.48, green: 0.35, blue: 0.18)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: larguraUtil + 8, height: max(4, slot * 0.08))
                .padding(.leading, -4)
                .padding(.top, slot * 0.12)
                .padding(.bottom, slot * 0.26)
        }
    }

    // MARK: - Cesto (garrafas deitadas de lado)

    private func cesto(_ r: Int, _ porLugar: [String: BottlePlacement]) -> some View {
        let garrafaW = slot * 2 + gap
        let garrafaH = slot * 0.72
        let porLinha = max(1, Int((larguraUtil - slot * 0.3 + gap) / (garrafaW + gap)))  // cabe dentro do cesto (com margem)
        let total = cellar.size(ofRow: r)
        let linhas = Int((Double(total) / Double(porLinha)).rounded(.up))

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: slot * 0.15) {
                ForEach(0..<linhas, id: \.self) { linha in
                    HStack(spacing: gap) {
                        ForEach(linha * porLinha ..< min(total, (linha + 1) * porLinha), id: \.self) { c in
                            let p = porLugar["\(r)-\(c)"]
                            let e = estado(p)
                            SideBottleSlot(wine: p?.wine, isSelected: e.selecionada, isHighlighted: e.destacada,
                                           isDimmed: e.apagada, showEmptyHint: showEmptyHints, codigo: "\(c + 1)")
                                .frame(width: garrafaW, height: garrafaH)
                                .contentShape(Rectangle())
                                .onTapGesture { onTap(r, c, p) }
                                .accessibilityElement()
                                .accessibilityLabel(rotuloAcessivel(r, c, p))
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }
            }
            .padding(slot * 0.22)
            .frame(width: larguraUtil + 8, alignment: .leading)
            .background(CestoAramado())
            .padding(.leading, -4)
        }
        .padding(.top, 2)
        .padding(.bottom, 12)
    }

    private func rotuloAcessivel(_ r: Int, _ c: Int, _ p: BottlePlacement?) -> String {
        let lugar = cellar.positionLabel(row: r, column: c)
        if let nome = p?.wine?.displayName { return "\(lugar): \(nome)" }
        return "\(lugar): vazio"
    }
}

/// Formato das garrafas nas prateleiras (escolha em Ajustes).
enum EstiloGarrafa: String, CaseIterable, Identifiable {
    case redondo, quadrado, retrato

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .redondo: "Redondo (fundo da garrafa)"
        case .quadrado: "Quadrado (mais rótulo)"
        case .retrato: "Retrato (rótulo inteiro)"
        }
    }

    /// altura ÷ largura do lugar
    var proporcao: CGFloat { self == .retrato ? 1.45 : 1 }
}

/// Um lugar da prateleira: garrafa (com o rótulo, se houver foto oficial; senão na cor do vinho) ou vazio.
struct BottleSlot: View {
    @Environment(\.colorScheme) private var esquema
    let wine: Wine?
    var estilo: EstiloGarrafa = .redondo
    var isSelected = false
    var isHighlighted = false
    var isDimmed = false
    var showEmptyHint = false
    /// posição mostrada no lugar vazio (ex.: "B2")
    var codigo: String? = nil

    var body: some View {
        GeometryReader { geo in
            garrafa(geo.size)
        }
        .aspectRatio(1 / estilo.proporcao, contentMode: .fit)
    }

    private func forma(_ s: CGSize) -> AnyShape {
        switch estilo {
        case .redondo: AnyShape(Circle())
        case .quadrado, .retrato: AnyShape(RoundedRectangle(cornerRadius: s.width * 0.2, style: .continuous))
        }
    }

    private func garrafa(_ s: CGSize) -> some View {
        let d = s.width
        let f = forma(s)
        let borda = max(2, d * 0.07)
        return ZStack {
            if let wine, let dados = wine.imagemRotulo, let rotulo = ImagensAdega.rotulo(dados, proporcao: estilo.proporcao, area: wine.areaDoRotulo) {
                let cor = wine.wineType.color
                // o rótulo do vinho, com a borda na cor do tipo
                f.fill(cor.mix(with: .black, by: 0.5))
                Image(decorative: rotulo, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: s.width - 2 * borda + 1, height: s.height - 2 * borda + 1)
                    .clipShape(forma(CGSize(width: s.width - 2 * borda, height: s.height - 2 * borda)))
                f.stroke(cor, lineWidth: borda).padding(borda / 2)
                f.stroke(Color.tinta(esquema).opacity(0.12), lineWidth: 1)
                // reflexo do vidro
                LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .topLeading, endPoint: .center)
                    .clipShape(f)
                    .allowsHitTesting(false)
            } else if let wine {
                let cor = wine.wineType.color
                // vidro da garrafa
                f.fill(RadialGradient(colors: [cor.mix(with: .white, by: 0.25), cor, cor.mix(with: .black, by: 0.6)],
                                      center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: max(s.width, s.height) * 0.6))
                // fundo côncavo da garrafa
                Circle()
                    .fill(cor.mix(with: .black, by: 0.55))
                    .frame(width: d * 0.44, height: d * 0.44)
                f.stroke(Color.white.opacity(0.18), lineWidth: 1)
                // brilho
                Circle()
                    .fill(.white.opacity(0.4))
                    .frame(width: d * 0.12, height: d * 0.12)
                    .offset(x: -d * 0.2, y: -s.height * 0.22)
            } else {
                f.fill(Color.tinta(esquema).opacity(0.06))
                f.stroke(
                    showEmptyHint ? (esquema == .light ? Tema.vinhoForte : Tema.dourado).opacity(0.8) : Color.tinta(esquema).opacity(0.14),
                    style: StrokeStyle(lineWidth: showEmptyHint ? 1.5 : 1, dash: showEmptyHint ? [3, 3] : [])
                )
                if showEmptyHint {
                    Image(systemName: "plus")
                        .font(.system(size: d * 0.3, weight: .bold))
                        .foregroundStyle(esquema == .light ? Tema.vinhoForte : Tema.dourado)
                } else if let codigo {
                    Text(codigo)
                        .font(.system(size: d * 0.2, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.tinta(esquema).opacity(0.22))
                }
            }

            if isSelected {
                f.stroke(dourado, lineWidth: max(3, d * 0.06))
                    .padding(-d * 0.07)
                    .shadow(color: dourado.opacity(0.9), radius: 6)
            } else if isHighlighted {
                f.stroke(dourado, lineWidth: max(2.5, d * 0.05))
                    .padding(-d * 0.07)
                    .phaseAnimator([false, true]) { anel, fase in
                        anel
                            .scaleEffect(fase ? 1.1 : 1)
                            .opacity(fase ? 0.35 : 1)
                    } animation: { _ in .easeInOut(duration: 0.9) }
            }
        }
        .opacity(isDimmed ? 0.28 : 1)
        .scaleEffect(isSelected ? 1.08 : 1)
        .animation(.spring(duration: 0.25), value: isSelected)
        .animation(.easeInOut(duration: 0.2), value: isDimmed)
    }
}

// MARK: - Cesto

/// Fundo do cesto: moldura aramada com grade fina.
private struct CestoAramado: View {
    @Environment(\.colorScheme) private var esquema
    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.tinta(esquema).opacity(0.03))
            .overlay {
                GeometryReader { geo in
                    Path { p in
                        var x: CGFloat = 12
                        while x < geo.size.width {
                            p.move(to: CGPoint(x: x, y: 4))
                            p.addLine(to: CGPoint(x: x, y: geo.size.height - 4))
                            x += 14
                        }
                    }
                    .stroke(Color.tinta(esquema).opacity(0.08), lineWidth: 1)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Tema.latao.opacity(0.7), lineWidth: 1.5))
    }
}

/// Garrafa vista de lado (deitada no cesto), gargalo para a direita.
struct SideBottleShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height, x = r.minX, y = r.minY, cy = r.midY
        let fimCorpo = x + w * 0.62
        let inicioGargalo = x + w * 0.80
        let gargalo = h * 0.34
        var p = Path()
        p.move(to: CGPoint(x: x + h * 0.22, y: y))
        p.addLine(to: CGPoint(x: fimCorpo, y: y))
        p.addCurve(to: CGPoint(x: inicioGargalo, y: cy - gargalo / 2),
                   control1: CGPoint(x: fimCorpo + w * 0.11, y: y),
                   control2: CGPoint(x: inicioGargalo - w * 0.07, y: cy - gargalo / 2))
        p.addLine(to: CGPoint(x: x + w - h * 0.08, y: cy - gargalo / 2))
        p.addQuadCurve(to: CGPoint(x: x + w - h * 0.08, y: cy + gargalo / 2),
                       control: CGPoint(x: x + w + h * 0.06, y: cy))
        p.addLine(to: CGPoint(x: inicioGargalo, y: cy + gargalo / 2))
        p.addCurve(to: CGPoint(x: fimCorpo, y: y + h),
                   control1: CGPoint(x: inicioGargalo - w * 0.07, y: cy + gargalo / 2),
                   control2: CGPoint(x: fimCorpo + w * 0.11, y: y + h))
        p.addLine(to: CGPoint(x: x + h * 0.22, y: y + h))
        p.addQuadCurve(to: CGPoint(x: x + h * 0.22, y: y), control: CGPoint(x: x - h * 0.1, y: cy))
        p.closeSubpath()
        return p
    }
}

/// Um lugar do cesto: garrafa deitada (na cor do vinho, com rótulo) ou vazio.
struct SideBottleSlot: View {
    @Environment(\.colorScheme) private var esquema
    let wine: Wine?
    var isSelected = false
    var isHighlighted = false
    var isDimmed = false
    var showEmptyHint = false
    /// posição mostrada no lugar vazio do cesto (ex.: "2")
    var codigo: String? = nil

    private let dourado = Color(red: 0.82, green: 0.55, blue: 0.10)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                if let wine, let dados = wine.imagemRotulo, ImagensAdega.ehGarrafaEmPe(dados),
                   let foto = ImagensAdega.garrafa(dados) {
                    Image(decorative: foto, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: h, height: w)        // em pé, com as medidas trocadas…
                        .rotationEffect(.degrees(90))      // …e girada: o gargalo fica à direita
                        .frame(width: w, height: h)
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                } else if let wine {
                    let cor = wine.wineType.color
                    SideBottleShape()
                        .fill(LinearGradient(colors: [cor.mix(with: .white, by: 0.22), cor, cor.mix(with: .black, by: 0.6)],
                                             startPoint: .top, endPoint: .bottom))
                    // rótulo: recorte da foto (oficial ou a sua), deitado como a garrafa; senão papel liso
                    let rotuloW = w * 0.26, rotuloH = h * 0.62
                    if let dados = wine.imagemRotulo,
                       let recorte = ImagensAdega.rotulo(dados, proporcao: rotuloW / rotuloH, area: wine.areaDoRotulo) {
                        // a garrafa está deitada: o rótulo gira junto (em pé teria largura rotuloH e altura rotuloW)
                        Image(decorative: recorte, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .frame(width: rotuloH, height: rotuloW)
                            .clipped()
                            .rotationEffect(.degrees(90))
                            .frame(width: rotuloW, height: rotuloH)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                            .position(x: w * 0.36, y: h / 2)
                    } else {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(red: 0.95, green: 0.91, blue: 0.82).opacity(0.85))
                            .frame(width: rotuloW, height: rotuloH)
                            .position(x: w * 0.36, y: h / 2)
                    }
                    // cápsula no gargalo
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(cor.mix(with: .black, by: 0.45))
                        .frame(width: w * 0.11, height: h * 0.36)
                        .position(x: w * 0.92, y: h / 2)
                    // brilho do vidro
                    Capsule()
                        .fill(.white.opacity(0.28))
                        .frame(width: w * 0.32, height: 2)
                        .position(x: w * 0.34, y: h * 0.16)
                    SideBottleShape().stroke(Color.white.opacity(0.18), lineWidth: 1)
                } else {
                    SideBottleShape().fill(Color.tinta(esquema).opacity(0.06))
                    SideBottleShape().stroke(
                        showEmptyHint ? (esquema == .light ? Tema.vinhoForte : Tema.dourado).opacity(0.8) : Color.tinta(esquema).opacity(0.14),
                        style: StrokeStyle(lineWidth: showEmptyHint ? 1.5 : 1, dash: showEmptyHint ? [3, 3] : [])
                    )
                    if showEmptyHint {
                        Image(systemName: "plus")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(esquema == .light ? Tema.vinhoForte : Tema.dourado)
                    } else if let codigo {
                        Text(codigo)
                            .font(.system(size: h * 0.32, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.tinta(esquema).opacity(0.22))
                            .position(x: w * 0.36, y: h / 2)
                    }
                }

                if isSelected {
                    SideBottleShape()
                        .stroke(dourado, lineWidth: 3)
                        .shadow(color: dourado.opacity(0.9), radius: 6)
                } else if isHighlighted {
                    SideBottleShape()
                        .stroke(dourado, lineWidth: 2.5)
                        .phaseAnimator([false, true]) { contorno, fase in
                            contorno.opacity(fase ? 0.3 : 1)
                        } animation: { _ in .easeInOut(duration: 0.9) }
                }
            }
        }
        .opacity(isDimmed ? 0.28 : 1)
        .scaleEffect(isSelected ? 1.05 : 1)
        .animation(.spring(duration: 0.25), value: isSelected)
        .animation(.easeInOut(duration: 0.2), value: isDimmed)
    }
}


// MARK: - Painel da adega

/// Cor de "tinta" para desenhar sobre o painel: escura no claro, clara no escuro.
extension Color {
    static func tinta(_ esquema: ColorScheme) -> Color { esquema == .light ? .black : .white }
}

/// Aparência do painel da adega (escolha em Ajustes).
enum PainelAdega: String, CaseIterable, Identifiable {
    case vidro, areia, couro, creme

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .vidro: "Vidro fumê"
        case .areia: "Areia (bege)"
        case .couro: "Couro (marrom)"
        case .creme: "Creme (claro)"
        }
    }

    /// intensidade do vidro fumê (opacidade do preto em cima e embaixo)
    static var fume: (topo: Double, base: Double) = (0.38, 0.55)

    /// painel claro → números e contornos escuros
    var claro: Bool { self == .areia || self == .creme }

    var fundo: [Color] {
        switch self {
        case .vidro: [Color.black.opacity(Self.fume.topo), Color.black.opacity(Self.fume.base)]
        case .areia: [Color(red: 0.84, green: 0.76, blue: 0.65), Color(red: 0.76, green: 0.67, blue: 0.55)]
        case .couro: [Color(red: 0.42, green: 0.24, blue: 0.17), Color(red: 0.30, green: 0.16, blue: 0.12)]
        case .creme: [Tema.creme, Tema.cremeAdega]
        }
    }

    var borda: Color {
        switch self {
        case .vidro: Color.white.opacity(0.20)
        case .areia, .creme: Tema.latao.opacity(0.6)
        case .couro: Tema.latao.opacity(0.5)
        }
    }
}
