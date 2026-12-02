import SwiftUI
import SwiftData

/// Um lugar da adega (para abrir a folha "guardar garrafa aqui").
struct LugarAdega: Identifiable, Hashable {
    let row: Int
    let column: Int
    var id: String { "\(row)-\(column)" }
}

/// Aba "Adega": a adega desenhada, para saber onde cada garrafa está.
struct CellarView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Cellar.createdAt) private var cellars: [Cellar]

    @State private var cellarID: PersistentIdentifier?
    @State private var selected: BottlePlacement?
    @State private var moving: BottlePlacement?
    @State private var lugarParaGuardar: LugarAdega?
    @State private var showingNewCellar = false
    @State private var editingCellar: Cellar?
    @State private var vinhoAberto: Wine?
    @State private var degustarVinho: Wine?

    @Query private var todosVinhos: [Wine]

    /// vinhos com foto tirada (sem foto oficial) cujo rótulo ainda não foi localizado
    private var semAreaDoRotulo: [Wine] {
        todosVinhos.filter { $0.photo != nil && $0.bottleImage == nil && $0.rotuloArea.isEmpty }
    }

    private func localizarRotulos() async {
        for vinho in semAreaDoRotulo {
            guard let foto = vinho.photo else { continue }
            let area = await RecorteRotulo.area(da: foto)
            vinho.rotuloArea = RecorteRotulo.texto(area)
        }
        try? context.save()
    }

    private var cellar: Cellar? {
        cellars.first { $0.persistentModelID == cellarID } ?? cellars.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if let cellar {
                    conteudo(cellar)
                } else {
                    ContentUnavailableView {
                        Label("Nenhuma adega", systemImage: "square.grid.3x3")
                    } description: {
                        Text("Crie sua adega com o número de fileiras e garrafas por fileira, e marque onde cada garrafa está.")
                    } actions: {
                        Button("Criar adega") { showingNewCellar = true }
                            .buttonStyle(.borderedProminent)
                            .foregroundStyle(Tema.vinhoEscuro)
                    }
                }
            }
            .fundoVinho()
            .task(id: semAreaDoRotulo.count) { await localizarRotulos() }
            .navigationTitle(cellar?.name ?? "Adega")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarTitleMenu {
                ForEach(cellars) { c in
                    Button {
                        cellarID = c.persistentModelID
                        selected = nil
                        moving = nil
                    } label: {
                        if c.persistentModelID == cellar?.persistentModelID {
                            Label(c.name, systemImage: "checkmark")
                        } else {
                            Text(c.name)
                        }
                    }
                }
                Divider()
                Button("Nova adega", systemImage: "plus") { showingNewCellar = true }
            }
            .toolbar {
                if let cellar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Editar adega", systemImage: "slider.horizontal.3") { editingCellar = cellar }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Nova adega", systemImage: "plus") { showingNewCellar = true }
                }
            }
            .sheet(isPresented: $showingNewCellar) {
                CellarFormView(cellar: nil) { nova in
                    cellarID = nova.persistentModelID
                    selected = nil
                }
            }
            .sheet(item: $editingCellar) { c in
                CellarFormView(cellar: c)
            }
            .sheet(item: $lugarParaGuardar) { lugar in
                if let cellar {
                    PlaceWineSheet(cellar: cellar, row: lugar.row, column: lugar.column) { p in
                        selected = p
                    }
                }
            }
            .sheet(item: $degustarVinho) { wine in
                TastingFormView(wine: wine)
            }
            .navigationDestination(item: $vinhoAberto) { wine in
                WineDetailView(wine: wine)
            }
        }
    }

    // MARK: - Conteúdo

    private func conteudo(_ cellar: Cellar) -> some View {
        VStack(spacing: 0) {
            HStack {
                if let moving {
                    Label("Toque num lugar vazio para mover \(moving.wine?.name ?? "a garrafa")", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                    Spacer()
                    Button("Cancelar") { self.moving = nil }
                        .font(.subheadline.weight(.semibold))
                } else {
                    Text("\(cellar.placements.count) de \(cellar.capacity) lugares ocupados")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)

            RackView(cellar: cellar,
                     highlightedWine: moving == nil ? selected?.wine : nil,
                     selected: moving ?? selected,
                     showEmptyHints: moving != nil) { r, c, p in
                tocar(r, c, p, cellar)
            }
        }
        .sheet(item: Binding(
            get: { moving == nil ? selected : nil },
            set: { if $0 == nil { selected = nil } }
        )) { p in
            if let wine = p.wine {
                GarrafaFichaView(
                    placement: p, wine: wine, cellar: cellar,
                    onVerVinho: { depoisDeFechar { vinhoAberto = wine } },
                    onMover: { selected = nil; moving = p },
                    onAbrir: { abrir(p, wine) },
                    onTirar: { tirar(p) }
                )
            }
        }
    }

    private func tocar(_ r: Int, _ c: Int, _ p: BottlePlacement?, _ cellar: Cellar) {
        if let moving {
            if let p {
                if p.persistentModelID == moving.persistentModelID {
                    self.moving = nil   // tocou na própria: cancela
                } else {
                    // troca as duas garrafas de lugar
                    let (r0, c0) = (moving.row, moving.column)
                    moving.row = p.row; moving.column = p.column
                    p.row = r0; p.column = c0
                    finalizarMovimento(moving)
                }
            } else {
                moving.row = r
                moving.column = c
                finalizarMovimento(moving)
            }
            return
        }

        if let p {
            selected = (selected?.persistentModelID == p.persistentModelID) ? nil : p
        } else {
            selected = nil
            lugarParaGuardar = LugarAdega(row: r, column: c)
        }
    }

    private func finalizarMovimento(_ p: BottlePlacement) {
        try? context.save()
        moving = nil
        selected = p
    }

    /// Fecha o painel da garrafa e só depois faz a próxima ação (evita duas telas animando ao mesmo tempo).
    private func depoisDeFechar(_ acao: @escaping () -> Void) {
        selected = nil
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            acao()
        }
    }

    /// Abre a garrafa: sai da adega, desconta do estoque e oferece registrar a degustação.
    private func abrir(_ p: BottlePlacement, _ wine: Wine) {
        depoisDeFechar {
            context.delete(p)
            wine.bottles = max(0, wine.bottles - 1)
            try? context.save()
            degustarVinho = wine
        }
    }

    /// Tira da adega (a garrafa continua no estoque, só fica sem lugar).
    private func tirar(_ p: BottlePlacement) {
        selected = nil
        context.delete(p)
        try? context.save()
    }
}
