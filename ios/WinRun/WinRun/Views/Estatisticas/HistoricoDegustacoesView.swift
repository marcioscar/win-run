import SwiftUI
import SwiftData

/// Histórico dos vinhos já degustados: linha do tempo por mês ou um resumo por vinho.
struct HistoricoDegustacoesView: View {
    @Query(sort: \Tasting.date, order: .reverse) private var degustacoes: [Tasting]

    enum Modo: String, CaseIterable, Identifiable {
        case data = "Por data", vinho = "Por vinho"
        var id: String { rawValue }
    }
    @State private var modo: Modo = .data
    @State private var busca = ""
    @State private var soAsMelhores = false
    @State private var editando: Tasting?

    /// degustações que passam na busca e no filtro de nota
    private var filtradas: [Tasting] {
        degustacoes.filter { d in
            guard let w = d.wine else { return false }
            if soAsMelhores, d.rating < 4 { return false }
            return busca.isEmpty || w.matches(busca) || d.place.localizedStandardContains(busca)
                || d.notes.localizedStandardContains(busca)
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Mostrar", selection: $modo) {
                    ForEach(Modo.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Só as de 4★ ou mais", isOn: $soAsMelhores)
                    .tint(Tema.dourado)
            }
            .listRowBackground(Tema.vidroFume)

            if filtradas.isEmpty {
                ContentUnavailableView(degustacoes.isEmpty ? "Nenhuma degustação ainda" : "Nada encontrado",
                                       systemImage: "list.star",
                                       description: Text(degustacoes.isEmpty
                                                         ? "Registre o que você bebe na aba Degustações."
                                                         : "Mude a busca ou o filtro."))
                    .listRowBackground(Color.clear)
            } else if modo == .data {
                porData
            } else {
                porVinho
            }
        }
        .fundoVinho()
        .navigationTitle("Histórico")
        .searchable(text: $busca, prompt: "Vinho, lugar, comentário")
        .sheet(item: $editando) { TastingFormView(tasting: $0) }
    }

    // MARK: - Por data (linha do tempo)

    private var porData: some View {
        let cal = Calendar.current
        let meses = Dictionary(grouping: filtradas) { cal.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .sorted { $0.key > $1.key }
        return ForEach(meses, id: \.key) { mes, itens in
            Section {
                ForEach(itens) { d in
                    if let w = d.wine {
                        NavigationLink(value: w) { linhaDegustacao(d, w) }
                            .swipeActions {
                                Button("Editar", systemImage: "pencil") { editando = d }.tint(Tema.vinhoForte)
                            }
                    }
                }
            } header: {
                HStack {
                    Text(mes.formatted(.dateTime.month(.wide).year())).textCase(nil)
                    Spacer()
                    Text(resumoDoMes(itens)).textCase(nil)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Tema.dourado)
            }
            .listRowBackground(Tema.vidroFume)
        }
    }

    private func resumoDoMes(_ itens: [Tasting]) -> String {
        let gasto = itens.compactMap(\.price).reduce(0, +)
        let n = itens.count
        return "\(n) \(n == 1 ? "vinho" : "vinhos")" + (gasto > 0 ? " · \(Fmt.price(gasto))" : "")
    }

    private func linhaDegustacao(_ d: Tasting, _ w: Wine) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(d.date.formatted(.dateTime.day())).font(.title3.weight(.bold).monospacedDigit())
                Text(d.date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 36)
            WineThumbnail(wine: w, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(w.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                if d.rating > 0 { StarsLabel(rating: Double(d.rating), size: 10) }
                let extra = [d.place, d.notes].filter { !$0.isEmpty }.joined(separator: " · ")
                if !extra.isEmpty {
                    Text(extra).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let preco = d.price {
                Text(Fmt.price(preco)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Por vinho (cada vinho uma vez)

    struct ResumoVinho: Identifiable {
        let vinho: Wine
        let vezes: Int
        let ultima: Date
        let media: Double?
        let gasto: Double
        var id: PersistentIdentifier { vinho.persistentModelID }
    }

    private var resumos: [ResumoVinho] {
        Dictionary(grouping: filtradas) { $0.wine!.persistentModelID }
            .compactMap { _, itens -> ResumoVinho? in
                guard let w = itens.first?.wine else { return nil }
                let notas = itens.map(\.rating).filter { $0 > 0 }
                return ResumoVinho(vinho: w, vezes: itens.count,
                                   ultima: itens.map(\.date).max() ?? .now,
                                   media: notas.isEmpty ? nil : Double(notas.reduce(0, +)) / Double(notas.count),
                                   gasto: itens.compactMap(\.price).reduce(0, +))
            }
            .sorted { $0.ultima > $1.ultima }
    }

    private var porVinho: some View {
        Section {
            ForEach(resumos) { r in
                NavigationLink(value: r.vinho) {
                    HStack(spacing: 12) {
                        WineThumbnail(wine: r.vinho, size: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.vinho.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                            HStack(spacing: 6) {
                                if let m = r.media { StarsLabel(rating: m, size: 10) }
                                Text("\(r.vezes)× · última em \(r.ultima.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(r.vinho.bottles > 0
                                 ? "Ainda tem \(r.vinho.bottles) garrafa\(r.vinho.bottles == 1 ? "" : "s")"
                                 : "Sem garrafas na adega")
                                .font(.caption2)
                                .foregroundStyle(r.vinho.bottles > 0 ? Tema.dourado : .secondary)
                        }
                        Spacer(minLength: 4)
                        if r.gasto > 0 {
                            Text(Fmt.price(r.gasto)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            Text("\(resumos.count) vinhos diferentes").textCase(nil)
                .font(.caption.weight(.semibold)).foregroundStyle(Tema.dourado)
        }
        .listRowBackground(Tema.vidroFume)
    }
}
