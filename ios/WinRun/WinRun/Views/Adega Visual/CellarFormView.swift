import SwiftUI
import SwiftData

/// Criar ou editar uma adega (nome e tamanho).
struct CellarFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let cellar: Cellar?
    var onCreate: ((Cellar) -> Void)? = nil

    @State private var name: String
    @State private var rows: Int
    @State private var columns: Int
    @State private var confirmingDelete = false

    init(cellar: Cellar?, onCreate: ((Cellar) -> Void)? = nil) {
        self.cellar = cellar
        self.onCreate = onCreate
        _name = State(initialValue: cellar?.name ?? "")
        _rows = State(initialValue: cellar?.rows ?? 6)
        _columns = State(initialValue: cellar?.columns ?? 6)
    }

    /// garrafas que ficariam fora se a adega encolher
    private var foraDoTamanho: Int {
        cellar?.placements.filter { $0.row >= rows || $0.column >= columns }.count ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nome") {
                    TextField("Ex.: Climatizada, Armário da sala", text: $name)
                        .textInputAutocapitalization(.sentences)
                }

                Section {
                    Stepper(value: $rows, in: 1...30) {
                        LabeledContent("Fileiras (prateleiras)", value: "\(rows)")
                    }
                    Stepper(value: $columns, in: 1...20) {
                        LabeledContent("Garrafas por fileira", value: "\(columns)")
                    }
                } header: {
                    Text("Tamanho")
                } footer: {
                    if foraDoTamanho > 0 {
                        Text("\(foraDoTamanho) garrafa\(foraDoTamanho == 1 ? "" : "s") ficaria\(foraDoTamanho == 1 ? "" : "m") fora do novo tamanho e sairia\(foraDoTamanho == 1 ? "" : "m") da adega (o vinho continua na lista).")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Cabem \(rows * columns) garrafas.")
                    }
                }

                Section {
                    miniatura
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }

                if cellar != nil {
                    Section {
                        Button("Apagar adega", role: .destructive) { confirmingDelete = true }
                    } footer: {
                        Text("Os vinhos não são apagados; só deixam de ter lugar.")
                    }
                }
            }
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
        let lado: CGFloat = min(14, 260 / CGFloat(max(rows, columns)))
        return VStack(spacing: lado * 0.35) {
            ForEach(0..<rows, id: \.self) { _ in
                HStack(spacing: lado * 0.35) {
                    ForEach(0..<columns, id: \.self) { _ in
                        Circle()
                            .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1)
                            .frame(width: lado, height: lado)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .animation(.snappy, value: rows)
        .animation(.snappy, value: columns)
    }

    private func save() {
        let nome = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let cellar {
            cellar.placements.filter { $0.row >= rows || $0.column >= columns }.forEach { context.delete($0) }
            cellar.name = nome
            cellar.rows = rows
            cellar.columns = columns
        } else {
            let nova = Cellar(name: nome, rows: rows, columns: columns)
            context.insert(nova)
            try? context.save()
            onCreate?(nova)
        }
        try? context.save()
        dismiss()
    }
}
