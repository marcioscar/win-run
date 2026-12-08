import SwiftUI
import SwiftData

/// "Encontrar vinho": busca entre as garrafas guardadas em alguma adega e devolve onde está.
struct EncontrarVinhoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Wine.name) private var vinhos: [Wine]
    @State private var busca = ""
    var aoEscolher: (BottlePlacement) -> Void

    private var guardados: [Wine] {
        let comLugar = vinhos.filter { !$0.placements.isEmpty }
        let termo = busca.trimmingCharacters(in: .whitespaces)
        guard !termo.isEmpty else { return comLugar }
        return comLugar.filter { w in
            [w.name, w.producer, w.grape, w.region, w.country, w.vintage.map(String.init) ?? ""]
                .contains { $0.localizedStandardContains(termo) }
        }
    }

    var body: some View {
        NavigationStack {
            List(guardados) { w in
                Button {
                    if let p = w.placements.sorted(by: { ($0.row, $0.column) < ($1.row, $1.column) }).first {
                        dismiss()
                        aoEscolher(p)
                    }
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(Color(Materiais.cor(w.wineType)))
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(.black.opacity(0.15)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.displayName).font(.body.weight(.medium))
                            Text(lugares(w)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(w.placements.count)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .overlay {
                if guardados.isEmpty {
                    ContentUnavailableView.search(text: busca)
                }
            }
            .searchable(text: $busca, placement: .navigationBarDrawer(displayMode: .always), prompt: "Nome, produtor, uva, safra…")
            .navigationTitle("Encontrar vinho")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
    }

    /// "Climatizada · Fileira 3 · B" (+ "e mais 2")
    private func lugares(_ w: Wine) -> String {
        let ps = w.placements.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        guard let primeiro = ps.first else { return "" }
        return ps.count > 1 ? "\(primeiro.label) e mais \(ps.count - 1)" : primeiro.label
    }
}
