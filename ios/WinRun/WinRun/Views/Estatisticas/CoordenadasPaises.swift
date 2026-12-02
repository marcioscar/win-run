import CoreLocation

/// Posição aproximada (centro das regiões vinícolas) de cada país, para o mapa das estatísticas.
enum CoordenadasPaises {
    static func coordenada(_ pais: String) -> CLLocationCoordinate2D? {
        let chave = pais.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .trimmingCharacters(in: .whitespaces)
        guard let (lat, lon) = tabela[chave] else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    // centro das regiões de vinho (não o centro geográfico): ex. Chile ≈ Vale Central, EUA ≈ Califórnia
    private static let tabela: [String: (Double, Double)] = [
        "argentina": (-33.0, -68.5), "chile": (-34.5, -71.0), "brasil": (-29.2, -51.5), "uruguai": (-34.5, -56.0),
        "uruguay": (-34.5, -56.0), "peru": (-14.0, -75.7), "bolivia": (-21.5, -64.7), "mexico": (32.0, -116.6),
        "estados unidos": (38.3, -122.3), "eua": (38.3, -122.3), "usa": (38.3, -122.3), "canada": (43.1, -79.2),
        "portugal": (40.5, -8.0), "espanha": (41.6, -3.7), "franca": (45.5, 2.0), "italia": (43.0, 11.5),
        "alemanha": (49.8, 7.5), "austria": (48.0, 16.0), "suica": (46.3, 7.0), "grecia": (38.5, 22.5),
        "hungria": (47.5, 19.0), "eslovenia": (46.0, 14.5), "croacia": (45.3, 15.5), "romenia": (45.5, 25.0),
        "moldavia": (47.0, 28.8), "bulgaria": (42.5, 25.0), "georgia": (41.9, 45.5), "turquia": (38.5, 28.0),
        "libano": (33.8, 35.9), "israel": (32.8, 35.2), "marrocos": (33.5, -6.5), "africa do sul": (-33.9, 19.0),
        "australia": (-34.5, 139.0), "nova zelandia": (-41.5, 173.9), "china": (38.5, 106.0), "japao": (35.7, 138.6),
        "inglaterra": (51.0, 0.5), "reino unido": (51.0, 0.5), "luxemburgo": (49.6, 6.3), "republica tcheca": (49.0, 16.6),
        "eslovaquia": (48.4, 17.6), "servia": (44.0, 20.9), "macedonia do norte": (41.6, 21.7), "chipre": (34.9, 33.0),
        "armenia": (40.0, 44.6), "india": (19.9, 73.8), "tunisia": (36.7, 10.3),
    ]
}
