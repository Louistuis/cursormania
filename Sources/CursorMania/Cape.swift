import AppKit
import SwiftUI
import CryptoKit

/// A cursor set in the Mousecape `.cape` format (a property list). CursorMania
/// reads and writes the same format, so capes made for Mousecape work here and
/// looks made here work in Mousecape.
///
/// Layout: `{ CapeName, Author, Identifier, Version: 2, MinimumVersion: 2, HiDPI,
/// Cursors: { <WindowServer name>: { FrameCount, FrameDuration, HotSpotX, HotSpotY,
/// PointsWide, PointsHigh, Representations: [PNG or TIFF data, one per scale] } } }`.
/// Animated cursors stack their frames top to bottom inside every representation.
struct CapeFile {
    var identifier: String
    var name: String
    var author: String
    var version: Double = 1
    var cursors: [String: CursorImageSet]

    enum Problem: LocalizedError {
        case unreadable, notACape, empty
        var errorDescription: String? {
            switch self {
            case .unreadable: return "that file couldn't be read"
            case .notACape: return "that isn't a cursor cape"
            case .empty: return "that cape has no cursor images in it"
            }
        }
    }

    static func load(_ url: URL) throws -> CapeFile {
        guard let data = try? Data(contentsOf: url) else { throw Problem.unreadable }
        return try parse(data, fallbackName: url.deletingPathExtension().lastPathComponent)
    }

    static func parse(_ data: Data, fallbackName: String = "cape") throws -> CapeFile {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let raw = plist["Cursors"] as? [String: [String: Any]] else { throw Problem.notACape }
        var cursors: [String: CursorImageSet] = [:]
        for (name, d) in raw {
            let reps = (d["Representations"] as? [Any] ?? []).compactMap { rep -> CGImage? in
                if let data = rep as? Data { return CursorEngine.cgImage(data) }
                return nil
            }
            let w = num(d["PointsWide"]), h = num(d["PointsHigh"])
            guard !reps.isEmpty, w > 0, h > 0 else { continue }
            let frames = max(1, Int(num(d["FrameCount"], 1)))
            cursors[name] = CursorImageSet(size: CGSize(width: w, height: h),
                                           hotspot: CGPoint(x: num(d["HotSpotX"]), y: num(d["HotSpotY"])),
                                           frameCount: frames,
                                           frameDuration: frames > 1 ? num(d["FrameDuration"], 0.05) : 0,
                                           images: reps.sorted { $0.width < $1.width })
        }
        guard !cursors.isEmpty else { throw Problem.empty }
        let name = (plist["CapeName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackName
        return CapeFile(identifier: plist["Identifier"] as? String ?? "cape.\(name.lowercased())",
                        name: name,
                        author: plist["Author"] as? String ?? "",
                        version: num(plist["CapeVersion"], 1),
                        cursors: cursors)
    }

    private static func num(_ v: Any?, _ fallback: Double = 0) -> Double {
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let n = v as? NSNumber { return n.doubleValue }
        return fallback
    }

    /// The cape as Mousecape writes it.
    func data() -> Data? {
        var out: [String: Any] = [:]
        for (name, set) in cursors {
            out[name] = [
                "FrameCount": set.frameCount, "FrameDuration": set.frameCount > 1 ? set.frameDuration : 1.0,
                "HotSpotX": set.hotspot.x, "HotSpotY": set.hotspot.y,
                "PointsWide": set.size.width, "PointsHigh": set.size.height,
                "Representations": set.images.compactMap(CursorEngine.png),
            ] as [String: Any]
        }
        let plist: [String: Any] = [
            "Author": author, "CapeName": name, "CapeVersion": version, "Cloud": false, "HiDPI": true,
            "Identifier": identifier, "MinimumVersion": 2.0, "Version": 2.0, "Cursors": out,
        ]
        return try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
    }

    /// Every state of a built-in or custom look, under every name macOS uses.
    static func from(_ theme: CursorTheme) -> CapeFile {
        var cursors: [String: CursorImageSet] = [:]
        for role in CursorRole.all {
            var set = CursorPainter.imageSet(role.glyph, style: theme.style, userScale: 1)
            set.images = Array(set.images.prefix(3))   // 1x, 2x, 5x: sharp everywhere, a third of the size
            for name in role.names { cursors[name] = set }
        }
        let slug = theme.id.replacingOccurrences(of: ".", with: "-")
        return CapeFile(identifier: "com.lou15.cursormania.\(slug)", name: theme.name, author: "made with cursormania", cursors: cursors)
    }

    // MARK: Roles

    /// The picture this cape has for a role: any of the role's names, then the
    /// usual stand-ins (Tahoe's "S" arrow is the plain arrow, and so on).
    func set(for role: CursorRole) -> CursorImageSet? {
        for name in role.names { if let s = cursors[name] { return s } }
        let stand: [String: [String]] = [
            "context": ["com.apple.coregraphics.Arrow"],
            "busy": ["com.apple.coregraphics.Wait"],
            "pointing": ["com.apple.cursor.2", "com.apple.cursor.13"],
            "ibeamH": ["com.apple.coregraphics.IBeam"],
            "countUp": ["com.apple.cursor.13"], "countDown": ["com.apple.cursor.13"], "countUpDown": ["com.apple.cursor.13"],
            "cross2": ["com.apple.cursor.7"], "camera2": ["com.apple.cursor.10"],
            "rW": ["com.apple.cursor.19"], "rE": ["com.apple.cursor.19"],
            "rN": ["com.apple.cursor.23"], "rS": ["com.apple.cursor.23"],
            "rNE": ["com.apple.cursor.30"], "rSW": ["com.apple.cursor.30"],
            "rNW": ["com.apple.cursor.34"], "rSE": ["com.apple.cursor.34"],
            "rSquare": ["com.apple.coregraphics.Move"],
        ]
        for name in stand[role.id] ?? [] { if let s = cursors[name] { return s } }
        return nil
    }

    var roleCount: Int { CursorRole.all.filter { set(for: $0) != nil }.count }
    var isAnimated: Bool { cursors.values.contains { $0.frameCount > 1 } }

    /// One frame of a role at its sharpest, for previews.
    func image(_ roleID: String, frame: Int = 0) -> NSImage? {
        guard let set = set(for: CursorRole.role(roleID)), let rep = set.images.last else { return nil }
        let frames = max(1, set.frameCount)
        let fh = rep.height / frames
        let f = frame % frames
        guard fh > 0, let crop = rep.cropping(to: CGRect(x: 0, y: f * fh, width: rep.width, height: fh)) else { return nil }
        return NSImage(cgImage: crop, size: set.size)
    }

    func hotspot(_ roleID: String) -> UnitPoint {
        guard let set = set(for: CursorRole.role(roleID)), set.size.width > 0 else { return .topLeading }
        return UnitPoint(x: set.hotspot.x / set.size.width, y: set.hotspot.y / set.size.height)
    }
}

// MARK: - Capes on this Mac

/// A cape CursorMania can wear: one it downloaded from the pack library, one the
/// user opened, or one sitting in Mousecape's folder.
struct CapeItem: Identifiable, Hashable {
    enum Origin: String { case library, imported, mousecape }
    let key: String
    let name: String
    let author: String
    let url: URL
    let origin: Origin
    var id: String { "cape:\(key)" }

    var originTitle: String {
        switch origin {
        case .library: return "from the library"
        case .imported: return "opened by you"
        case .mousecape: return "from mousecape"
        }
    }
}

enum CapeStore {
    static var dir: URL {
        let d = CursorEngine.shared.supportDir.appendingPathComponent("capes", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static var mousecapeDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Mousecape/capes", isDirectory: true)
    }

    static let metaKey = "capes.meta"

    /// name/author/origin of every saved cape, so the list never has to open the files.
    static var meta: [String: [String: String]] {
        get { UserDefaults.standard.dictionary(forKey: metaKey) as? [String: [String: String]] ?? [:] }
        set { if AppModel.persist { UserDefaults.standard.set(newValue, forKey: metaKey) } }
    }

    static func scan() -> [CapeItem] {
        let fm = FileManager.default
        var items: [CapeItem] = []
        let m = meta
        for url in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension == "cape" {
            let key = url.deletingPathExtension().lastPathComponent
            let info = m[key] ?? [:]
            let name = info["name"] ?? (try? CapeFile.load(url).name) ?? key
            items.append(CapeItem(key: key, name: name, author: info["author"] ?? "", url: url,
                                  origin: CapeItem.Origin(rawValue: info["origin"] ?? "") ?? .imported))
        }
        for url in (try? fm.contentsOfDirectory(at: mousecapeDir, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension == "cape" {
            // Mousecape keeps half-made capes too; only list ones with pictures.
            guard let cape = try? CapeFile.load(url) else { continue }
            let key = "mousecape-" + url.deletingPathExtension().lastPathComponent
            items.append(CapeItem(key: key, name: cape.name, author: cape.author, url: url, origin: .mousecape))
        }
        return items.sorted { ($0.origin.rawValue, $0.name.lowercased()) < ($1.origin.rawValue, $1.name.lowercased()) }
    }

    /// Copies a cape into CursorMania's own folder and returns its key.
    static func save(_ data: Data, key: String, name: String, author: String, origin: CapeItem.Origin) throws -> URL {
        let url = dir.appendingPathComponent(key).appendingPathExtension("cape")
        try data.write(to: url, options: .atomic)
        var m = meta
        m[key] = ["name": name, "author": author, "origin": origin.rawValue]
        meta = m
        return url
    }

    static func remove(_ item: CapeItem) {
        guard item.origin != .mousecape else { return }
        try? FileManager.default.removeItem(at: item.url)
        var m = meta
        m[item.key] = nil
        meta = m
    }

    static func slug(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = s.lowercased().unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        return String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "-.")).prefix(60).description
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Parsed capes, kept so scrolling and wearing never re-decode the same file.
final class CapeCache {
    static let shared = CapeCache()
    private var store: [URL: CapeFile] = [:]
    private let lock = NSLock()

    func cape(_ url: URL) -> CapeFile? {
        lock.lock(); defer { lock.unlock() }
        if let c = store[url] { return c }
        guard let c = try? CapeFile.load(url) else { return nil }
        store[url] = c
        return c
    }

    func forget(_ url: URL) {
        lock.lock(); store[url] = nil; lock.unlock()
    }
}
