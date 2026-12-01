import SwiftUI
import SwiftData
import UIKit

/// Painel que sobe ao tocar numa garrafa da adega: a garrafa inteira grande e o essencial do vinho.
/// Puxando para cima, mostra a ficha (notas, harmonização, sobre). A adega continua tocável atrás.
struct GarrafaFichaView: View {
    let placement: BottlePlacement
    let wine: Wine
    let cellar: Cellar
    var onVerVinho: () -> Void
    var onMover: () -> Void
    var onAbrir: () -> Void
    var onTirar: () -> Void

    /// altura do painel "fechado" (garrafa + informações + botões)
    static let alturaCompacta: CGFloat = 440

    private var nestaAdega: Int {
        cellar.placements.filter { $0.wine?.persistentModelID == wine.persistentModelID }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 18) {
                    garrafa
                        .frame(width: 112, height: 300)
                    informacoes
                }
                botoes
                fichaCompleta
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(Self.alturaCompacta), .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .height(Self.alturaCompacta)))
        .presentationBackground(Tema.creme)
        .presentationCornerRadius(28)
        .presentationDragIndicator(.visible)
        .conteudoClaro()
    }

    // MARK: - Garrafa

    @ViewBuilder
    private var garrafa: some View {
        if let dados = wine.bottleImage, let imagem = UIImage(data: dados) {
            Image(uiImage: imagem)
                .resizable()
                .scaledToFit()
                .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let dados = wine.photo, let imagem = UIImage(data: dados) {
            Image(uiImage: imagem)
                .resizable()
                .scaledToFill()
                .frame(width: 112, height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            VStack {
                Spacer()
                WineThumbnail(wine: wine, size: 104)
                Spacer()
            }
        }
    }

    // MARK: - Informações

    private var informacoes: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(wine.displayName)
                .font(.title2.weight(.bold))
                .lineLimit(3)
                .minimumScaleFactor(0.8)
            if !wine.producer.isEmpty {
                Text(wine.producer)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            WineTypeBadge(type: wine.wineType)

            Divider().padding(.vertical, 2)

            linha("mappin.and.ellipse", cellar.positionLabel(row: placement.row, column: placement.column), destaque: true)
            linha("wineglass", "\(wine.bottles) garrafa\(wine.bottles == 1 ? "" : "s")" + (nestaAdega > 1 ? " · \(nestaAdega) nesta adega" : ""))
            let origem = [wine.region, wine.country].filter { !$0.isEmpty }.joined(separator: ", ")
            if !origem.isEmpty { linha("globe.europe.africa", origem) }
            if !wine.grape.isEmpty { linha("leaf", wine.grape) }
            if let media = wine.averageRating {
                HStack(spacing: 6) {
                    StarsLabel(rating: media, size: 13)
                    Text(String(format: "%.1f", media)).font(.footnote.weight(.semibold))
                }
            }
            if let preco = wine.priceBRL {
                linha("tag", "≈ \(Fmt.price(preco))")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func linha(_ icone: String, _ texto: String, destaque: Bool = false) -> some View {
        Label {
            Text(texto).lineLimit(2)
        } icon: {
            Image(systemName: icone).frame(width: 18)
        }
        .font(destaque ? .subheadline.weight(.semibold) : .subheadline)
        .foregroundStyle(destaque ? Tema.vinhoForte : .primary)
    }

    // MARK: - Botões

    private var botoes: some View {
        HStack(spacing: 10) {
            Button(action: onVerVinho) {
                Label("Ver vinho", systemImage: "wineglass").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(.white)

            Button(action: onMover) {
                Label("Mover", systemImage: "arrow.up.and.down.and.arrow.left.and.right").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Menu {
                Button("Abrir esta garrafa", systemImage: "wineglass", action: onAbrir)
                Button("Tirar da adega", systemImage: "tray.and.arrow.up", role: .destructive, action: onTirar)
            } label: {
                Image(systemName: "ellipsis").frame(width: 22, height: 22)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Mais ações")
        }
        .controlSize(.large)
    }

    // MARK: - Ficha (ao puxar o painel para cima)

    @ViewBuilder
    private var fichaCompleta: some View {
        let blocos: [(String, String, String)] = [
            ("Notas de degustação", "nose", wine.tastingNotes),
            ("Harmonização", "fork.knife", wine.pairing),
            ("Amadurecimento", "clock", wine.aging),
            ("Pontuações", "rosette", wine.ratings),
            ("Sobre", "text.book.closed", wine.about),
        ].filter { !$0.2.isEmpty }

        if !blocos.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(blocos, id: \.0) { titulo, icone, texto in
                    VStack(alignment: .leading, spacing: 5) {
                        Label(titulo, systemImage: icone)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Tema.vinhoForte)
                        Text(texto).font(.callout)
                    }
                }
            }
            .padding(.top, 6)
        }
    }
}
