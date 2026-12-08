import SwiftUI
import UniformTypeIdentifiers

// MARK: - Design

enum Theme {
    static let bg = Color(red: 0.05, green: 0.06, blue: 0.09)
    static let card = Color.white.opacity(0.06)
    static let accent = Color(red: 0.16, green: 0.86, blue: 0.75)
    static let warm = Color(red: 1.0, green: 0.55, blue: 0.2)
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08)))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}

func fmtDuration(_ seconds: Double?) -> String {
    guard let s = seconds, s.isFinite, s >= 0 else { return "–" }
    let total = Int(s)
    let h = total / 3600, m = (total % 3600) / 60
    return h > 0 ? "\(h) h \(m) min" : "\(m) min"
}

func fmtTemp(_ v: Double?, _ target: Double?) -> String {
    let cur = v.map { String(format: "%.0f°", $0) } ?? "–"
    if let t = target, t > 0 { return "\(cur) / \(String(format: "%.0f°", t))" }
    return cur
}

// MARK: - Modelle

struct PrinterStatus: Codable {
    let state: String
    let message: String?
    let filename: String?
    let progress: Double
    let printed_s: Double?
    let left_s: Double?
    let nozzle: Double?
    let nozzle_target: Double?
    let bed: Double?
    let bed_target: Double?
    let filament_mm: Double?
    let layer: Int?
    let total_layers: Int?
    let fan: Int?
    let speed_factor: Double?
    let control: Bool?
    let position: [Double?]?

    var positionZ: Double? {
        guard let p = position, p.count > 2 else { return nil }
        return p[2]
    }

    var stateText: String {
        switch state {
        case "printing": return "Druckt"
        case "paused": return "Pausiert"
        case "complete": return "Fertig"
        case "cancelled": return "Abgebrochen"
        case "error": return "Fehler"
        case "standby", "ready": return "Bereit"
        default: return state.capitalized
        }
    }
    var isActive: Bool { state == "printing" || state == "paused" }
}

struct LibraryItem: Codable, Identifiable, Hashable {
    let source: String
    let id: String
    let name: String
    let author: String?
    let image: String?
    let likes: Int?
}

struct SearchResult: Codable { let items: [LibraryItem]; let query: String? }

struct ModelFile: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let size: Double?
}

struct ModelDetail: Codable {
    let source: String
    let id: String
    let name: String?
    let author: String?
    let description: String?
    let license: String?
    let images: [String]?
    let files: [ModelFile]
    let url: String?
}

struct SliceJob: Codable, Identifiable, Hashable {
    let id: String
    let state: String
    let title: String?
    let model: String?
    let gcode: String?
    let time_text: String?
    let time_s: Double?
    let grams: Double?
    let filament_mm: Double?
    let error: String?
    let created: Double?
    let printed_at: Double?

    var stateText: String {
        switch state {
        case "queued": return "Wartet"
        case "slicing": return "Wird gesliced…"
        case "done": return printed_at != nil ? "Gedruckt" : "Bereit zum Drucken"
        case "error": return "Fehler"
        default: return state
        }
    }
}

struct JobList: Codable { let items: [SliceJob] }

struct SliceOptions {
    var quality = "standard"
    var infill: Double = 15
    var supports = false
    var brim = true
    var scalePercent: Double = 100
    var orient = false
    var arrange = false
}

struct TempHistory: Codable { let nozzle: [Double]; let bed: [Double] }

struct HistoryItem: Codable, Identifiable {
    var id: String { (filename ?? "") + String(start ?? 0) }
    let filename: String?
    let status: String?
    let start: Double?
    let duration: Double?
    let filament_mm: Double?
}
struct HistoryList: Codable { let items: [HistoryItem] }

struct MyFile: Codable, Identifiable, Hashable {
    var id: String { ref }
    let ref: String
    let name: String
    let size: Double
    let modified: Double
    let folder: String
}
struct MyFileList: Codable { let items: [MyFile] }

/// Gemeinsamer Zustand: aktiver Tab + Druckplatte
@MainActor
final class AppRouter: ObservableObject {
    @Published var tab = 0
    let plate = PlateStore()
}

enum Tab {
    static let printer = 0, slicer = 1, library = 2, jobs = 3, settings = 4
}

struct IncomingFile: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
}

let modelTypes: [UTType] = ["stl", "3mf", "obj", "step", "stp"].compactMap { UTType(filenameExtension: $0) }

func readFile(at url: URL) -> IncomingFile? {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard let data = try? Data(contentsOf: url) else { return nil }
    return IncomingFile(name: url.lastPathComponent, data: data)
}

// MARK: - Server-Verbindung

enum API {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static var base: String {
        var s = (UserDefaults.standard.string(forKey: "serverURL") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if !s.isEmpty && !s.hasPrefix("http") { s = "http://" + s }
        return s
    }
    static var key: String { UserDefaults.standard.string(forKey: "apiKey") ?? "" }
    static var isConfigured: Bool { !base.isEmpty && !key.isEmpty }

    static func url(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        guard !base.isEmpty, var comps = URLComponents(string: base + path) else {
            throw Failure(message: "Bitte zuerst in den Einstellungen die Server-Adresse eintragen.")
        }
        if !query.isEmpty { comps.queryItems = query }
        guard let u = comps.url else { throw Failure(message: "Server-Adresse ist ungültig.") }
        return u
    }

    static func request(_ path: String, method: String = "GET", query: [URLQueryItem] = [],
                        body: Data? = nil, contentType: String? = nil, timeout: TimeInterval = 25) async throws -> Data {
        var req = URLRequest(url: try url(path, query: query))
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue(key, forHTTPHeaderField: "X-Key")
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        req.httpBody = body
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            let detail = (error as NSError).localizedDescription
            throw Failure(message: "Claude-PC nicht erreichbar (\(detail)). Läuft der KobraHub-Server und ist Tailscale an?")
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw Failure(message: "Falscher API-Schlüssel – siehe Einstellungen.") }
        if code >= 400 {
            let msg = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw Failure(message: msg ?? "Server-Fehler \(code)")
        }
        return data
    }

    static func get<T: Decodable>(_ type: T.Type, _ path: String, query: [URLQueryItem] = []) async throws -> T {
        let data = try await request(path, query: query)
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func post<T: Decodable>(_ type: T.Type, _ path: String, form: Multipart? = nil, timeout: TimeInterval = 60) async throws -> T {
        var f = form
        let body = f?.finish()
        let data = try await request(path, method: "POST", body: body, contentType: f?.contentType, timeout: timeout)
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func postJSON<T: Decodable>(_ type: T.Type, _ path: String, _ body: [String: Any], timeout: TimeInterval = 60) async throws -> T {
        let data = try JSONSerialization.data(withJSONObject: body)
        let res = try await request(path, method: "POST", body: data, contentType: "application/json", timeout: timeout)
        return try JSONDecoder().decode(T.self, from: res)
    }

    static func postIgnoring(_ path: String) async throws {
        _ = try await request(path, method: "POST")
    }

    static func sliceForm(_ o: SliceOptions) -> Multipart {
        var m = Multipart()
        m.field("quality", o.quality)
        m.field("infill", String(Int(o.infill)))
        m.field("supports", o.supports ? "true" : "false")
        m.field("brim", o.brim ? "true" : "false")
        m.field("scale", String(format: "%.3f", o.scalePercent / 100))
        m.field("orient", o.orient ? "true" : "false")
        return m
    }
}

struct Multipart {
    let boundary = "KobraHub-\(UUID().uuidString)"
    private(set) var data = Data()
    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func field(_ name: String, _ value: String) {
        data.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
    }

    mutating func file(_ name: String, filename: String, _ content: Data) {
        let safe = filename.replacingOccurrences(of: "\"", with: "")
        data.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(safe)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        data.append(content)
        data.append(Data("\r\n".utf8))
    }

    mutating func finish() -> Data {
        data.append(Data("--\(boundary)--\r\n".utf8))
        return data
    }
}

struct OKResponse: Codable { let ok: Bool? }
struct PingResponse: Codable { let ok: Bool; let name: String; let version: String }

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
