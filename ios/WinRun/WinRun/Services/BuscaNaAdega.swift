import Foundation

/// Procura na adega o vinho consultado (pelo código de barras ou pelo nome/produtor).
/// É rígida de propósito: "Catena Malbec" não é "D.V. Catena Malbec" nem "Catena Alta Malbec".
enum BuscaNaAdega {
    /// - extras: uva, região, país e classificação do vinho consultado (palavras que podem sobrar no nome)
    static func encontrar(nome: String, produtor: String, codigo: String?, extras: [String] = [],
                          em vinhos: [Wine]) -> [Wine] {
        if let codigo, !codigo.isEmpty {
            let pelo = vinhos.filter { $0.barcode == codigo }
            if !pelo.isEmpty { return pelo }
        }
        let doNome = significativas(nome)
        guard !doNome.isEmpty else { return [] }
        let doProdutor = significativas(produtor)
        let extrasConsulta = significativas(extras.joined(separator: " "))

        return vinhos.filter { w in
            let outro = significativas(w.name)
            guard !outro.isEmpty, !doNome.isDisjoint(with: outro) else { return false }
            // a diferença entre os nomes só pode ser de produtor, uva, região, país ou classificação
            let permitidas = doProdutor
                .union(significativas(w.producer))
                .union(extrasConsulta)
                .union(significativas([w.grape, w.region, w.country, w.classification].joined(separator: " ")))
            guard doNome.symmetricDifference(outro).isSubset(of: permitidas) else { return false }
            // o que sobra em comum precisa ter algo além do produtor (senão "Catena" casaria com qualquer Catena)
            let comumProprio = doNome.intersection(outro).subtracting(doProdutor).subtracting(significativas(w.producer))
            guard !comumProprio.isEmpty || doNome == outro else { return false }
            // se os dois têm produtor, precisa bater pelo menos uma palavra
            let produtorOutro = significativas(w.producer)
            if !doProdutor.isEmpty, !produtorOutro.isEmpty, doProdutor.isDisjoint(with: produtorOutro) { return false }
            return true
        }
        .sorted { ($0.bottles, $0.tastings.count) > ($1.bottles, $1.tastings.count) }
    }

    private static func significativas(_ texto: String) -> Set<String> {
        Set(ImagemGarrafa.palavras(texto)).subtracting(ImagemGarrafa.genericas)
    }
}
