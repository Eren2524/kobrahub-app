import SwiftUI

@main
struct KobraHubApp: App {
    @State private var incoming: IncomingFile?
    @State private var tab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                PrinterView()
                    .tabItem { Label("Drucker", systemImage: "printer.fill") }
                    .tag(0)
                LibraryView()
                    .tabItem { Label("Bibliothek", systemImage: "square.grid.2x2.fill") }
                    .tag(1)
                JobsView()
                    .tabItem { Label("Aufträge", systemImage: "list.bullet.rectangle.fill") }
                    .tag(2)
                SettingsView()
                    .tabItem { Label("Einstellungen", systemImage: "gearshape.fill") }
                    .tag(3)
            }
            .tint(Theme.accent)
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                // STL/3MF aus Dateien, Safari, WhatsApp … mit "KobraHub" geöffnet
                if url.isFileURL, let file = readFile(at: url) {
                    incoming = file
                } else if url.scheme == "kobrahub" {
                    tab = url.host == "library" ? 1 : 0
                }
            }
            .sheet(item: $incoming) { file in
                SliceView(target: .upload(file))
            }
            .onAppear {
                if !API.isConfigured { tab = 3 }
            }
        }
    }
}
