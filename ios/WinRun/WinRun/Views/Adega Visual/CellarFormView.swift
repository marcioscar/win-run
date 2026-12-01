import SwiftUI
import SwiftData

/// Uma fileira da adega no formulário.
private struct FileiraConfig: Hashable {
    var garrafas: Int
    var cesto: Bool
}

/// Criar ou editar uma adega: nome e fileiras (cada uma com seu tamanho; prateleira ou cesto).
struct CellarFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let cellar: Cellar?
    var onCreate: ((Cellar) -> Void)? = nil

    @State private var name: String
    @State private var fileiras: [FileiraConfig]
    @State private var confirmingDelete = false

    init(cellar: Cellar?, onCreate: ((Cellar) -> Void)? = nil) {
        self.cellar = cellar
        self.onCreate = onCreate
        _name = State(initialValue: cellar?.name ?? "")
        if let cellar {
            _fileiras = State(initialValue: (0..<cellar.rows).map {
                FileiraConfig(garrafas: cellar.size(ofRow: $0), cesto: cellar.isBasket($0))
            })
        } else {
            _fileiras = State(initialValue: Array(repeating: FileiraConfig(garrafas: 6, cesto: false), count: 4))
        }
    }

    private var capacidade: Int { fileiras.reduce(0) { $0 + $1.garrafas } }

    /// garrafas que ficariam fora se a adega encolher
    private var foraDoTamanho: Int {
        cellar?.placements.filter { !cabe(row: $0.row, column: $0.column) }.count ?? 0
    }

    private func cabe(row: Int, column: Int) -> Bool {
        row < fileiras.count && column < fileiras[row].garrafas
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Nome") {
                        Group {
                            TextField("Ex.: Climatizada, Armário da sala", text: $name)
                                .textInputAutocapitalization(.sentences)
                        }
                        .conteudoClaro()
                    }

                    Section {
                        Group {
                            ForEach(fileiras.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Label("Fileira \(i + 1)", systemImage: fileiras[i].cesto ? "basket" : "line.3.horizontal")
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Picker("Tipo", selection: $fileiras[i].cesto) {
                                            Text("Prateleira").tag(false)
                                            Text("Cesto").tag(true)
                                        }
                                        .labelsHidden()
                                        .pickerStyle(.menu)
                                    }
                                    Stepper(value: $fileiras[i].garrafas, in: 1...24) {
                                        Text("\(fileiras[i].garrafas) garrafa\(fileiras[i].garrafas == 1 ? "" : "s")")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }

                            Button("Adicionar prateleira", systemImage: "plus") {
                                fileiras.append(FileiraConfig(garrafas: fileiras.last(where: { !$0.cesto })?.garrafas ?? 6, cesto: false))
                            }
                            Button("Adicionar cesto", systemImage: "basket") {
                                fileiras.append(FileiraConfig(garrafas: 4, cesto: true))
                            }
                            Button("Remover última fileira", systemImage: "minus", role: .destructive) {
                                fileiras.removeLast()
                            }
                            .disabled(fileiras.count <= 1)
                        }
                        .conteudoClaro()
                    } header: {
                        Text("Fileiras (de cima para baixo)")
                    } footer: {
                        if foraDoTamanho > 0 {
                            Text("\(foraDoTamanho) garrafa\(foraDoTamanho == 1 ? "" : "s") ficaria\(foraDoTamanho == 1 ? "" : "m") fora do novo tamanho e sairia\(foraDoTamanho == 1 ? "" : "m") da adega (o vinho continua na lista).")
                                .foregroundStyle(.orange)
                        } else {
                            Text("Prateleira: garrafas de frente, com o fundo à vista. Cesto: garrafas deitadas de lado. Cabem \(capacidade) garrafas.")
                        }
                    }

                    Section("Prévia") {
                        Group {
                            miniatura
                                .frame(maxWidth: .infinity)
                                .listRowBackground(Color.clear)
                        }
                        .conteudoClaro()
                    }

                    if cellar != nil {
                        Section {
                            Group {
                                Button("Apagar adega", role: .destructive) { confirmingDelete = true }
                            }
                            .conteudoClaro()
                        } footer: {
                            Text("Os vinhos não são apagados; só deixam de ter lugar.")
                        }
                    }
                }
                .listRowBackground(Tema.creme)
            }
            .fundoVinho()
            .navigationTitle(cellar == nil ? "Nova adega" : "Editar adega")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Apagar \(cellar?.name ?? "adega")?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Apagar adega", role: .destructive) {
                    if let cellar { context.delete(cellar) }
                    try? context.save()
                    dismiss()
                }
            }
        }
    }

    /// Prévia do formato da adega.
    private var miniatura: some View {
        let maior = max(fileiras.filter { !$0.cesto }.map(\.garrafas).max() ?? 4, 4)
        let lado: CGFloat = min(16, 260 / CGFloat(maior))
        return VStack(alignment: .leading, spacing: lado * 0.45) {
            ForEach(fileiras.indices, id: \.self) { i in
                let f = fileiras[i]
                if f.cesto {
                    // cesto: garrafas deitadas, em linhas
                    let porLinha = max(1, maior / 2)
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(0..<Int((Double(f.garrafas) / Double(porLinha)).rounded(.up)), id: \.self) { linha in
                            HStack(spacing: lado * 0.35) {
                                ForEach(0..<min(porLinha, f.garrafas - linha * porLinha), id: \.self) { _ in
                                    Capsule()
                                        .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1)
                                        .frame(width: lado * 2.2, height: lado * 0.7)
                                }
                            }
                        }
                    }
                    .padding(4)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.secondary.opacity(0.5)))
                } else {
                    HStack(spacing: lado * 0.35) {
                        ForEach(0..<f.garrafas, id: \.self) { _ in
                            Circle()
                                .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1)
                                .frame(width: lado, height: lado)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .animation(.snappy, value: fileiras)
    }

    private func save() {
        let nome = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let alvo: Cellar
        if let cellar {
            cellar.placements.filter { !cabe(row: $0.row, column: $0.column) }.forEach { context.delete($0) }
            alvo = cellar
        } else {
            alvo = Cellar(name: nome, rows: fileiras.count, columns: fileiras.map(\.garrafas).max() ?? 6)
            context.insert(alvo)
        }
        alvo.name = nome
        alvo.rows = fileiras.count
        alvo.columns = fileiras.map(\.garrafas).max() ?? 6
        alvo.rowSizes = fileiras.map(\.garrafas)
        alvo.rowKindsRaw = fileiras.map { $0.cesto ? "cesto" : "prateleira" }
        try? context.save()
        if cellar == nil { onCreate?(alvo) }
        dismiss()
    }
}
