import SwiftUI

struct LibraryView: View {
    @State private var query = ""
    @State private var source = "printables"
    @State private var items: [LibraryItem] = []
    @State private var loading = false
    @State private var error: String?
    @State private var showImporter = false
    @State private var imported: IncomingFile?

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
                if case .success(let url) = result { imported = readFile(at: url) }
            }
            .sheet(item: $imported) { file in
                SliceView(target: .upload(file))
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
            AsyncImage(url: URL(string: item.image ?? "")) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFill()
                } else {
                    Rectangle().fill(Color.white.opacity(0.05))
                        .overlay(Image(systemName: "cube").foregroundStyle(.secondary))
                }
            }
            .frame(height: 130)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(item.name).font(.subheadline.bold()).lineLimit(2)
            HStack {
                Text(item.author ?? "").lineLimit(1)
                Spacer()
                if let likes = item.likes { Label("\(likes)", systemImage: "heart.fill").labelStyle(.titleAndIcon) }
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
    @State private var detail: ModelDetail?
    @State private var error: String?
    @State private var sliceFile: ModelFile?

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
                            Button("Slicen") { sliceFile = f }
                                .buttonStyle(.borderedProminent).tint(Theme.accent)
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
        .sheet(item: $sliceFile) { f in
            SliceView(target: .library(source: item.source, modelID: item.id, file: f, title: detail?.name ?? item.name))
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
