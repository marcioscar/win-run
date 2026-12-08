#if DEBUG
import Foundation
import SwiftData

/// Só para testes no simulador: abre o app com uma adega de exemplo, em memória (não toca no iCloud).
/// Ativar com o argumento de inicialização `-demoAdega` (e `-demoDestaque` para já abrir com um vinho procurado).
enum DemoAdega {
    static var ativa: Bool { ProcessInfo.processInfo.arguments.contains("-demoAdega") }
    static var comDestaque: Bool { ProcessInfo.processInfo.arguments.contains("-demoDestaque") }

    static func container(_ esquema: Schema) -> ModelContainer? {
        guard ativa,
              let c = try? ModelContainer(for: esquema, configurations: ModelConfiguration(schema: esquema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        else { return nil }
        let ctx = c.mainContext
        let adega = Cellar(name: "Climatizada", rows: 6, columns: 6)
        adega.rowSizes = [6, 6, 6, 6, 6, 4]
        adega.rowKindsRaw = ["prateleira", "prateleira", "prateleira", "prateleira", "prateleira", "cesto"]
        ctx.insert(adega)

        let vinhos: [(String, String, WineType, Int)] = [
            ("Catena Malbec", "Catena Zapata", .tinto, 3),
            ("Royal Gran Reserva", "Bodegas Franco-Españolas", .tinto, 2),
            ("Cloudy Bay Sauvignon Blanc", "Cloudy Bay", .branco, 2),
            ("Whispering Angel", "Château d'Esclans", .rose, 2),
            ("Chandon Brut", "Chandon", .espumante, 3),
            ("Rutini Cabernet Malbec", "Rutini Wines", .tinto, 4),
            ("Taylor's 10 Anos", "Taylor's", .fortificado, 1),
            ("Château Rieussec", "Rieussec", .sobremesa, 1),
            ("Casillero del Diablo", "Concha y Toro", .tinto, 6),
        ]
        var lugares: [(Int, Int)] = []
        for r in 0..<adega.rows { for c in 0..<adega.size(ofRow: r) { lugares.append((r, c)) } }
        // espalha as garrafas deixando alguns buracos
        var i = 0
        for (nome, produtor, tipo, n) in vinhos {
            let w = Wine(name: nome, producer: produtor, wineType: tipo, bottles: n)
            ctx.insert(w)
            for _ in 0..<n {
                while i < lugares.count, i % 3 == 2, lugares[i].0 < 5 { i += 1 }
                guard i < lugares.count else { break }
                let p = BottlePlacement(row: lugares[i].0, column: lugares[i].1)
                p.cellar = adega; p.wine = w
                ctx.insert(p)
                i += 1
            }
        }
        try? ctx.save()
        return c
    }
}
#endif
