import SwiftUI
import SwiftData

/// Escolher qual garrafa guardar num lugar vazio da adega.
struct PlaceWineSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Wine.name) private var wines: [Wine]

    let cellar: Cellar
    let row: Int
    let column: Int
    var onPlaced: ((BottlePlacement) -> Void)? = nil

    @State private var search = ""

    private var semLugar: [Wine] {
        wines.filter { $0.unplacedBottles > 0 && $0.matches(search) }
    }

    private var outros: [Wine] {
        wines.filter { $0.unplacedBottles == 0 && $0.matches(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if wines.isEmpty {
                        ContentUnavailableView("Nenhum vinho cadastrado", systemImage: "wineglass",
                                               description: Text("Cadastre um vinho na aba Vinhos primeiro."))
                            .conteudoClaro()
                    }

                    if !semLugar.isEmpty {
                        Section("Garrafas sem lugar") {
                            Group {
                                ForEach(semLugar) { wine in
                                    Button { guardar(wine, novaGarrafa: false) } label: {
                                        linha(wine, detalhe: "\(wine.unplacedBottles) sem lugar")
                                    }
                                    .tint(.primary)
                                }
                            }
                            .conteudoClaro()
                        }
                    }

                    if !outros.isEmpty {
                        Section {
                            Group {
                                ForEach(outros) { wine in
                                    Button { guardar(wine, novaGarrafa: true) } label: {
                                        linha(wine, detalhe: "+1 garrafa no estoque")
                                    }
                                    .tint(.primary)
                                }
                            }
                            .conteudoClaro()
                        } header: {
                            Text("Outra garrafa de um vinho cadastrado")
                        } footer: {
                            Text("Aumenta em 1 o número de garrafas desse vinho.")
                        }
                    }
                }
                .listRowBackground(Tema.creme)
            }
            .fundoVinho()
            .searchable(text: $search, prompt: "Buscar vinho")
            .navigationTitle("\(cellar.positionLabel(row: row, column: column))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
        }
    }

    private func linha(_ wine: Wine, detalhe: String) -> some View {
        HStack(spacing: 12) {
            WineThumbnail(wine: wine, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(wine.displayName).font(.headline).lineLimit(1)
                Text(detalhe).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func guardar(_ wine: Wine, novaGarrafa: Bool) {
        guard cellar.placement(row: row, column: column) == nil else { dismiss(); return }
        if novaGarrafa { wine.bottles += 1 }
        let p = BottlePlacement(row: row, column: column)
        context.insert(p)
        p.cellar = cellar
        p.wine = wine
        try? context.save()
        onPlaced?(p)
        dismiss()
    }
}
