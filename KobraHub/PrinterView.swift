import SwiftUI

struct PrinterView: View {
    @State private var status: PrinterStatus?
    @State private var camera: UIImage?
    @State private var error: String?
    @State private var busy = false
    @State private var askCancel = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !API.isConfigured {
                        Label("Trag zuerst in den Einstellungen die Adresse vom Claude-PC und den Schlüssel ein.", systemImage: "gearshape")
                            .card()
                    }
                    cameraCard
                    statusCard
                    if let s = status, s.isActive { controls(s) }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warm)
                            .card()
                    }
                }
                .padding()
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Kobra 4")
            .refreshable { await refresh() }
            .task { await loop() }
            .confirmationDialog("Druck wirklich abbrechen?", isPresented: $askCancel, titleVisibility: .visible) {
                Button("Druck abbrechen", role: .destructive) { Task { await act("cancel") } }
            }
        }
    }

    private var cameraCard: some View {
        ZStack {
            if let camera {
                Image(uiImage: camera).resizable().scaledToFit()
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "video.slash").font(.largeTitle)
                    Text("Keine Kamera").font(.footnote)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle().fill(status?.isActive == true ? Theme.accent : Color.gray).frame(width: 10, height: 10)
                Text(status?.stateText ?? "Verbinde…").font(.headline)
                Spacer()
                if let p = status?.progress, status?.isActive == true {
                    Text("\(Int(p * 100)) %").font(.title2.bold()).foregroundStyle(Theme.accent)
                }
            }
            if let s = status, s.isActive {
                Text(s.filename ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                ProgressView(value: s.progress).tint(Theme.accent)
                HStack {
                    stat("Gedruckt", fmtDuration(s.printed_s))
                    Spacer()
                    stat("Restzeit", fmtDuration(s.left_s))
                }
            }
            HStack {
                stat("Düse", fmtTemp(status?.nozzle, status?.nozzle_target))
                Spacer()
                stat("Bett", fmtTemp(status?.bed, status?.bed_target))
            }
        }
        .card()
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.monospacedDigit().bold())
        }
    }

    private func controls(_ s: PrinterStatus) -> some View {
        HStack(spacing: 12) {
            if s.state == "paused" {
                Button { Task { await act("resume") } } label: {
                    Label("Weiter", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
            } else {
                Button { Task { await act("pause") } } label: {
                    Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            Button(role: .destructive) { askCancel = true } label: {
                Label("Abbrechen", systemImage: "xmark").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
        .disabled(busy)
    }

    private func loop() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(nanoseconds: 2_500_000_000)
        }
    }

    private func refresh() async {
        guard API.isConfigured else { return }
        do {
            status = try await API.get(PrinterStatus.self, "/api/status")
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        if let data = try? await API.request("/api/camera/snapshot", timeout: 8), let img = UIImage(data: data) {
            camera = img
        }
    }

    private func act(_ action: String) async {
        busy = true
        defer { busy = false }
        do {
            try await API.postIgnoring("/api/print/\(action)")
            await refresh()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
