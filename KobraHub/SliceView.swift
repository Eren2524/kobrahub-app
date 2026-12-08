import SwiftUI

enum SliceTarget {
    case library(source: String, modelID: String, file: ModelFile, title: String)
    case upload(IncomingFile)

    var title: String {
        switch self {
        case .library(_, _, let file, _): return file.name
        case .upload(let f): return f.name
        }
    }
}

struct SliceView: View {
    let target: SliceTarget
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
                Section {
                    Label(target.title, systemImage: "cube.transparent").lineLimit(2)
                }
                if job == nil {
                    settings
                }
                if let job { result(job) }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Slicen & Drucken")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
            }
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
                VStack(alignment: .leading) {
                    Text("Größe: \(Int(options.scalePercent)) %")
                    Slider(value: $options.scalePercent, in: 25...300, step: 5).tint(Theme.accent)
                }
                Toggle("Stützen (Baum)", isOn: $options.supports)
                Toggle("Brim (bessere Haftung)", isOn: $options.brim)
                Toggle("Automatisch ausrichten", isOn: $options.orient)
            }
            Section {
                Button {
                    Task { await slice() }
                } label: {
                    HStack {
                        Spacer()
                        if working { ProgressView() } else { Label("Jetzt slicen", systemImage: "scissors") }
                        Spacer()
                    }
                }
                .disabled(working)
            } footer: {
                Text("Gesliced wird auf deinem Claude-PC mit dem Kobra-4-Profil. Gedruckt wird erst, wenn du es bestätigst.")
            }
        }
    }

    @ViewBuilder
    private func result(_ job: SliceJob) -> some View {
        Section("Ergebnis") {
            HStack {
                Text("Status")
                Spacer()
                if job.state == "slicing" || job.state == "queued" { ProgressView().padding(.trailing, 6) }
                Text(printed ? "Druck gestartet" : job.stateText).foregroundStyle(.secondary)
            }
            if job.state == "done" {
                LabeledContent("Druckzeit", value: job.time_text ?? fmtDuration(job.time_s))
                if let g = job.grams { LabeledContent("Filament", value: String(format: "%.1f g", g)) }
                if let mm = job.filament_mm { LabeledContent("Länge", value: String(format: "%.2f m", mm / 1000)) }
            }
            if let e = job.error { Text(e).font(.footnote).foregroundStyle(Theme.warm) }
        }
        if job.state == "done" && !printed {
            Section {
                Button {
                    askPrint = true
                } label: {
                    HStack { Spacer(); Label("Auf dem Kobra 4 drucken", systemImage: "printer.fill").bold(); Spacer() }
                }
                .disabled(working)
            }
        }
        if job.state == "error" || job.state == "done" {
            Section {
                Button("Andere Einstellungen") { self.job = nil; error = nil; printed = false }
            }
        }
    }

    private func slice() async {
        working = true
        error = nil
        defer { working = false }
        do {
            var form = API.sliceForm(options)
            let started: SliceJob
            switch target {
            case .library(let source, let modelID, let file, let title):
                form.field("source", source)
                form.field("model_id", modelID)
                form.field("file_id", file.id)
                form.field("file_name", file.name)
                form.field("title", title)
                started = try await API.post(SliceJob.self, "/api/slice/library", form: form, timeout: 120)
            case .upload(let f):
                form.file("file", filename: f.name, f.data)
                started = try await API.post(SliceJob.self, "/api/slice/upload", form: form, timeout: 180)
            }
            job = started
            try await poll(started.id)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func poll(_ id: String) async throws {
        for _ in 0..<600 {
            try await Task.sleep(nanoseconds: 1_500_000_000)
            let j = try await API.get(SliceJob.self, "/api/jobs/\(id)")
            job = j
            if j.state == "done" || j.state == "error" { return }
        }
    }

    private func startPrint() async {
        guard let id = job?.id else { return }
        working = true
        defer { working = false }
        do {
            let _: OKResponse = try await API.post(OKResponse.self, "/api/jobs/\(id)/print", timeout: 300)
            printed = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
