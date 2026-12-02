import SwiftUI
import SwiftData

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Adega", systemImage: "square.grid.3x3.fill") {
                CellarView()
            }
            Tab("Vinhos", systemImage: "wineglass") {
                WineListView()
            }
            Tab("Consultar", systemImage: "magnifyingglass") {
                ConsultaView()
            }
            Tab("Degustações", systemImage: "list.star") {
                TastingListView()
            }
            Tab("Estatísticas", systemImage: "chart.pie.fill") {
                EstatisticasView()
            }
        }
        .tint(Tema.dourado)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Wine.self, Tasting.self, Cellar.self, BottlePlacement.self], inMemory: true)
        .preferredColorScheme(.dark)
}
