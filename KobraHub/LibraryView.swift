import SwiftUI

// MARK: - Kategorien & Filter (IDs von Printables)

struct LibCategory: Identifiable, Hashable {
    let id: Int
    let name: String
    let icon: String
}

struct LibCollection: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let icon: String
    let color: Color
    let query: String
    var category: Int? = nil
    var sort: String = "popular"
}

struct LibGroup: Identifiable {
    let id: Int
    let name: String
    let icon: String
    let subs: [LibCategory]
    var asCategory: LibCategory { LibCategory(id: id, name: name, icon: icon) }
}

enum LibCatalog {
    static let featured: [LibCategory] = [
        .init(id: 138, name: "Für deinen Kobra", icon: "printer.fill"),
        .init(id: 21, name: "Gadgets", icon: "sparkles"),
        .init(id: 50, name: "Organizer", icon: "tray.2.fill"),
        .init(id: 49, name: "Werkzeug", icon: "wrench.and.screwdriver.fill"),
        .init(id: 3, name: "Haushalt", icon: "house.fill"),
        .init(id: 89, name: "Auto", icon: "car.fill"),
        .init(id: 33, name: "Fidget & Rätsel", icon: "puzzlepiece.extension.fill"),
        .init(id: 30, name: "Spielzeug", icon: "gamecontroller.fill"),
        .init(id: 44, name: "Deko", icon: "sparkle"),
        .init(id: 52, name: "Elektronik", icon: "cpu.fill"),
        .init(id: 53, name: "Garten", icon: "leaf.fill"),
        .init(id: 70, name: "Weihnachten", icon: "snowflake"),
    ]

    static let groups: [LibGroup] = [
        .init(id: 1, name: "3D-Drucker", icon: "printer.fill", subs: [
            .init(id: 138, name: "Anycubic-Teile & Upgrades", icon: "printer.fill"),
            .init(id: 40, name: "Drucker-Zubehör", icon: "shippingbox.fill"),
            .init(id: 12, name: "Testmodelle", icon: "checkmark.seal.fill"),
            .init(id: 2, name: "Andere Drucker-Teile", icon: "gearshape.2.fill"),
        ]),
        .init(id: 21, name: "Gadgets", icon: "sparkles", subs: [
            .init(id: 28, name: "Handy & Tablet", icon: "iphone"),
            .init(id: 27, name: "Computer", icon: "desktopcomputer"),
            .init(id: 25, name: "Audio", icon: "headphones"),
            .init(id: 26, name: "Foto & Video", icon: "camera.fill"),
            .init(id: 100, name: "Videospiele", icon: "gamecontroller.fill"),
            .init(id: 140, name: "VR", icon: "visionpro"),
            .init(id: 43, name: "Andere Gadgets", icon: "sparkles"),
        ]),
        .init(id: 48, name: "Hobby & Maker", icon: "hammer.fill", subs: [
            .init(id: 49, name: "Werkzeug", icon: "wrench.and.screwdriver.fill"),
            .init(id: 50, name: "Organizer", icon: "tray.2.fill"),
            .init(id: 89, name: "Auto", icon: "car.fill"),
            .init(id: 52, name: "Elektronik", icon: "cpu.fill"),
            .init(id: 51, name: "Mechanische Teile", icon: "gearshape.fill"),
            .init(id: 64, name: "RC & Robotik", icon: "antenna.radiowaves.left.and.right"),
            .init(id: 95, name: "Musik", icon: "music.note"),
            .init(id: 82, name: "Andere Ideen", icon: "lightbulb.fill"),
        ]),
        .init(id: 3, name: "Haushalt", icon: "house.fill", subs: [
            .init(id: 4, name: "Küche", icon: "fork.knife"),
            .init(id: 5, name: "Bad", icon: "shower.fill"),
            .init(id: 29, name: "Büro", icon: "briefcase.fill"),
            .init(id: 7, name: "Wohnzimmer", icon: "sofa.fill"),
            .init(id: 6, name: "Schlafzimmer", icon: "bed.double.fill"),
            .init(id: 139, name: "Garage", icon: "car.side.fill"),
            .init(id: 53, name: "Garten & Draußen", icon: "leaf.fill"),
            .init(id: 57, name: "Haustiere", icon: "pawprint.fill"),
            .init(id: 44, name: "Deko", icon: "sparkle"),
        ]),
        .init(id: 30, name: "Spielzeug & Spiele", icon: "gamecontroller.fill", subs: [
            .init(id: 33, name: "Fidget & Rätsel", icon: "puzzlepiece.extension.fill"),
            .init(id: 31, name: "Brettspiele", icon: "dice.fill"),
            .init(id: 36, name: "Figuren & Statuen", icon: "figure.stand"),
            .init(id: 37, name: "Bauspielzeug", icon: "square.stack.3d.up.fill"),
            .init(id: 38, name: "Fahrzeuge", icon: "car.2.fill"),
            .init(id: 34, name: "Draußen spielen", icon: "sun.max.fill"),
            .init(id: 47, name: "Andere Spielsachen", icon: "teddybear.fill"),
        ]),
        .init(id: 13, name: "Kunst & Design", icon: "paintpalette.fill", subs: [
            .init(id: 16, name: "Logos & Schilder", icon: "textformat"),
            .init(id: 14, name: "Skulpturen", icon: "cube.fill"),
            .init(id: 15, name: "Wandbilder", icon: "photo.artframe"),
            .init(id: 41, name: "Andere Kunst", icon: "paintbrush.fill"),
        ]),
        .init(id: 17, name: "Mode", icon: "tshirt.fill", subs: [
            .init(id: 18, name: "Herren", icon: "figure.stand"),
            .init(id: 20, name: "Damen", icon: "figure.stand.dress"),
            .init(id: 42, name: "Accessoires", icon: "eyeglasses"),
        ]),
        .init(id: 76, name: "Cosplay", icon: "theatermasks.fill", subs: [
            .init(id: 78, name: "Masken", icon: "theatermasks.fill"),
            .init(id: 81, name: "Requisiten", icon: "shield.fill"),
            .init(id: 77, name: "Kostüme", icon: "person.fill"),
        ]),
        .init(id: 101, name: "Tabletop & Miniaturen", icon: "crown.fill", subs: [
            .init(id: 97, name: "Figuren & Monster", icon: "flame.fill"),
            .init(id: 103, name: "Gelände & Requisiten", icon: "mountain.2.fill"),
            .init(id: 104, name: "Spiel-Zubehör", icon: "dice.fill"),
            .init(id: 105, name: "Fahrzeuge & Maschinen", icon: "gearshape.2.fill"),
        ]),
        .init(id: 65, name: "Saisonal", icon: "calendar", subs: [
            .init(id: 70, name: "Weihnachten & Neujahr", icon: "snowflake"),
            .init(id: 69, name: "Herbst & Halloween", icon: "moon.stars.fill"),
            .init(id: 68, name: "Frühling & Ostern", icon: "camera.macro"),
            .init(id: 71, name: "Sommer", icon: "sun.max.fill"),
        ]),
        .init(id: 9, name: "Sport & Outdoor", icon: "figure.run", subs: [
            .init(id: 83, name: "Outdoor-Sport", icon: "bicycle"),
            .init(id: 84, name: "Indoor-Sport", icon: "dumbbell.fill"),
            .init(id: 74, name: "Wintersport", icon: "figure.skiing.downhill"),
        ]),
        .init(id: 90, name: "Lernen", icon: "graduationcap.fill", subs: [
            .init(id: 93, name: "Technik", icon: "gearshape.fill"),
            .init(id: 94, name: "Mathe", icon: "function"),
            .init(id: 91, name: "Physik & Astronomie", icon: "globe.europe.africa.fill"),
            .init(id: 92, name: "Chemie & Biologie", icon: "leaf.fill"),
        ]),
        .init(id: 87, name: "Gesundheit", icon: "cross.case.fill", subs: [
            .init(id: 88, name: "Hilfsmittel zu Hause", icon: "house.fill"),
        ]),
        .init(id: 58, name: "Welt & Scans", icon: "globe", subs: [
            .init(id: 61, name: "Tiere", icon: "pawprint.fill"),
            .init(id: 62, name: "Architektur", icon: "building.2.fill"),
            .init(id: 60, name: "Menschen", icon: "person.2.fill"),
            .init(id: 75, name: "Geschichte", icon: "building.columns.fill"),
        ]),
    ]

    static let materials: [(id: Int, name: String)] = [
        (1, "PLA"), (8, "PETG"), (4, "TPU (flexibel)"), (2, "ABS"), (3, "ASA"),
        (13, "Holz-Filament"), (11, "Carbon"), (12, "Metall-Filament"), (49, "LW-PLA"),
    ]

    static let sorts: [(key: String, name: String, icon: String)] = [
        ("best_match", "Beste Treffer", "text.magnifyingglass"),
        ("popular", "Beliebt", "flame.fill"),
        ("latest", "Neueste", "clock.fill"),
        ("rating", "Beste Bewertung", "star.fill"),
        ("makes_count", "Am häufigsten gedruckt", "printer.fill"),
    ]

    static let collections: [LibCollection] = [
        .init(name: "Kobra-Upgrades", icon: "bolt.fill", color: .orange, query: "kobra", category: 138, sort: "popular"),
        .init(name: "Print-in-Place", icon: "wand.and.stars", color: .purple, query: "print in place", sort: "makes_count"),
        .init(name: "Ohne Stützen", icon: "rectangle.portrait.and.arrow.forward", color: .teal, query: "no supports", sort: "makes_count"),
        .init(name: "Schnell gedruckt", icon: "hare.fill", color: .green, query: "quick print", sort: "popular"),
        .init(name: "Bewegliche Tiere", icon: "lizard.fill", color: .mint, query: "articulated", sort: "makes_count"),
        .init(name: "Fidget-Spielzeug", icon: "circle.hexagongrid.fill", color: .pink, query: "fidget", sort: "makes_count"),
        .init(name: "Gridfinity", icon: "square.grid.3x3.fill", color: .indigo, query: "gridfinity", sort: "popular"),
        .init(name: "Wand-Organisation", icon: "rectangle.grid.2x2.fill", color: .blue, query: "multiboard", sort: "popular"),
        .init(name: "Kabelmanagement", icon: "cable.connector", color: .cyan, query: "cable management", sort: "makes_count"),
        .init(name: "Halter & Ständer", icon: "iphone.gen3", color: .orange, query: "holder stand", sort: "makes_count"),
        .init(name: "Boxen mit Deckel", icon: "shippingbox.fill", color: .brown, query: "box with lid", sort: "makes_count"),
        .init(name: "Haken & Wandhalter", icon: "pin.fill", color: .gray, query: "wall hook", sort: "makes_count"),
        .init(name: "Ersatzteile & Reparatur", icon: "wrench.adjustable.fill", color: .red, query: "replacement part", sort: "popular"),
        .init(name: "Filament-Zubehör", icon: "circle.dotted", color: .teal, query: "spool holder", sort: "makes_count"),
        .init(name: "Kalibrierung & Tests", icon: "ruler.fill", color: .yellow, query: "calibration", category: 12, sort: "makes_count"),
        .init(name: "Werkstatt", icon: "hammer.fill", color: .orange, query: "workshop", category: 49, sort: "popular"),
        .init(name: "Küchenhelfer", icon: "fork.knife", color: .green, query: "", category: 4, sort: "makes_count"),
        .init(name: "Auto & Motorrad", icon: "car.fill", color: .blue, query: "", category: 89, sort: "popular"),
        .init(name: "Fahrrad & E-Bike", icon: "bicycle", color: .green, query: "bike", sort: "popular"),
        .init(name: "Raspberry Pi & Elektronik", icon: "cpu.fill", color: .red, query: "raspberry pi case", sort: "popular"),
        .init(name: "Gaming & Controller", icon: "gamecontroller.fill", color: .purple, query: "controller stand", sort: "popular"),
        .init(name: "Geschenkideen", icon: "gift.fill", color: .pink, query: "gift", sort: "popular"),
        .init(name: "Schlüsselanhänger", icon: "key.fill", color: .yellow, query: "keychain", sort: "makes_count"),
        .init(name: "Pflanzen & Vasen", icon: "leaf.fill", color: .green, query: "planter vase", sort: "popular"),
        .init(name: "Mehrfarbig drucken", icon: "paintpalette.fill", color: .pink, query: "multicolor", sort: "popular"),
        .init(name: "Weihnachten", icon: "snowflake", color: .red, query: "", category: 70, sort: "popular"),
    ]

    static let periods: [(days: Int, name: String)] = [
        (0, "Jederzeit"), (7, "Diese Woche"), (30, "Dieser Monat"), (365, "Dieses Jahr"),
    ]

    static let ideas = ["Schlüsselanhänger", "Handyhalter", "Kabelhalter", "Fidget", "Drache beweglich",
                        "Werkzeughalter", "Filament Clip", "Untersetzer", "Vase", "Organizer", "Haken", "Box mit Deckel"]
}

struct LibraryView: View {
    @EnvironmentObject private var router: AppRouter
    @State private var query = ""
    @State private var submitted = ""
    @State private var source = "printables"
    @State private var category: LibCategory?
    @State private var materials: Set<Int> = []
    @State private var sort = "best_match"
    @State private var proven = false
    @State private var days = 0
    @State private var freeOnly = true
    @State private var collection: LibCollection?
    @State private var items: [LibraryItem] = []
    @State private var loading = false
    @State private var loadingMore = false
    @State private var endReached = false
    @State private var error: String?
    @State private var translated: String?
    @State private var showImporter = false
    @State private var showCategories = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private let pageSize = 30

    private var filterSignature: String {
        "\(submitted)|\(source)|\(category?.id ?? 0)|\(materials.sorted())|\(sort)|\(proven)|\(days)|\(freeOnly)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    categoryStrip
                    filterBar
                    activeFilters

                    if loading && items.isEmpty {
                        ProgressView().frame(maxWidth: .infinity).padding(40)
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm).card()
                    }
                    if let translated, !submitted.isEmpty, translated.lowercased() != submitted.lowercased() {
                        Label("Gesucht als „\(translated)“", systemImage: "character.book.closed.fill")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if submitted.isEmpty && category == nil && collection == nil {
                        HStack {
                            Text("Anwendungszwecke").font(.headline)
                            Spacer()
                            Text("\(LibCatalog.collections.count) Sammlungen").font(.caption).foregroundStyle(.secondary)
                        }
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(LibCatalog.collections) { c in
                                Button { apply(c) } label: { CollectionCard(c: c) }.buttonStyle(.plain)
                            }
                        }
                        Text("Schnell suchen").font(.headline).padding(.top, 4)
                        FlowChips(words: LibCatalog.ideas) { word in
                            query = word
                            submitted = word
                        }
                        Text(sort == "best_match" || sort == "popular" ? "Beliebt gerade" : "Ergebnisse").font(.headline).padding(.top, 4)
                    } else if let c = collection {
                        HStack(spacing: 10) {
                            Image(systemName: c.icon).foregroundStyle(c.color)
                            Text(c.name).font(.title3.bold())
                        }
                    }
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items, id: \.self) { item in
                            NavigationLink(value: item) { ModelCard(item: item) }
                                .buttonStyle(.plain)
                                .onAppear {
                                    if item == items.last { Task { await loadMore() } }
                                }
                        }
                    }
                    if loadingMore { ProgressView().frame(maxWidth: .infinity).padding() }
                    if !loading && items.isEmpty && error == nil {
                        Text("Nichts gefunden – andere Filter oder Suchbegriffe probieren.")
                            .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(30)
                    }
                }
                .padding()
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Bibliothek")
            .searchable(text: $query, prompt: "Suchen – auch auf Deutsch")
            .onSubmit(of: .search) { collection = nil; submitted = query.trimmingCharacters(in: .whitespaces) }
            .onChange(of: query) { _, new in if new.isEmpty && !submitted.isEmpty { submitted = "" } }
            .task(id: filterSignature) { await search() }
            .refreshable { await search() }
            .navigationDestination(for: LibraryItem.self) { ModelDetailView(item: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showImporter = true } label: { Image(systemName: "square.and.arrow.down") }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: modelTypes) { result in
                if case .success(let url) = result, let f = readFile(at: url) {
                    router.tab = Tab.slicer
                    Task { await router.plate.importFile(f) }
                }
            }
            .sheet(isPresented: $showCategories) {
                CategoryPicker(selected: $category)
            }
        }
    }

    // MARK: Kategorien-Leiste

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                catTile(nil, "Alles", "square.grid.2x2.fill")
                ForEach(LibCatalog.featured) { c in catTile(c, c.name, c.icon) }
                Button { showCategories = true } label: {
                    tileLabel("Alle Kategorien", "list.bullet", active: false)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)
        }
    }

    private func catTile(_ c: LibCategory?, _ name: String, _ icon: String) -> some View {
        Button {
            withAnimation(.snappy) { category = c; if collection != nil { collection = nil; query = ""; submitted = "" } }
        } label: {
            tileLabel(name, icon, active: category?.id == c?.id)
        }
        .buttonStyle(.plain)
    }

    private func tileLabel(_ name: String, _ icon: String, active: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 50, height: 50)
                .background(active ? Theme.accent : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .foregroundStyle(active ? Color.black : Theme.accent)
            Text(name).font(.caption2).lineLimit(2).multilineTextAlignment(.center)
                .frame(width: 72)
                .foregroundStyle(active ? .white : .secondary)
        }
    }

    // MARK: Filter

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Sortierung", selection: $sort) {
                        ForEach(LibCatalog.sorts, id: \.key) { s in Label(s.name, systemImage: s.icon).tag(s.key) }
                    }
                } label: {
                    pill(LibCatalog.sorts.first { $0.key == sort }?.name ?? "Sortierung", "arrow.up.arrow.down", active: sort != "best_match")
                }
                Menu {
                    ForEach(LibCatalog.materials, id: \.id) { m in
                        Button {
                            if materials.contains(m.id) { materials.remove(m.id) } else { materials.insert(m.id) }
                        } label: {
                            if materials.contains(m.id) { Label(m.name, systemImage: "checkmark") } else { Text(m.name) }
                        }
                    }
                    if !materials.isEmpty {
                        Divider()
                        Button("Alle Materialien", role: .destructive) { materials.removeAll() }
                    }
                } label: {
                    pill(materials.isEmpty ? "Filament" : materialText, "circle.hexagongrid.fill", active: !materials.isEmpty)
                }
                Menu {
                    Picker("Zeitraum", selection: $days) {
                        ForEach(LibCatalog.periods, id: \.days) { p in Text(p.name).tag(p.days) }
                    }
                } label: {
                    pill(LibCatalog.periods.first { $0.days == days }?.name ?? "Zeitraum", "calendar", active: days != 0)
                }
                Button { proven.toggle() } label: {
                    pill("Bewährt", "checkmark.seal.fill", active: proven)
                }
                .buttonStyle(.plain)
                Button { freeOnly.toggle() } label: {
                    pill(freeOnly ? "Nur kostenlos" : "Auch Premium", "eurosign.circle", active: !freeOnly)
                }
                .buttonStyle(.plain)
                Menu {
                    Picker("Quelle", selection: $source) {
                        Text("Printables").tag("printables")
                        Text("Thingiverse").tag("thingiverse")
                    }
                } label: {
                    pill(source == "printables" ? "Printables" : "Thingiverse", "globe", active: source != "printables")
                }
            }
        }
    }

    private var materialText: String {
        LibCatalog.materials.filter { materials.contains($0.id) }.map { $0.name.components(separatedBy: " ").first ?? $0.name }.joined(separator: ", ")
    }

    private func pill(_ text: String, _ icon: String, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption)
            Text(text).font(.footnote.weight(.semibold)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).opacity(0.6)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(active ? Theme.accent.opacity(0.2) : Color.white.opacity(0.07), in: Capsule())
        .overlay(Capsule().stroke(active ? Theme.accent : Color.clear))
        .foregroundStyle(active ? Theme.accent : .white)
    }

    @ViewBuilder
    private var activeFilters: some View {
        if category != nil || !materials.isEmpty || proven || !submitted.isEmpty || days != 0 || collection != nil {
            HStack(spacing: 6) {
                if let c = collection {
                    removable(c.name) { collection = nil; category = nil; query = ""; submitted = ""; sort = "best_match" }
                } else {
                    if let c = category { removable(c.name) { category = nil } }
                    if !submitted.isEmpty { removable("„\(submitted)“") { query = ""; submitted = "" } }
                }
                Spacer()
                Button("Zurücksetzen") {
                    category = nil; materials.removeAll(); proven = false; sort = "best_match"; query = ""; submitted = ""
                    days = 0; freeOnly = true; collection = nil
                }
                .font(.caption.bold())
            }
        }
    }

    private func removable(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(text).lineLimit(1)
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
            }
            .font(.caption)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Theme.accent.opacity(0.15), in: Capsule())
            .foregroundStyle(Theme.accent)
        }
        .buttonStyle(.plain)
    }

    private func apply(_ c: LibCollection) {
        withAnimation(.snappy) {
            collection = c
            category = c.category.flatMap { id in
                LibCatalog.groups.flatMap { [$0.asCategory] + $0.subs }.first { $0.id == id }
            }
            sort = c.sort
            query = ""
            submitted = c.query
        }
    }

    // MARK: Laden

    private func queryItems(offset: Int) -> [URLQueryItem] {
        var q = [URLQueryItem(name: "q", value: submitted), URLQueryItem(name: "source", value: source),
                 URLQueryItem(name: "sort", value: sort), URLQueryItem(name: "limit", value: String(pageSize)),
                 URLQueryItem(name: "offset", value: String(offset))]
        if let c = category { q.append(URLQueryItem(name: "category", value: String(c.id))) }
        if !materials.isEmpty { q.append(URLQueryItem(name: "materials", value: materials.sorted().map(String.init).joined(separator: ","))) }
        if proven { q.append(URLQueryItem(name: "proven", value: "true")) }
        if days > 0 { q.append(URLQueryItem(name: "days", value: String(days))) }
        q.append(URLQueryItem(name: "free", value: freeOnly ? "true" : "false"))
        return q
    }

    private func search() async {
        guard API.isConfigured else { return }
        loading = true
        error = nil
        endReached = false
        defer { loading = false }
        do {
            let res = try await API.get(SearchResult.self, "/api/library/search", query: queryItems(offset: 0))
            items = res.items
            translated = res.query
            endReached = res.items.count < pageSize
        } catch is CancellationError {
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !loading, !loadingMore, !endReached, !items.isEmpty else { return }
        loadingMore = true
        defer { loadingMore = false }
        if let res = try? await API.get(SearchResult.self, "/api/library/search", query: queryItems(offset: items.count)) {
            let known = Set(items.map { $0.source + $0.id })
            items += res.items.filter { !known.contains($0.source + $0.id) }
            endReached = res.items.count < pageSize
        }
    }
}

struct CollectionCard: View {
    let c: LibCollection

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: c.icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(c.color)
                .frame(width: 38, height: 38)
                .background(c.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text(c.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(c.color.opacity(0.25)))
    }
}

struct CategoryPicker: View {
    @Binding var selected: LibCategory?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(LibCatalog.groups) { g in
                    Section {
                        row(g.asCategory, bold: true, label: "Alles aus „\(g.name)“")
                        ForEach(g.subs) { c in row(c, bold: false, label: c.name) }
                    } header: {
                        Label(g.name, systemImage: g.icon)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Kategorien")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } } }
        }
    }

    private func row(_ c: LibCategory, bold: Bool, label: String) -> some View {
        Button {
            selected = c
            dismiss()
        } label: {
            HStack {
                Image(systemName: c.icon).foregroundStyle(Theme.accent).frame(width: 26)
                Text(label).foregroundStyle(.white).fontWeight(bold ? .semibold : .regular)
                Spacer()
                if selected?.id == c.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
        .listRowBackground(Theme.card)
    }
}

struct ModelCard: View {
    let item: LibraryItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .frame(height: 130)
                .frame(maxWidth: .infinity)
                .overlay {
                    AsyncImage(url: URL(string: item.image ?? "")) { phase in
                        if let img = phase.image {
                            img.resizable().scaledToFill()
                        } else {
                            Rectangle().fill(Color.white.opacity(0.05))
                                .overlay(Image(systemName: "cube").foregroundStyle(.secondary))
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(item.name).font(.subheadline.bold()).lineLimit(2, reservesSpace: true)
            HStack {
                Text(item.author ?? "").lineLimit(1)
                Spacer()
                if let likes = item.likes { Label("\(likes)", systemImage: "heart.fill").labelStyle(.titleAndIcon) }
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct FlowChips: View {
    let words: [String]
    let action: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(words, id: \.self) { w in
                Button(w) { action(w) }
                    .font(.footnote)
                    .buttonStyle(.bordered)
                    .tint(Theme.accent)
            }
        }
    }
}

struct ModelDetailView: View {
    let item: LibraryItem
    @EnvironmentObject private var router: AppRouter
    @State private var detail: ModelDetail?
    @State private var error: String?
    @State private var fetching: String?
    @State private var webDownload: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                let images = detail?.images ?? [item.image].compactMap { $0 }
                TabView {
                    ForEach(images, id: \.self) { u in
                        AsyncImage(url: URL(string: u)) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
                    }
                }
                .tabViewStyle(.page)
                .frame(height: 280)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(detail?.name ?? item.name).font(.title3.bold())
                    Text("von \(detail?.author ?? item.author ?? "?")").foregroundStyle(.secondary)
                    if let lic = detail?.license { Text("Lizenz: \(lic)").font(.caption).foregroundStyle(.secondary) }
                }

                if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm).card() }

                if let files = detail?.files {
                    Text("Dateien").font(.headline)
                    if files.isEmpty {
                        Text("Keine druckbaren Dateien gefunden.").foregroundStyle(.secondary)
                    }
                    ForEach(files) { f in
                        HStack {
                            Image(systemName: "cube.transparent").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading) {
                                Text(f.name).lineLimit(2)
                                if let s = f.size, s > 0 {
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(s), countStyle: .file))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button {
                                Task { await addToPlate(f) }
                            } label: {
                                if fetching == f.id { ProgressView() } else { Label("Auf Platte", systemImage: "plus") }
                            }
                            .buttonStyle(.borderedProminent).tint(Theme.accent)
                            .disabled(fetching != nil)
                        }
                        .card()
                    }
                } else if error == nil {
                    ProgressView().frame(maxWidth: .infinity)
                }

                if let d = detail?.description, !d.isEmpty {
                    Text(d).font(.footnote).foregroundStyle(.secondary)
                }
                if let link = detail?.url, let u = URL(string: link) {
                    Link("Auf der Webseite öffnen", destination: u)
                }
            }
            .padding()
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $webDownload) { url in
            WebDownloadSheet(url: url, title: detail?.name ?? item.name)
        }
    }

    private func addToPlate(_ f: ModelFile) async {
        // Printables erlaubt Downloads nur nach eigener Bestätigung im Browser → Seite in der App öffnen
        if item.source == "printables" {
            let base = detail?.url ?? "https://www.printables.com/model/\(item.id)"
            webDownload = URL(string: base.hasSuffix("/files") ? base : base + "/files")
            return
        }
        fetching = f.id
        defer { fetching = nil }
        do {
            let ref = try await API.postJSON(FileRef.self, "/api/library/fetch",
                                             ["source": item.source, "model_id": item.id, "file_id": f.id, "file_name": f.name],
                                             timeout: 180)
            router.tab = Tab.slicer
            await router.plate.add(ref: ref.ref, name: f.name)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func load() async {
        do {
            detail = try await API.get(ModelDetail.self, "/api/library/model/\(item.source)/\(item.id)")
        } catch {
            self.error = error.localizedDescription
        }
    }
}
