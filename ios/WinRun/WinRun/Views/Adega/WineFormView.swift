import SwiftUI
import SwiftData
import PhotosUI

struct WineFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let wine: Wine?

    @State private var name: String
    @State private var producer: String
    @State private var vintageText: String
    @State private var wineType: WineType
    @State private var grape: String
    @State private var country: String
    @State private var region: String
    @State private var bottles: Int
    @State private var notes: String
    @State private var photo: Data?
    @State private var bottleImage: Data?
    @State private var buscandoFoto = false

    @State private var classification: String
    @State private var alcohol: String
    @State private var aging: String
    @State private var tastingNotes: String
    @State private var pairing: String
    @State private var servingTemp: String
    @State private var cellaring: String
    @State private var ratings: String
    @State private var about: String
    @State private var sources: [String]
    @State private var priceBRL: Double?
    @State private var priceSummary: String
    @State private var reviews: [ExpertReview]
    @State private var researchedAt: Date?

    @State private var photoItem: PhotosPickerItem?
    @State private var showingCamera = false

    @State private var lendoRotulo = false
    @State private var erroRotulo: String?
    @State private var rotuloPreenchido = false

    // código de barras
    let codigoInicial: String?
    @State private var barcode: String
    @State private var mostrandoLeitor = false
    @State private var consultandoCodigo = false
    @State private var mensagemCodigo: String?
    @State private var fotoDaBaseAberta = false
    @State private var vinhoComMesmoCodigo: Wine?

    init(wine: Wine?, codigoInicial: String? = nil) {
        self.wine = wine
        self.codigoInicial = codigoInicial
        _barcode = State(initialValue: wine?.barcode ?? "")
        _name = State(initialValue: wine?.name ?? "")
        _producer = State(initialValue: wine?.producer ?? "")
        _vintageText = State(initialValue: wine?.vintage.map(String.init) ?? "")
        _wineType = State(initialValue: wine?.wineType ?? .tinto)
        _grape = State(initialValue: wine?.grape ?? "")
        _country = State(initialValue: wine?.country ?? "")
        _region = State(initialValue: wine?.region ?? "")
        _bottles = State(initialValue: wine?.bottles ?? 1)
        _notes = State(initialValue: wine?.notes ?? "")
        _photo = State(initialValue: wine?.photo)
        _bottleImage = State(initialValue: wine?.bottleImage)
        _classification = State(initialValue: wine?.classification ?? "")
        _alcohol = State(initialValue: wine?.alcohol ?? "")
        _aging = State(initialValue: wine?.aging ?? "")
        _tastingNotes = State(initialValue: wine?.tastingNotes ?? "")
        _pairing = State(initialValue: wine?.pairing ?? "")
        _servingTemp = State(initialValue: wine?.servingTemp ?? "")
        _cellaring = State(initialValue: wine?.cellaring ?? "")
        _ratings = State(initialValue: wine?.ratings ?? "")
        _about = State(initialValue: wine?.about ?? "")
        _sources = State(initialValue: wine?.sources ?? [])
        _priceBRL = State(initialValue: wine?.priceBRL)
        _priceSummary = State(initialValue: wine?.priceSummary ?? "")
        _reviews = State(initialValue: wine?.reviews ?? [])
        _researchedAt = State(initialValue: wine?.researchedAt)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    photoSection

                    Section("Vinho") {
                        Group {
                            TextField("Nome", text: $name)
                                .textInputAutocapitalization(.words)
                            TextField("Produtor / vinícola", text: $producer)
                                .textInputAutocapitalization(.words)
                            TextField("Safra (ex.: 2019)", text: $vintageText)
                                .keyboardType(.numberPad)
                            Picker("Tipo", selection: $wineType) {
                                ForEach(WineType.allCases) { type in
                                    Text(type.label).tag(type)
                                }
                            }
                            if !barcode.isEmpty {
                                LabeledContent("Código de barras") {
                                    TextField("EAN", text: $barcode)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.trailing)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .conteudoClaro()
                    }

                    Section("Origem") {
                        Group {
                            TextField("Uva(s)", text: $grape)
                                .textInputAutocapitalization(.words)
                            TextField("País", text: $country)
                                .textInputAutocapitalization(.words)
                            TextField("Região", text: $region)
                                .textInputAutocapitalization(.words)
                        }
                        .conteudoClaro()
                    }

                    Section("Adega") {
                        Group {
                            Stepper(value: $bottles, in: 0...999) {
                                HStack {
                                    Text("Garrafas")
                                    Spacer()
                                    Text("\(bottles)")
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .conteudoClaro()
                    }

                    Section {
                        Group {
                            TextField("Classificação (ex.: Gran Reserva)", text: $classification)
                            TextField("Teor alcoólico", text: $alcohol)
                            TextField("Amadurecimento", text: $aging, axis: .vertical)
                            TextField("Temperatura de serviço", text: $servingTemp)
                            TextField("Potencial de guarda", text: $cellaring)
                            TextField("Pontuações", text: $ratings, axis: .vertical)
                            TextField("Preço (lojas e faixa)", text: $priceSummary, axis: .vertical)
                            TextField("Notas de degustação", text: $tastingNotes, axis: .vertical)
                                .lineLimit(2...8)
                            TextField("Harmonização", text: $pairing, axis: .vertical)
                            TextField("Sobre o produtor e o vinho", text: $about, axis: .vertical)
                                .lineLimit(2...10)
                        }
                        .conteudoClaro()
                    } header: {
                        Text("Ficha")
                    } footer: {
                        if !sources.isEmpty {
                            Text("Pesquisado em \(sources.count) fonte\(sources.count == 1 ? "" : "s") na web.")
                        }
                    }

                    Section("Observações") {
                        Group {
                            TextField("Onde comprou, quando abrir, harmonização…", text: $notes, axis: .vertical)
                                .lineLimit(3...8)
                        }
                        .conteudoClaro()
                    }
                }
                .listRowBackground(Tema.creme)
            }
            .fundoVinho()
            .scrollDismissesKeyboard(.interactively)
            .botaoOKTeclado()
            .navigationTitle(wine == nil ? "Novo vinho" : "Editar vinho")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") { save() }
                        .disabled(!canSave)
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        photo = image.jpegForStorage()
                        lerRotuloAutomatico()
                    }
                    photoItem = nil
                }
            }
            .sheet(isPresented: $mostrandoLeitor) {
                LeitorCodigoBarrasSheet { codigo in
                    Task { await processarCodigo(codigo) }
                }
            }
            .task {
                if let codigoInicial, barcode.isEmpty { await processarCodigo(codigoInicial) }
            }
            .confirmationDialog("Este vinho já está na sua adega", isPresented: Binding(
                get: { vinhoComMesmoCodigo != nil },
                set: { if !$0 { vinhoComMesmoCodigo = nil } }
            ), titleVisibility: .visible) {
                if let existente = vinhoComMesmoCodigo {
                    Button("Somar 1 garrafa a \(existente.displayName)") {
                        existente.bottles += 1
                        try? context.save()
                        dismiss()
                    }
                    Button("Cadastrar como outro vinho") {
                        let codigo = barcode
                        vinhoComMesmoCodigo = nil
                        Task { await processarCodigo(codigo, ignorarExistente: true) }
                    }
                    Button("Cancelar", role: .cancel) {}
                }
            } message: {
                if let existente = vinhoComMesmoCodigo {
                    Text("O código \(barcode) é do \(existente.displayName) (\(existente.bottles) garrafa\(existente.bottles == 1 ? "" : "s")).")
                }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                CameraPicker { image in
                    photo = image.jpegForStorage()
                    lerRotuloAutomatico()
                }
                .ignoresSafeArea()
            }
        }
    }

    private var photoSection: some View {
        Section {
            Group {
                HStack(spacing: 16) {
                    Spacer()
                    // foto oficial da garrafa (encontrada na pesquisa)
                    if let bottleImage, let image = UIImage(data: bottleImage) {
                        VStack(spacing: 4) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 200)
                            Button("Remover", systemImage: "xmark.circle", role: .destructive) { self.bottleImage = nil }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remover foto oficial")
                        }
                    } else if buscandoFoto {
                        VStack(spacing: 6) {
                            ProgressView()
                            Text("Buscando foto\nda garrafa…")
                                .font(.caption2)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 80, height: 200)
                    }
                    if let photo, let image = UIImage(data: photo) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 150, height: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(wineType.color.opacity(0.18))
                            .frame(width: 150, height: 200)
                            .overlay {
                                VStack(spacing: 6) {
                                    Image(systemName: "camera")
                                        .font(.title)
                                    Text("Foto do rótulo")
                                        .font(.caption)
                                }
                                .foregroundStyle(wineType.color)
                            }
                    }
                    Spacer()
                }
                .listRowBackground(Color.clear)

                HStack(spacing: 20) {
                    Spacer()
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("Câmera", systemImage: "camera") { showingCamera = true }
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Galeria", systemImage: "photo.on.rectangle")
                    }
                    if photo != nil {
                        Button("Remover", systemImage: "trash", role: .destructive) { photo = nil }
                    }
                    Spacer()
                }
                .buttonStyle(.borderless)
                .font(.subheadline)

                // código de barras: consulta grátis na base aberta e reconhece garrafas repetidas
                Button {
                    mostrandoLeitor = true
                } label: {
                    HStack {
                        Spacer()
                        if consultandoCodigo {
                            ProgressView()
                            Text("Consultando o código…")
                        } else {
                            Label(barcode.isEmpty ? "Escanear código de barras" : "Escanear de novo",
                                  systemImage: "barcode.viewfinder")
                        }
                        Spacer()
                    }
                }
                .disabled(consultandoCodigo || lendoRotulo)
                if let mensagemCodigo {
                    Text(mensagemCodigo)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if photo != nil {
                    Button {
                        Task { await lerRotulo() }
                    } label: {
                        HStack {
                            Spacer()
                            if lendoRotulo {
                                ProgressView()
                                Text("Lendo e pesquisando o vinho…")
                            } else {
                                Label(rotuloPreenchido ? "Ler de novo com IA" : "Preencher com IA", systemImage: "sparkles")
                            }
                            Spacer()
                        }
                    }
                    .disabled(lendoRotulo)

                    if lendoRotulo {
                        Text("A IA está buscando produtor, notas, harmonização, preços e avaliações de especialistas na internet. Leva de 30 segundos a 1 minuto.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let erroRotulo {
                        Text(erroRotulo)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .conteudoClaro()
        }
    }

    /// Ao escolher a foto de um vinho novo, já tenta ler o rótulo (se o token estiver configurado).
    private func lerRotuloAutomatico() {
        guard wine == nil, ChaveAnthropic.configurada else { return }
        Task { await lerRotulo() }
    }

    private func lerRotulo() async {
        guard let photo, !lendoRotulo else { return }
        lendoRotulo = true
        erroRotulo = nil
        defer { lendoRotulo = false }
        do {
            let rotulo = try await LeitorRotulo.ler(jpeg: photo)
            aplicar(rotulo)
            rotuloPreenchido = true
            buscarFotoOficialDepois(rotulo)
        } catch {
            erroRotulo = error.localizedDescription
        }
    }

    /// A foto oficial da garrafa vem depois (não trava o formulário).
    private func buscarFotoOficialDepois(_ rotulo: RotuloLido) {
        guard bottleImage == nil else { return }
        Task {
            buscandoFoto = true
            defer { buscandoFoto = false }
            let nomeVinho = name.isEmpty ? rotulo.nome : name
            let produtorVinho = producer.isEmpty ? rotulo.produtor : producer
            if let imagem = await ImagemGarrafa.buscar(nome: nomeVinho, produtor: produtorVinho,
                                                       extras: [grape, region, country],
                                                       paginaComFoto: rotulo.paginaComFoto,
                                                       outrasPaginas: rotulo.paginasParaFoto),
               bottleImage == nil {
                bottleImage = imagem
            }
        }
    }

    // MARK: - Código de barras

    /// 1) já tem na adega? oferece somar garrafa  2) base aberta (grátis): nome, produtor, foto
    /// 3) com o nome, a IA completa a ficha e acha a foto oficial
    private func processarCodigo(_ codigo: String, ignorarExistente: Bool = false) async {
        let numeros = codigo.filter(\.isNumber)
        guard numeros.count >= 8 else { return }
        barcode = numeros
        mensagemCodigo = nil

        if wine == nil, !ignorarExistente,
           let existente = try? context.fetch(FetchDescriptor<Wine>(predicate: #Predicate { $0.barcode == numeros })).first {
            vinhoComMesmoCodigo = existente
            return
        }

        consultandoCodigo = true
        let produto = await OpenFoodFacts.buscar(codigo: numeros)
        if let produto {
            if name.trimmingCharacters(in: .whitespaces).isEmpty { name = produto.nome }
            if producer.trimmingCharacters(in: .whitespaces).isEmpty { producer = produto.marca }
            if photo == nil, let url = produto.urlImagem, let imagem = await OpenFoodFacts.baixarImagem(url) {
                photo = imagem
                fotoDaBaseAberta = true
            }
        }
        consultandoCodigo = false

        guard produto != nil else {
            mensagemCodigo = "Código \(numeros) guardado. Ele não está na base aberta do Open Food Facts; tire uma foto do rótulo que a IA preenche o resto."
            return
        }
        mensagemCodigo = "Encontrado no Open Food Facts" + (fotoDaBaseAberta ? " (foto do rótulo: Open Food Facts, CC BY-SA)." : ".")

        // com o nome em mãos, a IA completa a ficha (uva, região, preços, críticas) e a foto oficial
        guard ChaveAnthropic.configurada, !name.isEmpty, !lendoRotulo else { return }
        lendoRotulo = true
        erroRotulo = nil
        defer { lendoRotulo = false }
        do {
            let rotulo = try await LeitorRotulo.pesquisar(nome: name, produtor: producer, safra: Int(vintageText))
            aplicar(rotulo)
            rotuloPreenchido = true
            buscarFotoOficialDepois(rotulo)
        } catch {
            erroRotulo = error.localizedDescription
        }
    }

    /// Preenche só os campos vazios — não apaga o que você já digitou.
    private func aplicar(_ r: RotuloLido) {
        func preencher(_ campo: inout String, _ valor: String) {
            if campo.trimmingCharacters(in: .whitespaces).isEmpty { campo = valor }
        }
        preencher(&name, r.nome)
        preencher(&producer, r.produtor)
        if vintageText.isEmpty, let safra = r.safra { vintageText = String(safra) }
        preencher(&grape, r.uva)
        preencher(&country, r.pais)
        preencher(&region, r.regiao)
        preencher(&classification, r.classificacao)
        preencher(&alcohol, r.teorAlcoolico)
        preencher(&aging, r.amadurecimento)
        preencher(&tastingNotes, r.notasDegustacao)
        preencher(&pairing, r.harmonizacao)
        preencher(&servingTemp, r.temperaturaServico)
        preencher(&cellaring, r.potencialGuarda)
        preencher(&ratings, r.pontuacoes)
        preencher(&about, r.sobre)
        if !r.fontes.isEmpty { sources = r.fontes }
        if let tipo = WineType(rawValue: r.tipo) { wineType = tipo }
        // preço e avaliações mudam com o tempo: sempre ficam com a pesquisa mais recente
        priceBRL = r.precoMedioBRL
        if let resumo = r.precoResumo { priceSummary = resumo }
        if !r.reviews.isEmpty { reviews = r.reviews }
        researchedAt = .now
    }

    private func save() {
        let target: Wine
        if let wine {
            target = wine
        } else {
            target = Wine(name: "")
            context.insert(target)
        }
        let trim: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        target.name = trim(name)
        target.producer = trim(producer)
        target.vintage = Int(trim(vintageText))
        target.wineType = wineType
        target.grape = trim(grape)
        target.country = trim(country)
        target.region = trim(region)
        target.bottles = bottles
        target.notes = trim(notes)
        if target.photo != photo { target.rotuloArea = "" }   // foto nova: procurar o rótulo de novo
        target.photo = photo
        target.bottleImage = bottleImage
        target.barcode = barcode.filter(\.isNumber)
        target.classification = trim(classification)
        target.alcohol = trim(alcohol)
        target.aging = trim(aging)
        target.tastingNotes = trim(tastingNotes)
        target.pairing = trim(pairing)
        target.servingTemp = trim(servingTemp)
        target.cellaring = trim(cellaring)
        target.ratings = trim(ratings)
        target.about = trim(about)
        target.sources = sources
        target.priceBRL = priceBRL
        target.priceSummary = trim(priceSummary)
        target.reviews = reviews
        target.researchedAt = researchedAt
        target.ajustarPosicoes(context)
        dismiss()
    }
}
