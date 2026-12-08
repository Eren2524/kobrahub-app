import SwiftUI

struct JobsView: View {
    @State private var jobs: [SliceJob] = []
    @State private var error: String?
    @State private var confirmJob: SliceJob?
    @State private var info: String?

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm)
                }
                if let info {
                    Label(info, systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                }
                if jobs.isEmpty && error == nil {
                    Text("Noch nichts gesliced. Such dir in der Bibliothek ein Modell aus oder öffne eine STL-Datei mit KobraHub.")
                        .foregroundStyle(.secondary)
                }
                ForEach(jobs) { job in
                    HStack(spacing: 12) {
                        Image(systemName: icon(job))
                            .foregroundStyle(job.state == "error" ? Theme.warm : Theme.accent)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(job.title ?? job.model ?? job.id).lineLimit(1)
                            Text(subtitle(job)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer()
                        if job.state == "done" {
                            Button { confirmJob = job } label: { Image(systemName: "printer.fill") }
                                .buttonStyle(.bordered).tint(Theme.accent)
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Aufträge")
            .refreshable { await load() }
            .task { await load() }
            .confirmationDialog("Druck starten?", isPresented: Binding(get: { confirmJob != nil }, set: { if !$0 { confirmJob = nil } }),
                                titleVisibility: .visible, presenting: confirmJob) { job in
                Button("Ja, Bett ist leer & Filament drin") { Task { await startPrint(job) } }
            } message: { job in
                Text("„\(job.title ?? "Modell")“ jetzt drucken? Druckbett leer und richtiges Filament eingelegt?")
            }
        }
    }

    private func icon(_ j: SliceJob) -> String {
        switch j.state {
        case "done": return j.printed_at != nil ? "checkmark.seal.fill" : "doc.badge.gearshape.fill"
        case "error": return "exclamationmark.triangle.fill"
        default: return "hourglass"
        }
    }

    private func subtitle(_ j: SliceJob) -> String {
        var parts = [j.stateText]
        if let t = j.time_text { parts.append(t) }
        if let g = j.grams { parts.append(String(format: "%.0f g", g)) }
        if let c = j.created {
            parts.append(Date(timeIntervalSince1970: c).formatted(date: .abbreviated, time: .shortened))
        }
        if let e = j.error { parts = ["Fehler: \(e)"] }
        return parts.joined(separator: " · ")
    }

    private func load() async {
        do {
            jobs = try await API.get(JobList.self, "/api/jobs").items
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func startPrint(_ job: SliceJob) async {
        do {
            let _: OKResponse = try await API.post(OKResponse.self, "/api/jobs/\(job.id)/print", timeout: 300)
            info = "Druck gestartet – schau im Drucker-Tab zu."
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
