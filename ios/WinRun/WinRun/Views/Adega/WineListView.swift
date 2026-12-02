import SwiftUI
import SwiftData

struct WineListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Wine.name) private var wines: [Wine]

    @State private var search = ""
    @State private var filtros = FiltrosVinhos()
    @State private var mostrandoFiltros = false
    @State private var showingNew = false
    @State private var showingAjustes = false
    @State private var mostrandoLeitor = false
    @State private var vinhoEscaneado: Wine?
    @State private var codigoNovo: CodigoLido?

    private var filtered: [Wine] {
        wines.filter { wine in filtros.aceita(wine) && wine.matches(search) }
    }

    private var totalBottles: Int { wines.reduce(0) { $0 + $1.bottles } }

    var body: some View {
        NavigationStack {
            Group {
                if wines.isEmpty {
                    ContentUnavailableView {
                        Label("Nenhum vinho", systemImage: "wineglass")
                    } description: {
                        Text("Adicione seu primeiro vinho para começar.")
                    } actions: {
                        Button("Adicionar vinho") { showingNew = true }
                            .buttonStyle(.borderedProminent)
                            .foregroundStyle(Tema.vinhoEscuro)
                    }
                } else {
                    List {
                        if filtros.quantidade > 0 {
                            etiquetasAtivas
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        }
                        Group {
                            ForEach(filtered) { wine in
                                NavigationLink(value: wine) {
                                    WineRow(wine: wine)
                                }
                            }
                            .onDelete(perform: delete)
                        }
                        .listRowBackground(Tema.vidroFume)
                    }
                    .overlay {
                        if filtered.isEmpty {
                            if search.isEmpty {
                                ContentUnavailableView("Nenhum vinho com esses filtros", systemImage: "line.3.horizontal.decrease.circle",
                                                       description: Text("Tire algum filtro para ver mais vinhos."))
                            } else {
                                ContentUnavailableView.search(text: search)
                            }
                        }
                    }
                }
            }
            .fundoVinho()
            .navigationTitle("Vinhos")
            .navigationSubtitle(wines.isEmpty ? "" : "\(totalBottles) garrafa\(totalBottles == 1 ? "" : "s") · \(wines.count) rótulo\(wines.count == 1 ? "" : "s")")
            .navigationDestination(for: Wine.self) { WineDetailView(wine: $0) }
            .searchable(text: $search, prompt: "Nome, produtor, uva, região")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Ajustes", systemImage: "gearshape") { showingAjustes = true }
                }
                ToolbarItem(placement: .topBarLeading) {
                    filterMenu
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Escanear garrafa", systemImage: "barcode.viewfinder") { mostrandoLeitor = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Novo vinho", systemImage: "plus") { showingNew = true }
                }
            }
            .sheet(isPresented: $showingNew) {
                WineFormView(wine: nil)
            }
            .navigationDestination(item: $vinhoEscaneado) { WineDetailView(wine: $0) }
            .sheet(isPresented: $mostrandoLeitor) {
                LeitorCodigoBarrasSheet { codigo in
                    // garrafa que já é sua → abre o vinho; senão, cadastro já com o código
                    let achado = wines.first { !$0.barcode.isEmpty && $0.barcode == codigo }
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))   // espera o leitor fechar
                        if let achado { vinhoEscaneado = achado } else { codigoNovo = CodigoLido(valor: codigo) }
                    }
                }
            }
            .sheet(item: $codigoNovo) { codigo in
                WineFormView(wine: nil, codigoInicial: codigo.valor)
            }
            .sheet(isPresented: $showingAjustes) {
                AjustesView()
            }
            .sheet(isPresented: $mostrandoFiltros) {
                FiltrosVinhosView(filtros: $filtros, vinhos: wines)
            }
        }
    }

    private var filterMenu: some View {
        Button {
            mostrandoFiltros = true
        } label: {
            Label("Filtros", systemImage: filtros.quantidade > 0
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .badge(filtros.quantidade)
    }

    /// filtros ativos em etiquetas no topo da lista (toque para tirar)
    private var etiquetasAtivas: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(filtros.etiquetas.enumerated()), id: \.offset) { _, etiqueta in
                    Button {
                        etiqueta.tirar(&filtros)
                    } label: {
                        HStack(spacing: 4) {
                            Text(etiqueta.texto).lineLimit(1)
                            Image(systemName: "xmark").font(.caption2.weight(.bold))
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Tema.dourado, in: Capsule())
                        .foregroundStyle(Tema.vinhoEscuro)
                    }
                    .buttonStyle(.plain)
                }
                Button("Limpar") { filtros = FiltrosVinhos() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tema.dourado)
                    .padding(.horizontal, 6)
            }
            .padding(.horizontal, 16)
        }
    }

    private func delete(at offsets: IndexSet) {
        let items = filtered
        for index in offsets {
            context.delete(items[index])
        }
    }
}

struct WineRow: View {
    let wine: Wine

    var body: some View {
        HStack(spacing: 12) {
            WineThumbnail(wine: wine, size: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text(wine.displayName)
                    .font(.headline)
                    .lineLimit(1)
                if !wine.subtitle.isEmpty {
                    Text(wine.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    WineTypeBadge(type: wine.wineType)
                    if let avg = wine.averageRating {
                        StarsLabel(rating: avg, size: 10)
                    }
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 0) {
                Text("\(wine.bottles)")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(wine.bottles > 0 ? .primary : .tertiary)
                Text(wine.bottles == 1 ? "garrafa" : "garrafas")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Código de barras lido (para abrir o cadastro já com ele).
struct CodigoLido: Identifiable {
    let valor: String
    var id: String { valor }
}
