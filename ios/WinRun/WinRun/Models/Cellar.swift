import Foundation
import SwiftData

/// Uma adega física (climatizada, armário, rack…) organizada em fileiras × posições.
@Model
final class Cellar {
    var name: String = ""
    var rows: Int = 6
    /// tamanho padrão das fileiras (usado quando `rowSizes` não diz nada)
    var columns: Int = 8
    var createdAt: Date = Date.now
    /// garrafas em cada fileira (a fileira 0 é a de cima)
    var rowSizes: [Int] = []
    /// tipo de cada fileira: "prateleira" (garrafa de frente) ou "cesto" (garrafas deitadas de lado)
    var rowKindsRaw: [String] = []

    // o iCloud (CloudKit) exige relações opcionais; o nome no banco continua "placements"
    @Relationship(deleteRule: .cascade, originalName: "placements", inverse: \BottlePlacement.cellar)
    var placementsSalvas: [BottlePlacement]?
    var placements: [BottlePlacement] {
        get { placementsSalvas ?? [] }
        set { placementsSalvas = newValue }
    }

    init(name: String, rows: Int, columns: Int) {
        self.name = name
        self.rows = rows
        self.columns = columns
        self.createdAt = .now
    }

    func size(ofRow row: Int) -> Int {
        row < rowSizes.count ? rowSizes[row] : columns
    }

    func isBasket(_ row: Int) -> Bool {
        row < rowKindsRaw.count && rowKindsRaw[row] == "cesto"
    }

    var capacity: Int { (0..<rows).reduce(0) { $0 + size(ofRow: $1) } }

    /// a prateleira mais larga (define a largura do desenho)
    var maxShelfSize: Int {
        (0..<rows).filter { !isBasket($0) }.map { size(ofRow: $0) }.max() ?? columns
    }

    func contains(row: Int, column: Int) -> Bool {
        row >= 0 && row < rows && column >= 0 && column < size(ofRow: row)
    }

    func placement(row: Int, column: Int) -> BottlePlacement? {
        placements.first { $0.row == row && $0.column == column }
    }

    /// A, B, C… (depois de Z, número).
    static func columnLetter(_ column: Int) -> String {
        column < 26 ? String(Character(UnicodeScalar(UInt8(65 + column)))) : "\(column + 1)"
    }

    func positionLabel(row: Int, column: Int) -> String {
        if isBasket(row) { return "Cesto (fileira \(row + 1)) · \(column + 1)" }
        return "Fileira \(row + 1) · \(Cellar.columnLetter(column))"
    }
}

/// Uma garrafa guardada num lugar da adega.
@Model
final class BottlePlacement {
    var row: Int = 0
    var column: Int = 0
    var placedAt: Date = Date.now
    var cellar: Cellar?
    var wine: Wine?

    init(row: Int, column: Int) {
        self.row = row
        self.column = column
        self.placedAt = .now
    }

    /// "Climatizada · Fileira 3 · B"
    var label: String {
        guard let cellar else { return "" }
        return "\(cellar.name) · \(cellar.positionLabel(row: row, column: column))"
    }
}

extension Wine {
    /// Garrafas que ainda não têm lugar em nenhuma adega.
    var unplacedBottles: Int { max(0, bottles - placements.count) }

    /// Se há mais garrafas posicionadas do que garrafas no estoque (ex.: abriu uma),
    /// tira da adega as posições mais recentes.
    func ajustarPosicoes(_ context: ModelContext) {
        let excesso = placements.count - bottles
        guard excesso > 0 else { return }
        placements.sorted { $0.placedAt > $1.placedAt }.prefix(excesso).forEach { context.delete($0) }
        try? context.save()
    }
}
