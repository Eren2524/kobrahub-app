import SwiftUI

@main
struct KobraHubApp: App {
    @StateObject private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(router)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        TabView(selection: $router.tab) {
            PrinterView()
                .tabItem { Label("Drucker", systemImage: "printer.fill") }
                .tag(Tab.printer)
            SlicerView(plate: router.plate)
                .tabItem { Label("Slicer", systemImage: "cube.transparent.fill") }
                .tag(Tab.slicer)
            LibraryView()
                .tabItem { Label("Bibliothek", systemImage: "square.grid.2x2.fill") }
                .tag(Tab.library)
            JobsView()
                .tabItem { Label("Aufträge", systemImage: "list.bullet.rectangle.fill") }
                .tag(Tab.jobs)
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape.fill") }
                .tag(Tab.settings)
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .onOpenURL { url in
            // STL/3MF aus Dateien, Safari, WhatsApp … mit „KobraHub“ geöffnet → speichern + auf die Platte
            if url.isFileURL, let file = readFile(at: url) {
                router.tab = Tab.slicer
                Task { await router.plate.importFile(file) }
            } else if url.scheme == "kobrahub", url.host == "setup" {
                // kobrahub://setup?server=http://100.x.y.z:8939&key=… → Einstellungen automatisch eintragen
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let server = items.first(where: { $0.name == "server" })?.value, !server.isEmpty {
                    UserDefaults.standard.set(server, forKey: "serverURL")
                }
                if let key = items.first(where: { $0.name == "key" })?.value, !key.isEmpty {
                    UserDefaults.standard.set(key, forKey: "apiKey")
                }
                router.tab = Tab.printer
            } else if url.scheme == "kobrahub" {
                switch url.host {
                case "slicer": router.tab = Tab.slicer
                case "library": router.tab = Tab.library
                default: router.tab = Tab.printer
                }
            }
        }
        .onAppear {
            if !API.isConfigured { router.tab = Tab.settings }
        }
    }
}
