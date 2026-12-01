import SwiftUI
import SwiftData

/// "Onde está": mostra a adega com as garrafas deste vinho em destaque.
/// Tocando num lugar vazio, guarda ali uma garrafa sem lugar.
struct WineCellarSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Cellar.createdAt) private var cellars: [Cellar]

    let wine: Wine
    @State private var cellarID: PersistentIdentifier?

    /// começa pela adega onde está a primeira garrafa
    private var cellar: Cellar? {
        if let cellarID, let c = cellars.first(where: { $0.persistentModelID == cellarID }) { return c }
        if let onde = wine.placements.first?.cellar { return onde }
        return cellars.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if let cellar {
                    VStack(spacing: 0) {
                        if cellars.count > 1 {
                            Picker("Adega", selection: Binding(
                                get: { cellar.persistentModelID },
                                set: { cellarID = $0 }
                            )) {
                                ForEach(cellars) { c in
                                    let n = c.placements.filter { $0.wine?.persistentModelID == wine.persistentModelID }.count
                                    Text(n > 0 ? "\(c.name) (\(n))" : c.name).tag(c.persistentModelID)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding([.horizontal, .top])
                        }

                        RackView(cellar: cellar, highlightedWine: wine, showEmptyHints: wine.unplacedBottles > 0) { r, c, p in
                            guard p == nil, wine.unplacedBottles > 0 else { return }
                            let novo = BottlePlacement(row: r, column: c)
                            context.insert(novo)
                            novo.cellar = cellar
                            novo.wine = wine
                            try? context.save()
                        }
                    }
                    .safeAreaInset(edge: .bottom) { rodape(cellar) }
                } else {
                    ContentUnavailableView("Nenhuma adega", systemImage: "square.grid.3x3",
                                           description: Text("Crie sua adega na aba Adega para marcar onde as garrafas estão."))
                }
            }
            .fundoVinho()
            .navigationTitle(wine.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    private func rodape(_ cellar: Cellar) -> some View {
        let aqui = cellar.placements
            .filter { $0.wine?.persistentModelID == wine.persistentModelID }
            .sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        return VStack(alignment: .leading, spacing: 6) {
            if aqui.isEmpty {
                Text("Nenhuma garrafa deste vinho nesta adega.")
                    .font(.subheadline)
            } else {
                Text(aqui.map { cellar.positionLabel(row: $0.row, column: $0.column) }.joined(separator: "  ·  "))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            if wine.unplacedBottles > 0 {
                Text("\(wine.unplacedBottles) garrafa\(wine.unplacedBottles == 1 ? "" : "s") sem lugar — toque num lugar vazio para guardar.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}
