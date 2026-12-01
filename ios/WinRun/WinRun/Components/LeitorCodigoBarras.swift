import SwiftUI
import VisionKit
import Vision

/// Tela que lê o código de barras (EAN) da garrafa com a câmera.
/// Em aparelho sem suporte ao leitor, permite digitar o código.
struct LeitorCodigoBarrasSheet: View {
    @Environment(\.dismiss) private var dismiss
    var aoLer: (String) -> Void

    @State private var codigoDigitado = ""
    @State private var lido: String?

    private var disponivel: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            Group {
                if disponivel {
                    LeitorCodigoBarras { codigo in
                        guard lido == nil else { return }
                        lido = codigo
                        aoLer(codigo)
                        dismiss()
                    }
                    .ignoresSafeArea()
                    .overlay(alignment: .bottom) {
                        Text("Aponte para o código de barras da garrafa (normalmente no contrarrótulo).")
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .padding(14)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .padding()
                    }
                } else {
                    Form {
                        Section {
                            TextField("Código de barras (EAN)", text: $codigoDigitado)
                                .keyboardType(.numberPad)
                            Button("Buscar") {
                                aoLer(codigoDigitado.filter(\.isNumber))
                                dismiss()
                            }
                            .disabled(codigoDigitado.filter(\.isNumber).count < 8)
                        } footer: {
                            Text("Este aparelho não tem o leitor de código pela câmera. Digite os números que aparecem embaixo das barras.")
                        }
                        .conteudoClaro()
                        .listRowBackground(Tema.creme)
                    }
                    .fundoVinho()
                }
            }
            .navigationTitle("Código de barras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
            .sensoryFeedback(.success, trigger: lido)
        }
    }
}

/// O leitor da câmera (VisionKit). Avisa uma única vez, no primeiro código lido.
struct LeitorCodigoBarras: UIViewControllerRepresentable {
    var aoLer: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let leitor = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        leitor.delegate = context.coordinator
        return leitor
    }

    func updateUIViewController(_ leitor: DataScannerViewController, context: Context) {
        if !leitor.isScanning { try? leitor.startScanning() }
    }

    static func dismantleUIViewController(_ leitor: DataScannerViewController, coordinator: Coordinator) {
        leitor.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(aoLer: aoLer) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let aoLer: (String) -> Void
        private var jaLeu = false

        init(aoLer: @escaping (String) -> Void) { self.aoLer = aoLer }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            guard !jaLeu else { return }
            for item in addedItems {
                if case .barcode(let codigo) = item, let valor = codigo.payloadStringValue {
                    let numeros = valor.filter(\.isNumber)
                    guard numeros.count >= 8 else { continue }
                    jaLeu = true
                    dataScanner.stopScanning()
                    aoLer(numeros)
                    return
                }
            }
        }
    }
}
