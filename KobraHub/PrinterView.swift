import SwiftUI
import Charts

struct PrinterView: View {
    @EnvironmentObject private var router: AppRouter
    @State private var status: PrinterStatus?
    @State private var temps: TempHistory?
    @State private var history: [HistoryItem] = []
    @State private var camera: UIImage?
    @State private var error: String?
    @State private var busy = false
    @State private var askCancel = false
    @State private var fullCamera = false
    @State private var lightOn = false
    @State private var fanValue: Double = 0
    @State private var toast: String?

    private var active: Bool { status?.isActive == true }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !API.isConfigured {
                        Label("Trag zuerst in den Einstellungen die Adresse vom Claude-PC und den Schlüssel ein.", systemImage: "gearshape")
                            .card()
                    }
                    hero
                    cameraCard
                    HStack(spacing: 12) {
                        tempCard("Düse", icon: "flame.fill", value: status?.nozzle, target: status?.nozzle_target,
                                 series: temps?.nozzle ?? [], max: 300, color: Theme.warm)
                        tempCard("Bett", icon: "square.stack.3d.down.forward.fill", value: status?.bed, target: status?.bed_target,
                                 series: temps?.bed ?? [], max: 110, color: Theme.accent)
                    }
                    if active, let s = status { printControls(s) }
                    quickActions
                    infoChips
                    if !history.isEmpty { historyCard }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warm).card()
                    }
                }
                .padding()
            }
            .background(
                LinearGradient(colors: [Color(red: 0.03, green: 0.16, blue: 0.16), Theme.bg, Theme.bg],
                               startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationTitle("Kobra 4")
            .refreshable { await refresh(full: true) }
            .task { await loop() }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.footnote.bold())
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .confirmationDialog("Druck wirklich abbrechen?", isPresented: $askCancel, titleVisibility: .visible) {
                Button("Druck abbrechen", role: .destructive) { Task { await printAction("cancel") } }
            }
            .fullScreenCover(isPresented: $fullCamera) { CameraFullscreen() }
        }
    }

    // MARK: Hero

    private var hero: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: active ? max(0.001, status?.progress ?? 0) : 0)
                    .stroke(AngularGradient(colors: [Theme.accent, Color(red: 0.3, green: 0.6, blue: 1.0), Theme.accent],
                                            center: .center),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.6), value: status?.progress)
                VStack(spacing: 0) {
                    if active {
                        Text("\(Int((status?.progress ?? 0) * 100))")
                            .font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                        Text("%").font(.caption.bold()).foregroundStyle(.secondary)
                    } else {
                        Image(systemName: status == nil ? "wifi.slash" : "checkmark")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(status == nil ? .secondary : Theme.accent)
                    }
                }
            }
            .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(stateColor).frame(width: 8, height: 8)
                        .shadow(color: stateColor, radius: 4)
                    Text(status?.stateText.uppercased() ?? "VERBINDE …")
                        .font(.caption.bold()).tracking(1.2).foregroundStyle(stateColor)
                }
                if active, let s = status {
                    Text(cleanName(s.filename)).font(.headline).lineLimit(2)
                    if let l = s.layer, let t = s.total_layers, t > 0 {
                        Label("Schicht \(l) / \(t)", systemImage: "square.3.layers.3d").font(.subheadline)
                    }
                    if let left = s.left_s {
                        Label("noch \(fmtDuration(left)) · fertig \(Date().addingTimeInterval(left).formatted(date: .omitted, time: .shortened))",
                              systemImage: "clock").font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    Text(status == nil ? "Keine Verbindung" : "Bereit für den nächsten Druck").font(.headline)
                    Button {
                        router.tab = Tab.slicer
                    } label: {
                        Label("Neuer Druck", systemImage: "plus").font(.subheadline.bold())
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .disabled(status == nil)
                }
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    private var stateColor: Color {
        switch status?.state {
        case "printing": return Theme.accent
        case "paused": return .yellow
        case "error": return .red
        case nil: return .gray
        default: return Color(red: 0.4, green: 0.8, blue: 1.0)
        }
    }

    private func cleanName(_ f: String?) -> String {
        var n = (f ?? "").components(separatedBy: "/").last ?? ""
        if n.lowercased().hasSuffix(".gcode") { n = String(n.dropLast(6)) }
        return n.replacingOccurrences(of: "_", with: " ")
    }

    // MARK: Kamera

    private var cameraCard: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if let camera {
                    Image(uiImage: camera).resizable().scaledToFill()
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "video.slash").font(.largeTitle)
                        Text("Keine Kamera").font(.footnote)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 210)
            .clipped()

            HStack(spacing: 5) {
                Circle().fill(camera == nil ? Color.gray : Color.red).frame(width: 7, height: 7)
                Text("LIVE").font(.caption2.bold())
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(10)

            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption.bold())
                .padding(8)
                .background(.ultraThinMaterial, in: Circle())
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .frame(height: 210)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture { if camera != nil { fullCamera = true } }
    }

    // MARK: Temperaturen

    private func tempCard(_ title: String, icon: String, value: Double?, target: Double?, series: [Double],
                          max: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon).foregroundStyle(color)
                Text(title).font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                if let t = target, t > 0 {
                    Text("→ \(Int(t))°").font(.caption.bold()).foregroundStyle(color)
                }
            }
            Text(value.map { "\(Int($0.rounded()))°" } ?? "–")
                .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
            Chart {
                ForEach(Array(series.enumerated()), id: \.offset) { i, v in
                    AreaMark(x: .value("t", i), y: .value("°C", v))
                        .foregroundStyle(LinearGradient(colors: [color.opacity(0.45), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("t", i), y: .value("°C", v))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.catmullRom)
                }
                if let t = target, t > 0 {
                    RuleMark(y: .value("Ziel", t)).foregroundStyle(color.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...max)
            .frame(height: 46)
        }
        .card()
    }

    // MARK: Steuerung

    private func printControls(_ s: PrinterStatus) -> some View {
        HStack(spacing: 12) {
            if s.state == "paused" {
                bigButton("Weiter", "play.fill", Theme.accent) { Task { await printAction("resume") } }
            } else {
                bigButton("Pause", "pause.fill", .yellow) { Task { await printAction("pause") } }
            }
            bigButton("Abbrechen", "stop.fill", .red) { askCancel = true }
        }
        .disabled(busy)
    }

    private func bigButton(_ title: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color.opacity(0.5)))
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Schnellzugriff").font(.headline)
                Spacer()
                if status?.control != true {
                    Button("Freischalten") { router.tab = Tab.settings }.font(.caption.bold())
                }
            }
            if status?.control != true {
                Text("Für Vorheizen, Licht, Lüfter und Tempo braucht KobraHub einmal einen FarolPrint-API-Schlüssel (Einstellungen).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                quick("PLA", "flame", sub: "210° / 60°") { _ = await control(["action": "temperature", "nozzle": 210, "bed": 60], "Heize für PLA vor") }
                quick("PETG", "flame.fill", sub: "240° / 80°") { _ = await control(["action": "temperature", "nozzle": 240, "bed": 80], "Heize für PETG vor") }
                quick("Abkühlen", "snowflake", sub: "alles aus") { _ = await control(["action": "temperature", "nozzle": 0, "bed": 0], "Heizungen aus") }
                quick(lightOn ? "Licht an" : "Licht aus", lightOn ? "lightbulb.fill" : "lightbulb", sub: "umschalten") {
                    let new = !lightOn
                    if await control(["action": "light", "on": new], new ? "Licht an" : "Licht aus") { lightOn = new }
                }
                Menu {
                    ForEach([0, 25, 50, 75, 100], id: \.self) { v in
                        Button("\(v) %") { Task { _ = await control(["action": "fan", "speed": v], "Lüfter \(v) %") } }
                    }
                } label: {
                    quickLabel("Lüfter", "fan.fill", sub: "\(status?.fan ?? 0) %")
                }
                Menu {
                    Button("Leise") { Task { _ = await control(["action": "speed", "mode": 1], "Modus: Leise") } }
                    Button("Normal") { Task { _ = await control(["action": "speed", "mode": 2], "Modus: Normal") } }
                    Button("Sport") { Task { _ = await control(["action": "speed", "mode": 3], "Modus: Sport") } }
                } label: {
                    quickLabel("Tempo", "gauge.with.dots.needle.67percent", sub: speedText)
                }
            }
            .disabled(status?.control != true || busy)
            .opacity(status?.control == true ? 1 : 0.45)
        }
        .card()
    }

    private var speedText: String {
        guard let f = status?.speed_factor else { return "–" }
        return "\(Int(f * 100)) %"
    }

    private func quick(_ title: String, _ icon: String, sub: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: { quickLabel(title, icon, sub: sub) }
            .buttonStyle(.plain)
    }

    private func quickLabel(_ title: String, _ icon: String, sub: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.accent)
            Text(title).font(.caption.bold()).foregroundStyle(.white).lineLimit(1)
            Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 78)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var infoChips: some View {
        HStack(spacing: 10) {
            chip("fan.fill", "Lüfter", "\(status?.fan ?? 0) %")
            chip("speedometer", "Tempo", speedText)
            chip("scope", "Z", status.map { String(format: "%.1f mm", ($0.positionZ ?? 0)) } ?? "–")
        }
    }

    private func chip(_ icon: String, _ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: icon).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.bold().monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Letzte Drucke").font(.headline)
            ForEach(history.prefix(5)) { h in
                HStack(spacing: 10) {
                    Image(systemName: h.status == "completed" ? "checkmark.circle.fill" : (h.status == "cancelled" ? "xmark.circle.fill" : "exclamationmark.circle.fill"))
                        .foregroundStyle(h.status == "completed" ? Theme.accent : (h.status == "cancelled" ? .gray : Theme.warm))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(cleanName(h.filename)).font(.subheadline).lineLimit(1)
                        Text([h.start.map { Date(timeIntervalSince1970: $0).formatted(date: .abbreviated, time: .shortened) },
                              h.duration.map { fmtDuration($0) }].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .card()
    }

    // MARK: Daten

    private func loop() async {
        var tick = 0
        while !Task.isCancelled {
            await refresh(full: tick % 12 == 0)
            tick += 1
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }

    private func refresh(full: Bool) async {
        guard API.isConfigured else { return }
        do {
            status = try await API.get(PrinterStatus.self, "/api/status")
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        temps = try? await API.get(TempHistory.self, "/api/temps", query: [URLQueryItem(name: "points", value: "150")])
        if let data = try? await API.request("/api/camera/snapshot", timeout: 8), let img = UIImage(data: data) {
            camera = img
        }
        if full, let h = try? await API.get(HistoryList.self, "/api/history") {
            history = h.items
        }
    }

    private func printAction(_ action: String) async {
        busy = true
        defer { busy = false }
        do {
            try await API.postIgnoring("/api/print/\(action)")
            await refresh(full: false)
        } catch {
            self.error = error.localizedDescription
        }
    }

    @discardableResult
    private func control(_ body: [String: Any], _ msg: String) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            _ = try await API.postJSON(OKResponse.self, "/api/control", body)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation { toast = msg }
            Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                withAnimation { toast = nil }
            }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

struct CameraFullscreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .scaleEffect(scale)
                    .gesture(MagnificationGesture().onChanged { scale = max(1, $0) }.onEnded { _ in withAnimation { scale = 1 } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).padding(12).background(.ultraThinMaterial, in: Circle())
            }
            .padding()
        }
        .task {
            while !Task.isCancelled {
                if let d = try? await API.request("/api/camera/snapshot", timeout: 6), let img = UIImage(data: d) { image = img }
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
        }
    }
}
