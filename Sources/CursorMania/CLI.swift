import AppKit
import SwiftUI
import ServiceManagement

enum CLI {
    static func value(_ args: [String], _ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func theme(_ id: String) -> CursorTheme? {
        (Catalog.themes + ThemeStore.loadCustom()).first { $0.id == id || $0.name.lowercased() == id.lowercased() }
    }

    static func run(_ args: [String]) -> Int32 {
        // A real app connection to WindowServer, so the refresh reaches the screen.
        _ = NSApplication.shared
        switch args[0] {
        case "--list":
            for t in Catalog.themes { print("\(t.id)\t\(t.name)") }
            return 0
        case "--render-catalog":
            // One sheet per category: each row is a theme, each column a cursor state.
            let dir = URL(fileURLWithPath: value(args, "--render-catalog") ?? "catalog")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for cat in ThemeCategory.allCases {
                let themes = Catalog.themes.filter { $0.category == cat }
                if themes.isEmpty { continue }
                let roles = CursorRole.all
                let cell: CGFloat = 92, label: CGFloat = 150
                let w = Int(label + cell * CGFloat(roles.count)), h = Int(cell * CGFloat(themes.count))
                guard let ctx = CursorPainter.makeContext(w, h) else { return 1 }
                for (row, t) in themes.enumerated() {
                    let y = CGFloat(h) - cell * CGFloat(row + 1)
                    ctx.setFillColor(row.isMultiple(of: 2) ? CGColor(gray: 0.96, alpha: 1) : CGColor(gray: 0.86, alpha: 1))
                    ctx.fill(CGRect(x: 0, y: y, width: CGFloat(w), height: cell))
                    let str = NSAttributedString(string: t.name, attributes: [.font: NSFont.systemFont(ofSize: 18, weight: .semibold)])
                    ctx.textPosition = CGPoint(x: 10, y: y + cell / 2 - 6)
                    CTLineDraw(CTLineCreateWithAttributedString(str), ctx)
                    for (col, role) in roles.enumerated() {
                        let frame = CursorPainter.isAnimated(role.glyph, t.style) ? 5 : 0
                        guard let img = CursorPainter.image(role.glyph, style: t.style, k: 1, px: 2, frame: frame) else { continue }
                        let lay = CursorPainter.layout(role.glyph, t.style)
                        let x = label + cell * CGFloat(col) + (cell - CGFloat(img.width)) / 2
                        let iy = y + (cell - CGFloat(img.height)) / 2
                        ctx.draw(img, in: CGRect(x: x, y: iy, width: CGFloat(img.width), height: CGFloat(img.height)))
                        // Hotspot marker.
                        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 0.9))
                        ctx.fill(CGRect(x: x + lay.hotspot.x * 2 - 1.5, y: iy + CGFloat(img.height) - lay.hotspot.y * 2 - 1.5, width: 3, height: 3))
                    }
                }
                if let img = ctx.makeImage(), let data = CursorEngine.png(img) {
                    try? data.write(to: dir.appendingPathComponent("\(cat.rawValue).png"))
                }
            }
            print("wrote \(dir.path)")
            return 0
        case "--cape-info":
            // Reads a .cape (Mousecape or ours) and says what CursorMania would wear.
            guard let path = value(args, "--cape-info") else { return 2 }
            do {
                let cape = try CapeFile.load(URL(fileURLWithPath: path))
                print("\(cape.name) by \(cape.author.isEmpty ? "unknown" : cape.author), \(cape.cursors.count) cursors, \(cape.roleCount) of \(CursorRole.all.count) states\(cape.isAnimated ? ", animated" : "")")
                for role in CursorRole.all {
                    if let s = cape.set(for: role) {
                        print("  \(role.id): \(Int(s.size.width))x\(Int(s.size.height)) pt, hot \(s.hotspot.x),\(s.hotspot.y), \(s.frameCount)f, reps \(s.images.map { "\($0.width)x\($0.height)" }.joined(separator: " "))")
                    } else {
                        print("  \(role.id): stock macOS")
                    }
                }
                return 0
            } catch {
                print("error: \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
                return 1
            }
        case "--export-cape":
            guard let id = value(args, "--export-cape"), let t = theme(id), let i = args.firstIndex(of: "--export-cape"), i + 2 < args.count else { print("usage: --export-cape <look id> <out.cape>"); return 2 }
            guard let data = CapeFile.from(t).data() else { return 1 }
            do { try data.write(to: URL(fileURLWithPath: args[i + 2])) } catch { print("\(error)"); return 1 }
            print("wrote \(args[i + 2]) (\(data.count / 1024) KB)")
            return 0
        case "--render-pack-cards":
            // A card picture for every pack in a folder: the big arrow and four states,
            // laid out like the look cards. Writes previews/<id>-card.png.
            guard let dirPath = value(args, "--render-pack-cards") else { return 2 }
            let dir = URL(fileURLWithPath: dirPath)
            let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "cape" }
            return MainActor.assumeIsolated {
                var n = 0
                for f in files {
                    guard let cape = try? CapeFile.load(f) else { print("skip \(f.lastPathComponent)"); continue }
                    let out = dir.appendingPathComponent("previews/\(f.deletingPathExtension().lastPathComponent)-card.png")
                    let r = ImageRenderer(content: CapeFigures(cape: cape, frame: 0).padding(4))
                    r.scale = 3
                    if let cg = r.cgImage, let data = CursorEngine.png(cg) { try? data.write(to: out); n += 1 }
                }
                print("wrote \(n) cards")
                return 0
            }
        case "--render-cape":
            guard let i = args.firstIndex(of: "--render-cape"), i + 2 < args.count,
                  let cape = try? CapeFile.load(URL(fileURLWithPath: args[i + 1])) else { print("usage: --render-cape <in.cape> <out.png>"); return 2 }
            return MainActor.assumeIsolated {
                UIRender.write(MacWindow(title: "\(cape.name.lowercased()).cape", highlighted: true) { CapeStatesBoard(cape: cape) }.frame(width: 780), to: args[i + 2], scale: 2) ? 0 : 1
            }
        case "--check-library":
            // Downloads the whole pack library (CURSORMANIA_PACKS_URL or the live site)
            // and checks every file the way the app does, without wearing anything.
            AppModel.persist = false
            let sem = DispatchSemaphore(value: 0)
            var code: Int32 = 0
            Task.detached {
                do {
                    let packs = try await PackLibrary.fetch()
                    var bad = 0, bytes = 0
                    for p in packs {
                        do {
                            let data = try await PackLibrary.download(p)
                            let cape = try CapeFile.parse(data)
                            bytes += data.count
                            if cape.roleCount < 30 { print("  \(p.id): only \(cape.roleCount) states") }
                        } catch { bad += 1; print("  \(p.id): \(error)") }
                    }
                    print("\(packs.count) packs, \(bad) failed, \(bytes / 1_048_576) MB from \(PackLibrary.base.absoluteString)")
                    code = bad == 0 ? 0 : 1
                } catch { print("index: \(error)"); code = 1 }
                sem.signal()
            }
            while sem.wait(timeout: .now() + 0.05) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return code
        case "--apply":
            guard let id = value(args, "--apply"), let t = theme(id) else { print("unknown theme"); return 2 }
            let size = Double(value(args, "--size") ?? "1") ?? 1
            let ok = CursorEngine.shared.apply(t.style, userScale: size)
            print(ok ? "applied \(t.name)" : "apply failed")
            print(CursorEngine.shared.describe("com.apple.coregraphics.Arrow"))
            return ok ? 0 : 1
        case "--restore":
            CursorEngine.shared.restoreSystem()
            print("restored")
            print(CursorEngine.shared.describe("com.apple.coregraphics.Arrow"))
            return 0
        case "--uninstall-cleanup":
            // Used by `install.sh uninstall`: stock cursor back, login item off.
            CursorEngine.shared.restoreSystem()
            try? SMAppService.mainApp.unregister()
            print("cleaned up")
            return 0
        case "--verify":
            print("private API available: \(CGSCursorAPI.shared.isAvailable)")
            for n in ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS", "com.apple.coregraphics.IBeam", "com.apple.cursor.13", "com.apple.coregraphics.Wait"] {
                print(CursorEngine.shared.describe(n))
            }
            return 0
        default:
            return MainActor.assumeIsolated { UIRender.run(args) }
        }
    }
}
