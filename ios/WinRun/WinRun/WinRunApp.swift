import SwiftUI
import SwiftData

@main struct WinRunApp: App {
    /// Banco local sincronizado com o iCloud do usuário (CloudKit, banco privado).
    /// Se o iCloud não estiver disponível, os dados continuam só no aparelho.
    let container: ModelContainer = {
        let esquema = Schema([Wine.self, Tasting.self, Cellar.self, BottlePlacement.self])
        #if DEBUG
        if let demo = DemoAdega.container(esquema) { return demo }
        #endif
        let nuvem = ModelConfiguration(schema: esquema, cloudKitDatabase: .private("iCloud.com.marcioscar.winrun"))
        if let c = try? ModelContainer(for: esquema, configurations: nuvem) { return c }
        let local = ModelConfiguration(schema: esquema, cloudKitDatabase: .none)
        return try! ModelContainer(for: esquema, configurations: local)
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(container)
    }
}
