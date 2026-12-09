import Foundation
import SwiftData

enum WineType: String, CaseIterable, Identifiable, Codable {
    case tinto, branco, rose, espumante, sobremesa, fortificado

    var id: String { rawValue }

    var label: String {
        switch self {
        case .tinto: "Tinto"
        case .branco: "Branco"
        case .rose: "Rosé"
        case .espumante: "Espumante"
        case .sobremesa: "Sobremesa"
        case .fortificado: "Fortificado"
        }
    }
}

/// Nota de um crítico ou publicação (ex.: "Wine Enthusiast", "93 pts", "comentário").
nonisolated struct ExpertReview: Codable, Hashable, Sendable {
    var critic: String
    var score: String
    var comment: String
}

@Model
final class Wine {
    var name: String = ""
    var producer: String = ""
    var vintage: Int?
    var typeRaw: String = WineType.tinto.rawValue
    var grape: String = ""
    var country: String = ""
    var region: String = ""
    var bottles: Int = 0
    var notes: String = ""
    /// código de barras (EAN) da garrafa — para reconhecer a próxima garrafa igual
    var barcode: String = ""
    @Attribute(.externalStorage) var photo: Data?
    /// onde está o rótulo na foto tirada ("x y largura altura", 0–1; "-" = não achou; vazio = ainda não procurou)
    var rotuloArea: String = ""
    /// foto "oficial" da garrafa encontrada na web (ex.: Vivino, com fundo transparente)
    @Attribute(.externalStorage) var bottleImage: Data?

    // Ficha (normalmente preenchida pela IA)
    var classification: String = ""
    var alcohol: String = ""
    var aging: String = ""
    var tastingNotes: String = ""
    var pairing: String = ""
    var servingTemp: String = ""
    var cellaring: String = ""
    var ratings: String = ""
    var about: String = ""
    var sources: [String] = []

    // Preço e avaliações (pesquisados pela IA; mudam com o tempo)
    var priceBRL: Double?
    var priceSummary: String = ""
    var reviews: [ExpertReview] = []
    var researchedAt: Date?
    var createdAt: Date = Date.now

    // o iCloud (CloudKit) exige relações opcionais; o nome no banco continua "tastings"
    @Relationship(deleteRule: .cascade, originalName: "tastings", inverse: \Tasting.wine)
    var tastingsSalvas: [Tasting]?
    var tastings: [Tasting] {
        get { tastingsSalvas ?? [] }
        set { tastingsSalvas = newValue }
    }

    /// Onde as garrafas deste vinho estão guardadas.
    @Relationship(deleteRule: .cascade, originalName: "placements", inverse: \BottlePlacement.wine)
    var placementsSalvas: [BottlePlacement]?
    var placements: [BottlePlacement] {
        get { placementsSalvas ?? [] }
        set { placementsSalvas = newValue }
    }

    init(name: String, producer: String = "", vintage: Int? = nil, wineType: WineType = .tinto,
         grape: String = "", country: String = "", region: String = "", bottles: Int = 1) {
        self.name = name
        self.producer = producer
        self.vintage = vintage
        self.typeRaw = wineType.rawValue
        self.grape = grape
        self.country = country
        self.region = region
        self.bottles = bottles
        self.createdAt = .now
    }

    var wineType: WineType {
        get { WineType(rawValue: typeRaw) ?? .tinto }
        set { typeRaw = newValue.rawValue }
    }

    /// "Nome 2019"
    var displayName: String {
        if let vintage { return "\(name) \(vintage)" }
        return name
    }

    /// "Produtor · Região, País"
    var subtitle: String {
        let origin = [region, country].filter { !$0.isEmpty }.joined(separator: ", ")
        return [producer, origin].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var averageRating: Double? {
        guard !tastings.isEmpty else { return nil }
        return Double(tastings.map(\.rating).reduce(0, +)) / Double(tastings.count)
    }

    func matches(_ search: String) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return [name, producer, grape, country, region, vintage.map(String.init) ?? ""]
            .contains { $0.localizedStandardContains(q) }
    }
}

@Model
final class Tasting {
    var date: Date = Date.now
    var rating: Int = 0
    var notes: String = ""
    var price: Double?
    var place: String = ""
    var wine: Wine?

    init(date: Date = .now, rating: Int = 0, notes: String = "", price: Double? = nil, place: String = "") {
        self.date = date
        self.rating = rating
        self.notes = notes
        self.price = price
        self.place = place
    }
}

// MARK: - Degustações repetidas

extension Tasting {
    /// Sem nota, lugar, preço nem comentário (ex.: salva às pressas ao abrir a garrafa na adega).
    var vazia: Bool {
        rating == 0 && price == nil
            && notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Duas degustações do mesmo vinho com até 2 dias de diferença contam como a mesma ocasião.
    func mesmaOcasiao(_ data: Date) -> Bool {
        abs(date.timeIntervalSince(data)) <= 2 * 24 * 3600
    }

    /// Apaga as degustações vazias que repetem outra do mesmo vinho na mesma ocasião.
    /// Nunca apaga uma degustação com qualquer informação.
    static func limparRepetidas(_ todas: [Tasting], context: ModelContext) {
        var apagou = false
        for t in todas where t.vazia {
            guard let vinho = t.wine else { continue }
            let repete = vinho.tastings.contains { outra in
                outra.persistentModelID != t.persistentModelID && outra.mesmaOcasiao(t.date)
                    && (!outra.vazia || outra.date < t.date)   // entre duas vazias, fica a mais antiga
            }
            if repete { context.delete(t); apagou = true }
        }
        if apagou { try? context.save() }
    }
}
