import SwiftUI

struct SlicerView: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject var plate: PlateStore
    @State private var showMyFiles = false
    @State private var showImporter = false
    @State private var sliceSheet = false
    @State private var snapshot: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    PlateSceneView(store: plate)
                        .ignoresSafeArea(edges: .horizontal)
                    overlayInfo
                }
                .frame(maxHeight: .infinity)

                bottomPanel
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Slicer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { plate.arrange() } label: { Label("Automatisch anordnen", systemImage: "square.grid.3x3.fill") }
                            .disabled(plate.items.isEmpty)
                        Button(role: .destructive) { plate.clear() } label: { Label("Platte leeren", systemImage: "trash") }
                            .disabled(plate.items.isEmpty)
                    } label: { Image(systemName: "ellipsis.circle") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showMyFiles = true } label: { Label("Meine Dateien", systemImage: "folder.fill") }
                        Button { showImporter = true } label: { Label("Aus der Dateien-App", systemImage: "doc.badge.plus") }
                        Button { router.tab = Tab.library } label: { Label("Aus der Bibliothek", systemImage: "square.grid.2x2.fill") }
                    } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                }
            }
            .sheet(isPresented: $showMyFiles) { MyFilesView(plate: plate) }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: modelTypes, allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                let files = urls.compactMap { readFile(at: $0) }
                Task { for f in files { await plate.importFile(f) } }
            }
            .sheet(isPresented: $sliceSheet) {
                PlateSliceSheet(plate: plate, preview: snapshot)
            }
        }
    }

    @ViewBuilder
    private var overlayInfo: some View {
        VStack(spacing: 8) {
            if let name = plate.loading {
                HStack(spacing: 8) {
                    ProgressView().tint(.white)
                    Text("Lade „\(name)“ …").font(.footnote).lineLimit(1)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
            }
            if let e = plate.error {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.warm)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .onTapGesture { plate.error = nil }
            }
            if plate.items.isEmpty && plate.loading == nil {
                VStack(spacing: 10) {
                    Image(systemName: "cube.transparent").font(.system(size: 38)).foregroundStyle(Theme.accent)
                    Text("Platte ist leer").font(.headline)
                    Text("Tippe oben rechts auf  +  und leg ein Modell drauf –\naus deinen Dateien, der Dateien-App oder der Bibliothek.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button { showMyFiles = true } label: { Label("Meine Dateien", systemImage: "folder.fill") }
                        .buttonStyle(.borderedProminent).tint(Theme.accent)
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.top, 60)
            } else if plate.anyOutOfBed {
                Label("Ein Teil ragt über die Platte", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.bold()).foregroundStyle(.red)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .padding(.top, 10)
    }

    private var bottomPanel: some View {
        VStack(spacing: 12) {
            if let i = plate.selectedIndex {
                let item = plate.items[i]
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.subheadline.bold()).lineLimit(1)
                        Text(String(format: "%.0f × %.0f × %.0f mm", item.footprint.x, item.footprint.y, item.height))
                            .font(.caption.monospacedDigit()).foregroundStyle(item.outOfBed ? .red : .secondary)
                    }
                    Spacer()
                    Button { plate.selected = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                }
                HStack(spacing: 10) {
                    tool("rotate.left", "-15°") { plate.rotateSelected(by: -15) }
                    tool("rotate.right", "+15°") { plate.rotateSelected(by: 15) }
                    tool("arrow.triangle.2.circlepath", "90°") { plate.rotateSelected(by: 90) }
                    tool("scope", "Mitte") { plate.centerSelected() }
                    tool("plus.square.on.square", "Kopie") { plate.duplicateSelected() }
                    tool("trash", "Weg", tint: .red) { plate.removeSelected() }
                }
                HStack {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").foregroundStyle(.secondary)
                    Slider(value: Binding(get: { Double(item.scale * 100) }, set: { plate.setScale(Float($0) / 100) }),
                           in: 10...300, step: 5)
                        .tint(Theme.accent)
                    Text("\(Int(item.scale * 100)) %").font(.callout.monospacedDigit().bold()).frame(width: 58, alignment: .trailing)
                }
            } else if !plate.items.isEmpty {
                HStack {
                    Image(systemName: "hand.tap.fill").foregroundStyle(Theme.accent)
                    Text("Modell antippen zum Bearbeiten · ziehen zum Verschieben · mit zwei Fingern drehen/zoomen")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }
            }
            Button {
                plate.selected = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    snapshot = plate.snapshotProvider?()
                    sliceSheet = true
                }
            } label: {
                HStack {
                    Image(systemName: "scissors")
                    Text(plate.items.count > 1 ? "\(plate.items.count) Teile slicen" : "Slicen")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(plate.items.isEmpty || plate.anyOutOfBed || plate.loading != nil)
        }
        .padding(16)
        .background(Color(red: 0.08, green: 0.09, blue: 0.12))
    }

    private func tool(_ icon: String, _ label: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(label).font(.caption2)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Meine Dateien

struct MyFilesView: View {
    @ObservedObject var plate: PlateStore
    @Environment(\.dismiss) private var dismiss
    @State private var files: [MyFile] = []
    @State private var error: String?
    @State private var loaded = false
    @State private var search = ""

    private var filtered: [MyFile] {
        search.isEmpty ? files : files.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm) }
                if loaded && files.isEmpty && error == nil {
                    Text("Noch keine Modelle. Alles, was Claude dir baut oder du in „Downloads“ bzw. „C:\\KobraHub\\meine_modelle“ legst, erscheint hier.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(filtered) { f in
                    Button {
                        dismiss()
                        Task { await plate.add(ref: f.ref, name: f.name) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: f.name.lowercased().hasSuffix(".3mf") ? "square.stack.3d.up.fill" : "cube.fill")
                                .font(.title3).foregroundStyle(Theme.accent).frame(width: 30)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(f.name).lineLimit(2).foregroundStyle(.white)
                                Text("\(f.folder) · \(Date(timeIntervalSince1970: f.modified).formatted(date: .abbreviated, time: .shortened)) · \(ByteCountFormatter.string(fromByteCount: Int64(f.size), countStyle: .file))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .searchable(text: $search, prompt: "Datei suchen")
            .navigationTitle("Meine Dateien")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } } }
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            files = try await API.get(MyFileList.self, "/api/myfiles").items
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loaded = true
    }
}

// MARK: - Slicen & Drucken

struct PlateSliceSheet: View {
    @ObservedObject var plate: PlateStore
    let preview: UIImage?
    @Environment(\.dismiss) private var dismiss
    @State private var options = SliceOptions()
    @State private var job: SliceJob?
    @State private var working = false
    @State private var error: String?
    @State private var askPrint = false
    @State private var printed = false

    var body: some View {
        NavigationStack {
            Form {
                if let preview {
                    Section {
                        Image(uiImage: preview).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .listRowInsets(EdgeInsets())
                    }
                }
                if job == nil { settings }
                if let job { result(job) }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(job == nil ? "Slicen" : "Ergebnis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
            .confirmationDialog("Druck starten?", isPresented: $askPrint, titleVisibility: .visible) {
                Button("Ja, Bett ist leer & Filament drin") { Task { await startPrint() } }
            } message: {
                Text("Ist das Druckbett leer und sauber und das richtige Filament eingelegt?")
            }
        }
    }

    private var settings: some View {
        Group {
            Section("Qualität") {
                Picker("Qualität", selection: $options.quality) {
                    Text("Fein 0,12").tag("fein")
                    Text("Standard 0,20").tag("standard")
                    Text("Schnell 0,28").tag("schnell")
                }
                .pickerStyle(.segmented)
            }
            Section("Einstellungen") {
                VStack(alignment: .leading) {
                    Text("Füllung: \(Int(options.infill)) %")
                    Slider(value: $options.infill, in: 0...100, step: 5).tint(Theme.accent)
                }
                Toggle("Stützen (Baum)", isOn: $options.supports)
                Toggle("Brim (bessere Haftung)", isOn: $options.brim)
                Toggle("Vom Slicer neu anordnen lassen", isOn: $options.arrange)
            }
            Section {
                Button { Task { await slice() } } label: {
                    HStack { Spacer(); if working { ProgressView() } else { Label("Jetzt slicen", systemImage: "scissors").bold() }; Spacer() }
                }
                .disabled(working)
            } footer: {
                Text("\(plate.items.count) Teil(e) · gesliced wird auf deinem Claude-PC mit dem Kobra-4-Profil. Gedruckt wird erst nach deiner Bestätigung.")
            }
        }
    }

    @ViewBuilder
    private func result(_ job: SliceJob) -> some View {
        Section {
            HStack {
                Text("Status")
                Spacer()
                if job.state == "slicing" || job.state == "queued" { ProgressView().padding(.trailing, 6) }
                Text(printed ? "Druck gestartet 🎉" : job.stateText).foregroundStyle(.secondary)
            }
            if job.state == "done" {
                LabeledContent("Druckzeit", value: job.time_text ?? fmtDuration(job.time_s))
                if let g = job.grams { LabeledContent("Filament", value: String(format: "%.1f g", g)) }
                if let mm = job.filament_mm { LabeledContent("Länge", value: String(format: "%.2f m", mm / 1000)) }
                if let g = job.grams { LabeledContent("Kosten (≈ 20 €/kg)", value: String(format: "%.2f €", g * 0.02)) }
            }
            if let e = job.error { Text(e).font(.footnote).foregroundStyle(Theme.warm) }
        }
        if job.state == "done" && !printed {
            Section {
                Button { askPrint = true } label: {
                    HStack { Spacer(); Label("Auf dem Kobra 4 drucken", systemImage: "printer.fill").bold(); Spacer() }
                }
                .disabled(working)
            }
        }
        if job.state == "error" || (job.state == "done" && !printed) {
            Section { Button("Andere Einstellungen") { self.job = nil; error = nil } }
        }
    }

    private func slice() async {
        working = true
        error = nil
        defer { working = false }
        do {
            let started = try await API.postJSON(SliceJob.self, "/api/slice/plate", plate.plateJSON(options: options), timeout: 120)
            job = started
            for _ in 0..<600 {
                try await Task.sleep(nanoseconds: 1_500_000_000)
                let j = try await API.get(SliceJob.self, "/api/jobs/\(started.id)")
                job = j
                if j.state == "done" || j.state == "error" { break }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func startPrint() async {
        guard let id = job?.id else { return }
        working = true
        defer { working = false }
        do {
            _ = try await API.post(OKResponse.self, "/api/jobs/\(id)/print", timeout: 300)
            printed = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
