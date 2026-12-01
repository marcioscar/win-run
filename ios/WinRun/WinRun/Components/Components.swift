import SwiftUI
import UIKit

// MARK: - Cores por tipo

extension WineType {
    var color: Color {
        switch self {
        case .tinto: Color(red: 0.62, green: 0.11, blue: 0.24)
        case .branco: Color(red: 0.90, green: 0.82, blue: 0.48)
        case .rose: Color(red: 0.95, green: 0.55, blue: 0.62)
        case .espumante: Color(red: 0.85, green: 0.75, blue: 0.40)
        case .sobremesa: Color(red: 0.86, green: 0.55, blue: 0.18)
        case .fortificado: Color(red: 0.50, green: 0.24, blue: 0.14)
        }
    }
}

// MARK: - Miniatura do vinho

struct WineThumbnail: View {
    let wine: Wine
    var size: CGFloat = 48

    var body: some View {
        Group {
            if let data = wine.bottleImage, let image = UIImage(data: data) {
                // garrafa inteira, centralizada sobre um fundo na cor do tipo
                ZStack {
                    wine.wineType.color.opacity(0.16)
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.06)
                }
            } else if let data = wine.photo, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    wine.wineType.color.opacity(0.22)
                    Image(systemName: "wineglass.fill")
                        .font(.system(size: size * 0.42))
                        .foregroundStyle(wine.wineType.color)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

// MARK: - Etiqueta do tipo

struct WineTypeBadge: View {
    let type: WineType
    @Environment(\.colorScheme) private var esquema

    /// no escuro, a cor do tipo fica mais clara para dar contraste (o tinto sumia no vidro fumê)
    private var cor: Color { esquema == .dark ? type.color.mix(with: .white, by: 0.45) : type.color }

    var body: some View {
        Text(type.label)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(cor.opacity(esquema == .dark ? 0.18 : 0.22), in: Capsule())
            .foregroundStyle(cor)
    }
}

// MARK: - Estrelas

/// Estrelas editáveis (toque para dar nota; toque de novo na mesma para tirar).
struct StarRatingView: View {
    @Binding var rating: Int
    var maximum = 5
    var size: CGFloat = 30

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...maximum, id: \.self) { index in
                Image(systemName: index <= rating ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(index <= rating ? Tema.estrela : Color.secondary)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        rating = (rating == index) ? index - 1 : index
                    }
            }
        }
        .sensoryFeedback(.selection, trigger: rating)
        .accessibilityElement()
        .accessibilityLabel("Nota")
        .accessibilityValue("\(rating) de \(maximum)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: rating = min(maximum, rating + 1)
            case .decrement: rating = max(0, rating - 1)
            @unknown default: break
            }
        }
    }
}

/// Estrelas somente leitura (aceita meia estrela, útil para médias).
struct StarsLabel: View {
    let rating: Double
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in
                let value = rating - Double(index - 1)
                Image(systemName: value >= 1 ? "star.fill" : value >= 0.5 ? "star.leadinghalf.filled" : "star")
            }
        }
        .font(.system(size: size))
        .foregroundStyle(Tema.estrela)
        .accessibilityElement()
        .accessibilityLabel(String(format: "Nota %.1f de 5", rating))
    }
}

// MARK: - Imagem

extension UIImage {
    /// Reduz a foto e converte para JPEG antes de salvar (rótulos não precisam de 12 MP).
    func jpegForStorage(maxDimension: CGFloat = 1400) -> Data? {
        let scale = min(1, maxDimension / max(size.width, size.height))
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

// MARK: - Câmera

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Formatação

nonisolated enum Fmt {
    static func price(_ value: Double) -> String {
        value.formatted(.currency(code: "BRL"))
    }

    /// Aceita "89,90" ou "89.90".
    static func parsePrice(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "R$", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)
        return Double(cleaned)
    }

    static func priceText(_ value: Double?) -> String {
        guard let value else { return "" }
        return String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - Tema vinho

enum Tema {
    /// bordô profundo (topo do fundo)
    static let vinho = Color(red: 0.30, green: 0.06, blue: 0.13)
    /// quase preto avinhado (base do fundo)
    static let vinhoEscuro = Color(red: 0.10, green: 0.02, blue: 0.05)
    /// fundo dos cartões e linhas das listas
    static let cartao = Color(red: 0.42, green: 0.11, blue: 0.20).opacity(0.42)
    /// destaque dourado-champanhe (sobre o bordô)
    static let dourado = Color(red: 0.90, green: 0.74, blue: 0.42)
    /// fundo claro das listas, formulários e da adega
    static let creme = Color(red: 0.99, green: 0.97, blue: 0.94)
    /// painel da adega (creme um pouco mais quente)
    static let cremeAdega = Color(red: 0.96, green: 0.92, blue: 0.86)
    /// destaque dentro das áreas claras (dourado sobre creme não se lê)
    static let vinhoForte = Color(red: 0.55, green: 0.09, blue: 0.20)
    /// cor das estrelas (lê bem no claro e no escuro)
    static let estrela = Color(red: 0.86, green: 0.60, blue: 0.10)
    /// vidro fumê (linhas das listas de Vinhos e Degustações, como o painel da adega)
    static let vidroFume = Color.black.opacity(0.40)
    /// latão das prateleiras
    static let latao = Color(red: 0.72, green: 0.56, blue: 0.32)

    static var fundo: some View {
        LinearGradient(colors: [vinho, Color(red: 0.18, green: 0.03, blue: 0.08), vinhoEscuro],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

extension View {
    /// Fundo bordô do app (esconde o fundo padrão de listas e formulários).
    func fundoVinho() -> some View {
        scrollContentBackground(.hidden)
            .background { Tema.fundo }
    }

    /// Conteúdo das linhas claras: texto escuro e destaque em vinho.
    func conteudoClaro() -> some View {
        environment(\.colorScheme, .light)
            .tint(Tema.vinhoForte)
    }
}

// MARK: - Teclado

extension View {
    /// Botão "OK" em cima do teclado (o teclado numérico não tem tecla para fechar).
    func botaoOKTeclado() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .fontWeight(.semibold)
            }
        }
    }
}
