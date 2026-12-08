import SwiftUI
import SceneKit
import simd

// MARK: - STL lesen

struct MeshData {
    let geometry: SCNGeometry
    let minB: SIMD3<Float>
    let maxB: SIMD3<Float>
    var size: SIMD3<Float> { maxB - minB }
    var center: SIMD3<Float> { (minB + maxB) / 2 }
}

enum STLLoader {
    static func load(_ data: Data) -> MeshData? {
        if data.count >= 84 {
            let count = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 80, as: UInt32.self) }
            if count > 0 && 84 + Int(count) * 50 == data.count {
                return binary(data, Int(count))
            }
        }
        return ascii(data)
    }

    private static func binary(_ data: Data, _ n: Int) -> MeshData? {
        var b = Builder(capacity: n)
        data.withUnsafeBytes { raw in
            for i in 0..<n {
                let o = 84 + i * 50 + 12
                func v(_ k: Int) -> SIMD3<Float> {
                    let p = o + k * 12
                    return SIMD3(raw.loadUnaligned(fromByteOffset: p, as: Float.self),
                                 raw.loadUnaligned(fromByteOffset: p + 4, as: Float.self),
                                 raw.loadUnaligned(fromByteOffset: p + 8, as: Float.self))
                }
                b.add(v(0), v(1), v(2))
            }
        }
        return b.build()
    }

    private static func ascii(_ data: Data) -> MeshData? {
        let text = String(decoding: data, as: UTF8.self)
        var b = Builder(capacity: 1024)
        var tri: [SIMD3<Float>] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count == 4, parts[0] == "vertex",
                  let x = Float(parts[1]), let y = Float(parts[2]), let z = Float(parts[3]) else { continue }
            tri.append(SIMD3(x, y, z))
            if tri.count == 3 {
                b.add(tri[0], tri[1], tri[2])
                tri.removeAll(keepingCapacity: true)
            }
        }
        return b.build()
    }

    private struct Builder {
        var pos: [Float] = []
        var nor: [Float] = []
        var mn = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var mx = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)

        init(capacity: Int) {
            pos.reserveCapacity(capacity * 9)
            nor.reserveCapacity(capacity * 9)
        }

        mutating func add(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            var n = simd_cross(b - a, c - a)
            let len = simd_length(n)
            n = len > 0 ? n / len : SIMD3(0, 0, 1)
            for p in [a, b, c] {
                pos.append(contentsOf: [p.x, p.y, p.z])
                nor.append(contentsOf: [n.x, n.y, n.z])
                mn = simd_min(mn, p)
                mx = simd_max(mx, p)
            }
        }

        func build() -> MeshData? {
            let vc = pos.count / 3
            guard vc >= 3 else { return nil }
            let pd = pos.withUnsafeBufferPointer { Data(buffer: $0) }
            let nd = nor.withUnsafeBufferPointer { Data(buffer: $0) }
            let ps = SCNGeometrySource(data: pd, semantic: .vertex, vectorCount: vc, usesFloatComponents: true,
                                       componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
            let ns = SCNGeometrySource(data: nd, semantic: .normal, vectorCount: vc, usesFloatComponents: true,
                                       componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
            let idx = Array(0..<UInt32(vc))
            let id = idx.withUnsafeBufferPointer { Data(buffer: $0) }
            let el = SCNGeometryElement(data: id, primitiveType: .triangles, primitiveCount: vc / 3, bytesPerIndex: 4)
            return MeshData(geometry: SCNGeometry(sources: [ps, ns], elements: [el]), minB: mn, maxB: mx)
        }
    }
}

// MARK: - Platte

struct PlateItem: Identifiable {
    let id = UUID()
    let ref: String
    let name: String
    let mesh: MeshData
    var x: Float
    var y: Float
    var rot: Float = 0      // Grad, gegen den Uhrzeigersinn von oben
    var scale: Float = 1

    /// Grundfläche (Breite, Tiefe) in mm nach Drehung und Skalierung
    var footprint: SIMD2<Float> {
        let r = rot * .pi / 180
        let sx = mesh.size.x * scale, sy = mesh.size.y * scale
        return SIMD2(abs(sx * cos(r)) + abs(sy * sin(r)), abs(sx * sin(r)) + abs(sy * cos(r)))
    }
    var height: Float { mesh.size.z * scale }
    var outOfBed: Bool {
        let f = footprint / 2
        return x - f.x < 0 || x + f.x > PlateStore.bed || y - f.y < 0 || y + f.y > PlateStore.bed || height > PlateStore.bed
    }
}

@MainActor
final class PlateStore: ObservableObject {
    static let bed: Float = 260

    @Published var items: [PlateItem] = []
    @Published var selected: UUID?
    @Published var loading: String?
    @Published var error: String?
    var snapshotProvider: (() -> UIImage?)?
    private var cache: [String: MeshData] = [:]

    var selectedIndex: Int? { items.firstIndex { $0.id == selected } }
    var anyOutOfBed: Bool { items.contains { $0.outOfBed } }

    func add(ref: String, name: String) async {
        loading = name
        error = nil
        defer { loading = nil }
        do {
            let mesh: MeshData
            if let cached = cache[ref] {
                mesh = cached
            } else {
                let data = try await API.request("/api/mesh", query: [URLQueryItem(name: "ref", value: ref)], timeout: 180)
                let parsed = await Task.detached(priority: .userInitiated) { STLLoader.load(data) }.value
                guard let parsed else { throw API.Failure(message: "„\(name)“ konnte nicht gelesen werden.") }
                cache[ref] = parsed
                mesh = parsed
            }
            var item = PlateItem(ref: ref, name: name, mesh: mesh, x: 130, y: 130)
            let spot = freeSpot(for: item, among: items)
            item.x = spot.x
            item.y = spot.y
            items.append(item)
            selected = item.id
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Datei vom iPhone in „Meine Modelle“ auf dem Claude-PC speichern und auf die Platte legen
    func importFile(_ file: IncomingFile) async {
        loading = file.name
        defer { loading = nil }
        do {
            var form = Multipart()
            form.file("file", filename: file.name, file.data)
            let res = try await API.post(UploadResult.self, "/api/myfiles/upload", form: form, timeout: 180)
            loading = nil
            for f in res.all ?? [FileRef(ref: res.ref, name: res.name)] {
                await add(ref: f.ref, name: f.name)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func move(_ id: UUID, x: Float, y: Float) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].x = min(max(x, 0), Self.bed)
        items[i].y = min(max(y, 0), Self.bed)
    }

    func rotateSelected(by deg: Float) {
        guard let i = selectedIndex else { return }
        var r = (items[i].rot + deg).truncatingRemainder(dividingBy: 360)
        if r < 0 { r += 360 }
        items[i].rot = r
    }

    func setScale(_ s: Float) {
        guard let i = selectedIndex else { return }
        items[i].scale = s
    }

    func duplicateSelected() {
        guard let i = selectedIndex else { return }
        let src = items[i]
        var copy = PlateItem(ref: src.ref, name: src.name, mesh: src.mesh, x: src.x, y: src.y, rot: src.rot, scale: src.scale)
        let spot = freeSpot(for: copy, among: items)
        copy.x = spot.x
        copy.y = spot.y
        items.append(copy)
        selected = copy.id
    }

    func removeSelected() {
        guard let i = selectedIndex else { return }
        items.remove(at: i)
        selected = nil
    }

    func centerSelected() {
        guard let i = selectedIndex else { return }
        items[i].x = 130
        items[i].y = 130
    }

    func clear() {
        items.removeAll()
        selected = nil
    }

    func arrange() {
        var placed: [PlateItem] = []
        for var it in items.sorted(by: { $0.footprint.x * $0.footprint.y > $1.footprint.x * $1.footprint.y }) {
            let s = freeSpot(for: it, among: placed)
            it.x = s.x
            it.y = s.y
            placed.append(it)
        }
        let order = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0) })
        items = placed.sorted { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }
    }

    private func freeSpot(for item: PlateItem, among others: [PlateItem]) -> SIMD2<Float> {
        let f = item.footprint / 2
        let gap: Float = 6
        var candidates: [SIMD2<Float>] = []
        var yy: Float = 0
        while yy <= Self.bed {
            var xx: Float = 0
            while xx <= Self.bed {
                candidates.append(SIMD2(xx, yy))
                xx += 5
            }
            yy += 5
        }
        candidates.sort { simd_distance($0, SIMD2(130, 130)) < simd_distance($1, SIMD2(130, 130)) }
        for c in candidates {
            if c.x - f.x < 2 || c.x + f.x > Self.bed - 2 || c.y - f.y < 2 || c.y + f.y > Self.bed - 2 { continue }
            let clash = others.contains { o in
                let g = o.footprint / 2
                return abs(c.x - o.x) < f.x + g.x + gap && abs(c.y - o.y) < f.y + g.y + gap
            }
            if !clash { return c }
        }
        return SIMD2(130, 130)
    }

    func plateJSON(options: SliceOptions) -> [String: Any] {
        [
            "objects": items.map { ["ref": $0.ref, "x": $0.x, "y": $0.y, "rot": $0.rot, "scale": $0.scale] },
            "title": items.count == 1 ? items[0].name : "\(items[0].name) + \(items.count - 1) weitere",
            "options": [
                "quality": options.quality, "infill": Int(options.infill), "supports": options.supports,
                "brim": options.brim, "arrange": options.arrange,
            ],
        ]
    }
}

struct FileRef: Codable { let ref: String; let name: String }
struct UploadResult: Codable { let ref: String; let name: String; let all: [FileRef]? }

// MARK: - 3D-Ansicht

struct PlateSceneView: UIViewRepresentable {
    @ObservedObject var store: PlateStore

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = context.coordinator.scene
        v.backgroundColor = UIColor(Theme.bg)
        v.antialiasingMode = .multisampling4X
        v.autoenablesDefaultLighting = false
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.inertiaEnabled = true
        v.defaultCameraController.target = SCNVector3(0, 0, 0)
        v.pointOfView = context.coordinator.cameraNode
        context.coordinator.view = v

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        v.addGestureRecognizer(tap)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        v.addGestureRecognizer(pan)
        for g in v.gestureRecognizers ?? [] where g !== pan && g !== tap && g is UIPanGestureRecognizer {
            g.require(toFail: pan)
        }
        store.snapshotProvider = { [weak v] in v?.snapshot() }
        context.coordinator.sync()
        return v
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.sync()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let store: PlateStore
        let scene = SCNScene()
        let cameraNode = SCNNode()
        weak var view: SCNView?
        private var nodes: [UUID: SCNNode] = [:]
        private var dragID: UUID?
        private var dragOffset = SIMD2<Float>(0, 0)
        private let plateMask = 2
        private let objectMask = 4

        init(store: PlateStore) {
            self.store = store
            super.init()
            buildScene()
        }

        private func buildScene() {
            let b = CGFloat(PlateStore.bed)
            // Druckbett
            let plate = SCNBox(width: b, height: 3, length: b, chamferRadius: 4)
            let m = SCNMaterial()
            m.diffuse.contents = Self.gridImage()
            m.roughness.contents = 0.8
            m.lightingModel = .physicallyBased
            let side = SCNMaterial()
            side.diffuse.contents = UIColor(white: 0.18, alpha: 1)
            plate.materials = [side, side, side, side, m, side]
            let plateNode = SCNNode(geometry: plate)
            plateNode.position = SCNVector3(0, -1.5, 0)
            plateNode.categoryBitMask = plateMask
            scene.rootNode.addChildNode(plateNode)

            // Bauraum als dünner Rahmen
            let frame = SCNBox(width: b, height: b, length: b, chamferRadius: 0)
            let fm = SCNMaterial()
            fm.diffuse.contents = UIColor(Theme.accent).withAlphaComponent(0.05)
            fm.fillMode = .lines
            fm.lightingModel = .constant
            frame.materials = [fm]
            let frameNode = SCNNode(geometry: frame)
            frameNode.position = SCNVector3(0, Float(b) / 2, 0)
            frameNode.opacity = 0.35
            scene.rootNode.addChildNode(frameNode)

            // Licht
            let amb = SCNNode()
            amb.light = SCNLight()
            amb.light?.type = .ambient
            amb.light?.intensity = 350
            scene.rootNode.addChildNode(amb)
            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.intensity = 900
            key.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 5, 0)
            scene.rootNode.addChildNode(key)
            let fill = SCNNode()
            fill.light = SCNLight()
            fill.light?.type = .directional
            fill.light?.intensity = 350
            fill.eulerAngles = SCNVector3(-Float.pi / 4, -Float.pi * 0.8, 0)
            scene.rootNode.addChildNode(fill)

            // Kamera
            let cam = SCNCamera()
            cam.fieldOfView = 45
            cam.zFar = 3000
            cameraNode.camera = cam
            cameraNode.position = SCNVector3(0, 260, 310)
            cameraNode.look(at: SCNVector3(0, 0, 0))
            scene.rootNode.addChildNode(cameraNode)
        }

        static func gridImage() -> UIImage {
            let px: CGFloat = 1040
            let r = UIGraphicsImageRenderer(size: CGSize(width: px, height: px))
            return r.image { ctx in
                UIColor(red: 0.13, green: 0.14, blue: 0.16, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: px, height: px))
                let step = px / 26
                for i in 0...26 {
                    let p = CGFloat(i) * step
                    (i % 5 == 0 ? UIColor(white: 1, alpha: 0.16) : UIColor(white: 1, alpha: 0.06)).setFill()
                    let w: CGFloat = i % 5 == 0 ? 3 : 2
                    ctx.fill(CGRect(x: p - w / 2, y: 0, width: w, height: px))
                    ctx.fill(CGRect(x: 0, y: p - w / 2, width: px, height: w))
                }
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 54, weight: .heavy),
                    .foregroundColor: UIColor(white: 1, alpha: 0.10),
                ]
                let t = NSString(string: "KOBRA 4")
                let sz = t.size(withAttributes: attrs)
                t.draw(at: CGPoint(x: (px - sz.width) / 2, y: px - sz.height - 30), withAttributes: attrs)
            }
        }

        // Platten-Koordinaten (mm, 0…260, y nach hinten) ↔ Szene
        private func scenePos(_ x: Float, _ y: Float) -> SCNVector3 { SCNVector3(x - 130, 0, -(y - 130)) }

        func sync() {
            let ids = Set(store.items.map(\.id))
            for (id, n) in nodes where !ids.contains(id) {
                n.removeFromParentNode()
                nodes[id] = nil
            }
            for item in store.items {
                let node = nodes[item.id] ?? makeNode(item)
                node.position = scenePos(item.x, item.y)
                node.eulerAngles = SCNVector3(0, item.rot * .pi / 180, 0)
                node.scale = SCNVector3(item.scale, item.scale, item.scale)
                let color: UIColor = item.outOfBed ? .systemRed
                    : (item.id == store.selected ? UIColor(Theme.accent) : UIColor(Theme.warm))
                node.childNodes.first?.geometry?.firstMaterial?.diffuse.contents = color
            }
        }

        private func makeNode(_ item: PlateItem) -> SCNNode {
            let container = SCNNode()
            container.name = item.id.uuidString
            let g = item.mesh.geometry.copy() as! SCNGeometry
            let mat = SCNMaterial()
            mat.lightingModel = .blinn
            mat.specular.contents = UIColor(white: 0.25, alpha: 1)
            mat.isDoubleSided = true
            g.materials = [mat]
            let meshNode = SCNNode(geometry: g)
            meshNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            let c = item.mesh.center
            meshNode.position = SCNVector3(-c.x, -item.mesh.minB.z, c.y)
            meshNode.categoryBitMask = objectMask
            container.addChildNode(meshNode)
            scene.rootNode.addChildNode(container)
            nodes[item.id] = container
            return container
        }

        private func itemID(at p: CGPoint) -> UUID? {
            guard let v = view else { return nil }
            let hits = v.hitTest(p, options: [.categoryBitMask: objectMask, .searchMode: SCNHitTestSearchMode.closest.rawValue])
            guard let n = hits.first?.node.parent, let s = n.name else { return nil }
            return UUID(uuidString: s)
        }

        private func platePoint(at p: CGPoint) -> SIMD2<Float>? {
            guard let v = view else { return nil }
            // Strahl mit der Ebene y = 0 schneiden (funktioniert auch neben dem Bett)
            let near = v.unprojectPoint(SCNVector3(Float(p.x), Float(p.y), 0))
            let far = v.unprojectPoint(SCNVector3(Float(p.x), Float(p.y), 1))
            let dy = far.y - near.y
            guard abs(dy) > 1e-5 else { return nil }
            let t = -near.y / dy
            guard t > 0 else { return nil }
            let wx = near.x + (far.x - near.x) * t
            let wz = near.z + (far.z - near.z) * t
            return SIMD2(wx + 130, -wz + 130)
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            store.selected = itemID(at: g.location(in: view))
        }

        nonisolated func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            MainActor.assumeIsolated {
                guard let v = view else { return false }
                return itemID(at: g.location(in: v)) != nil
            }
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let p = g.location(in: view)
            switch g.state {
            case .began:
                guard let id = itemID(at: p), let item = store.items.first(where: { $0.id == id }),
                      let pp = platePoint(at: p) else { return }
                dragID = id
                store.selected = id
                dragOffset = SIMD2(item.x, item.y) - pp
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case .changed:
                guard let id = dragID, let pp = platePoint(at: p) else { return }
                let target = pp + dragOffset
                store.move(id, x: target.x, y: target.y)
            default:
                dragID = nil
            }
        }
    }
}
