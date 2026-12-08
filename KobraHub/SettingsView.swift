import SwiftUI

struct SlicerCheck: Codable {
    let slicer: String?
    let slicer_error: String?
    let missing: [String]?
    let kobra4_printers: [String]?
}

struct SettingsView: View {
    @AppStorage("serverURL") private var serverURL = ""
    @AppStorage("apiKey") private var apiKey = ""
    @State private var testResult: String?
    @State private var testOK = false
    @State private var testing = false
    @State private var farolEmail = ""
    @State private var farolPassword = ""
    @State private var farolResult: String?
    @State private var farolOK = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("http://100.x.y.z:8939", text: $serverURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API-Schlüssel", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Claude-PC")
                } footer: {
                    Text("Die Tailscale-Adresse vom Claude-PC mit Port 8939. Den Schlüssel zeigt das KobraHub-Server-Fenster beim Start an.")
                }

                Section {
                    Button {
                        Task { await test() }
                    } label: {
                        HStack {
                            Label("Verbindung testen", systemImage: "bolt.horizontal.circle")
                            Spacer()
                            if testing { ProgressView() }
                        }
                    }
                    if let testResult {
                        Text(testResult)
                            .font(.footnote)
                            .foregroundStyle(testOK ? Theme.accent : Theme.warm)
                    }
                }

                Section {
                    TextField("E-Mail (FarolPrint-Konto)", text: $farolEmail)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passwort", text: $farolPassword)
                        .textContentType(.password)
                    Button {
                        Task { await saveFarol() }
                    } label: {
                        Label("Steuerung freischalten", systemImage: "slider.horizontal.3")
                    }
                    .disabled(farolEmail.isEmpty || farolPassword.isEmpty)
                    if let farolResult {
                        Text(farolResult).font(.footnote).foregroundStyle(farolOK ? Theme.accent : Theme.warm)
                    }
                } header: {
                    Text("Drucker-Steuerung")
                } footer: {
                    Text("Für Vorheizen, Licht, Lüfter und Tempo: einmal mit dem Konto anmelden, das du in FarolPrint (localhost:7100) angelegt hast. Dein Passwort wird nicht gespeichert – der Claude-PC merkt sich nur die Anmeldung (30 Tage, verlängert sich bei Nutzung).")
                }

                Section("So funktioniert's") {
                    Text("1. Am Kobra 4: Einstellungen → LAN-Modus einschalten.")
                    Text("2. Auf dem Claude-PC läuft die Drucker-Brücke (FarolPrint) und der KobraHub-Server.")
                    Text("3. iPhone und Claude-PC sind beide in Tailscale – dann klappt's auch unterwegs.")
                }
                .font(.footnote)

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Einstellungen")
        }
    }

    private func saveFarol() async {
        do {
            _ = try await API.postJSON(OKResponse.self, "/api/config/farol-login",
                                       ["email": farolEmail.trimmingCharacters(in: .whitespaces), "password": farolPassword])
            farolOK = true
            farolResult = "✓ Steuerung ist freigeschaltet"
        } catch {
            farolOK = false
            farolResult = error.localizedDescription
        }
        farolPassword = ""
    }

    private func test() async {
        testing = true
        defer { testing = false }
        var lines: [String] = []
        testOK = false
        do {
            let ping = try await API.get(PingResponse.self, "/api/ping")
            lines.append("✓ \(ping.name)-Server \(ping.version) erreichbar")
        } catch {
            testResult = error.localizedDescription
            return
        }
        do {
            let s = try await API.get(PrinterStatus.self, "/api/status")
            lines.append("✓ Kobra 4 verbunden – \(s.stateText)")
            testOK = true
        } catch {
            lines.append("✗ Drucker: \(error.localizedDescription)")
        }
        do {
            let c = try await API.get(SlicerCheck.self, "/api/slicer/check")
            if let e = c.slicer_error {
                lines.append("✗ Slicer: \(e)")
                testOK = false
            } else if let m = c.missing, !m.isEmpty {
                lines.append("⚠︎ Slicer gefunden, aber Profile fehlen: \(m.joined(separator: ", "))")
                testOK = false
            } else {
                lines.append("✓ Slicer bereit")
            }
        } catch {
            lines.append("✗ Slicer: \(error.localizedDescription)")
            testOK = false
        }
        testResult = lines.joined(separator: "\n")
    }
}
