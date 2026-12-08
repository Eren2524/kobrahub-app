import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var router: AppRouter
    @State private var query = ""
    @State private var source = "printables"
    @State private var items: [LibraryItem] = []
    @State private var loading = false
    @State private var error: String?
    @State private var showImporter = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private let ideas = ["Kobra 4 Upgrade", "Kabelhalter", "Handyhalter", "Fidget", "Schlüsselanhänger", "Werkzeughalter", "Filament Clip", "Organizer"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Quelle", selection: $source) {
                        Text("Printables").tag("printables")
                        Text("Thingiverse").tag("thingiverse")
                    }
                    .pickerStyle(.segmented)

                    if items.isEmpty && !loading {
                        Text("Ideen").font(.headline)
                        FlowChips(words: ideas) { word in
                            query = word
                            Task { await search() }
                        }
                    }
                    if loading { ProgressView().frame(maxWidth: .infinity).padding() }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm).card()
                    }
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items, id: \.self) { item in
                            NavigationLink(value: item) { ModelCard(item: item) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .padding()
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Bibliothek")
            .searchable(text: $query, prompt: "Modelle suchen")
            .onSubmit(of: .search) { Task { await search() } }
            .onChange(of: source) { _, _ in
                if !query.isEmpty { Task { await search() } }
            }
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
        }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            items = try await API.get(SearchResult.self, "/api/library/search",
                                      query: [URLQueryItem(name: "q", value: q), URLQueryItem(name: "source", value: source)]).items
            if items.isEmpty { error = "Nichts gefunden – versuch einen anderen Begriff (auch auf Englisch)." }
        } catch {
            self.error = error.localizedDescription
        }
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
    }

    private func addToPlate(_ f: ModelFile) async {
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
