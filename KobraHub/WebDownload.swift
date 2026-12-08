import SwiftUI
import WebKit

/// Öffnet eine Modellseite (z. B. Printables) in der App. Lädst du dort eine Datei herunter,
/// wird sie abgefangen, auf dem Claude-PC gespeichert und direkt auf die Druckplatte gelegt.
struct WebDownloadSheet: View {
    let url: URL
    let title: String
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var status: String?
    @State private var busy = false
    @State private var progress: Double = 0

    var body: some View {
        NavigationStack {
            WebDownloader(url: url, progress: $progress,
                          onStart: { name in
                              busy = true
                              status = "Lade „\(name)“ …"
                          },
                          onFile: { file in Task { await handle(file) } },
                          onError: { msg in
                              busy = false
                              status = msg
                          })
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    if progress > 0 && progress < 1 {
                        ProgressView(value: progress).tint(Theme.accent)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    HStack(spacing: 10) {
                        if busy { ProgressView().tint(.black) } else { Image(systemName: "arrow.down.circle.fill") }
                        Text(status ?? "Tippe auf der Seite auf „Download“ – die Datei landet automatisch auf deiner Platte.")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(3)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.black)
                    .padding(14)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        Link(destination: url) { Image(systemName: "safari") }
                    }
                }
        }
    }

    private func handle(_ file: URL) async {
        guard let incoming = readFile(at: file) else {
            busy = false
            status = "Die Datei konnte nicht gelesen werden."
            return
        }
        let lower = incoming.name.lowercased()
        guard [".stl", ".3mf", ".obj", ".zip"].contains(where: { lower.hasSuffix($0) }) else {
            busy = false
            status = "„\(incoming.name)“ ist kein 3D-Modell (STL/3MF/OBJ/ZIP)."
            return
        }
        status = "Speichere auf dem Claude-PC …"
        router.tab = Tab.slicer
        dismiss()
        await router.plate.importFile(incoming)
    }
}

struct WebDownloader: UIViewRepresentable {
    let url: URL
    @Binding var progress: Double
    let onStart: (String) -> Void
    let onFile: (URL) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()   // Anmeldung bei Printables bleibt erhalten
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        wv.backgroundColor = UIColor(Theme.bg)
        context.coordinator.observe(wv)
        wv.load(URLRequest(url: url))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        let parent: WebDownloader
        private var targets: [ObjectIdentifier: URL] = [:]
        private var observation: NSKeyValueObservation?
        private static let modelExt = [".stl", ".3mf", ".obj", ".zip"]

        init(_ parent: WebDownloader) { self.parent = parent }

        func observe(_ wv: WKWebView) {
            observation = wv.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                let p = wv.estimatedProgress
                DispatchQueue.main.async { self?.parent.progress = p }
            }
        }

        // Links mit target=_blank im selben Fenster öffnen
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
            return nil
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            let path = navigationAction.request.url?.path.lowercased() ?? ""
            if Self.modelExt.contains(where: { path.hasSuffix($0) }) {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let resp = navigationResponse.response
            let name = resp.suggestedFilename?.lowercased() ?? ""
            let disposition = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
            if disposition.contains("attachment") || !navigationResponse.canShowMIMEType
                || Self.modelExt.contains(where: { name.hasSuffix($0) }) {
                decisionHandler(.download)
            } else {
                decisionHandler(.allow)
            }
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                      completionHandler: @escaping (URL?) -> Void) {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(suggestedFilename)
            targets[ObjectIdentifier(download)] = dest
            DispatchQueue.main.async { self.parent.onStart(suggestedFilename) }
            completionHandler(dest)
        }

        func downloadDidFinish(_ download: WKDownload) {
            guard let file = targets.removeValue(forKey: ObjectIdentifier(download)) else { return }
            DispatchQueue.main.async { self.parent.onFile(file) }
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            targets.removeValue(forKey: ObjectIdentifier(download))
            DispatchQueue.main.async { self.parent.onError("Download fehlgeschlagen: \(error.localizedDescription)") }
        }
    }
}
