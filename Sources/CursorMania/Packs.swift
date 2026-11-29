import SwiftUI
import UniformTypeIdentifiers

// MARK: - Library

/// One pack in the online library (csx.lou15.com/packs/index.json): an
/// open-source cursor theme converted to a macOS cape, with its own licence.
struct PackEntry: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let family: String
    let author: String
    let license: String
    let source: String
    let version: String?
    let file: String
    let bytes: Int?
    let sha256: String?
    let preview: String
    let card: String?
    let sheet: String?
    let animated: Bool?
    let tone: String?
    let roles: Int?

    /// Light cursors read best on a dark card, dark and coloured ones on a light card.
    var isDark: Bool { tone == "light" }
}

enum PackLibrary {
    enum State { case idle, loading, loaded, failed }
    private struct Index: Codable { let version: Int; let packs: [PackEntry] }

    /// Where the library lives. CURSORMANIA_PACKS_URL points it at a local copy for testing.
    static var base: URL {
        if let s = ProcessInfo.processInfo.environment["CURSORMANIA_PACKS_URL"], let u = URL(string: s) { return u }
        return URL(string: "https://csx.lou15.com/")!
    }

    static func url(_ path: String) -> URL { URL(string: path, relativeTo: base)?.absoluteURL ?? base }

    private static var cacheURL: URL { CursorEngine.shared.supportDir.appendingPathComponent("packs-index.json") }

    static func cached() -> [PackEntry] {
        guard let data = try? Data(contentsOf: cacheURL), let idx = try? JSONDecoder().decode(Index.self, from: data) else { return [] }
        return idx.packs
    }

    static func fetch() async throws -> [PackEntry] {
        var req = URLRequest(url: url("packs/index.json"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 15
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let idx = try JSONDecoder().decode(Index.self, from: data)
        if AppModel.persist { try? data.write(to: cacheURL, options: .atomic) }
        return idx.packs
    }

    /// Downloads a pack and checks it is the file the index promised.
    static func download(_ p: PackEntry) async throws -> Data {
        var req = URLRequest(url: url(p.file))
        req.timeoutInterval = 60
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        if let want = p.sha256, CapeStore.sha256(data) != want { throw URLError(.cannotDecodeContentData) }
        _ = try CapeFile.parse(data)
        return data
    }
}

/// Preview strips, fetched once and kept in memory and on disk.
@MainActor
final class RemoteImages: ObservableObject {
    static let shared = RemoteImages()
    @Published private(set) var images: [URL: NSImage] = [:]
    private var inFlight = Set<URL>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()

    func image(_ url: URL) -> NSImage? {
        if let img = images[url] { return img }
        guard !inFlight.contains(url) else { return nil }
        inFlight.insert(url)
        Task {
            if let (data, _) = try? await session.data(from: url), let img = NSImage(data: data) {
                images[url] = img
            }
            inFlight.remove(url)
        }
        return nil
    }
}

// MARK: - Page

struct PacksPage: View {
    @EnvironmentObject var model: AppModel
    var lazy = true
    @State private var dropping = false

    let columns = [GridItem(.adaptive(minimum: 250, maximum: 340), spacing: 18, alignment: .top)]

    var visible: [PackEntry] {
        let q = model.search.trimmingCharacters(in: .whitespaces).lowercased()
        return model.library.filter { p in
            (model.family == nil || p.family == model.family) &&
            (q.isEmpty || p.name.contains(q) || p.family.lowercased().contains(q) || p.author.lowercased().contains(q))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("cursor packs").tight(34, .medium)
                    Text("finished sets by cursor designers. one click and every cursor on your mac changes.")
                        .tight(14).foregroundStyle(DS.sub)
                }
                Spacer()
                Button { model.openCapePanel() } label: { Label("open a .cape", systemImage: "folder") }
                    .buttonStyle(PillStyle(primary: false))
                    .help("wear any Mousecape .cape file")
            }

            if !model.capes.isEmpty {
                Text("on this mac").tight(20, .medium).padding(.top, 4)
                grid { ForEach(model.capes) { CapeCard(item: $0) } }
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("library").tight(20, .medium)
                if !model.library.isEmpty {
                    Text("\(model.library.count) packs").tight(13).foregroundStyle(DS.faint).monospacedDigit()
                }
            }
            .padding(.top, 4)

            if !model.library.isEmpty { FamilyChips() }

            switch (model.library.isEmpty, model.libraryState) {
            case (true, .failed):
                empty("(；´д｀)", "the library didn't load. check your connection.", button: "try again") { model.loadLibrary(force: true) }
            case (true, _):
                empty("( ˙꒳˙ )", "fetching the library…", button: nil, action: nil)
            default:
                if visible.isEmpty {
                    empty("(¬_¬)", "nothing matches that", button: nil, action: nil)
                } else {
                    grid { ForEach(visible) { PackCard(pack: $0) } }
                }
            }

            Text("every pack keeps its creator's open licence. the card shows who made it, and right-click opens the source.")
                .tight(12).foregroundStyle(DS.faint).padding(.top, 8)
        }
        .onAppear { model.loadLibrary() }
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { model.importCapes([url]) } }
                }
            }
            return true
        }
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(DS.link, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DS.link.opacity(0.05)))
                    .overlay(Text("drop a .cape to wear it").tight(16, .medium).foregroundStyle(DS.link))
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder func grid<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        if lazy { LazyVGrid(columns: columns, spacing: 22) { c() } }
        else { LazyVGrid(columns: columns, spacing: 22) { c() } }
    }

    func empty(_ face: String, _ text: String, button: String?, action: (() -> Void)?) -> some View {
        VStack(spacing: 10) {
            Text(face).tight(28).foregroundStyle(DS.faint)
            Text(text).tight(14).foregroundStyle(DS.sub)
            if let button, let action {
                Button(button, action: action).buttonStyle(PillStyle(primary: false, compact: true))
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 50)
    }
}

struct FamilyChips: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        FlowRow(spacing: 2, lineSpacing: 4) {
            chip(nil, "all", model.library.count)
            ForEach(model.families, id: \.self) { f in
                chip(f, f, model.library.filter { $0.family == f }.count)
            }
        }
    }

    func chip(_ f: String?, _ title: String, _ n: Int) -> some View {
        Button {
            withAnimation(DS.softSpring) { model.family = f; model.search = "" }
        } label: {
            HStack(spacing: 5) {
                Text(title.lowercased())
                Text("\(n)").foregroundStyle(DS.faint).monospacedDigit()
            }
            .tight(13, model.family == f ? .medium : .regular)
        }
        .buttonStyle(LinkStyle(active: model.family == f, color: DS.sub))
    }
}

// MARK: - Cards

struct PackCard: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var images = RemoteImages.shared
    let pack: PackEntry
    @State private var hover = false

    var installed: CapeItem? { model.installed(pack) }
    var active: Bool { installed.map { model.activeID == $0.id } ?? false }
    var loading: Bool { model.downloading.contains(pack.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            MacWindow(title: pack.name, highlighted: active, dark: pack.isDark) {
                ZStack {
                    PackBackdrop(dark: pack.isDark)
                    if let img = images.image(PackLibrary.url(pack.card ?? pack.preview)) {
                        Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .frame(maxWidth: 230, maxHeight: pack.card == nil ? 64 : 96)
                            .scaleEffect(hover ? 1.05 : 1)
                            .transition(.opacity)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    if loading {
                        Color.white.opacity(pack.isDark ? 0 : 0.5)
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(height: 118)
                .animation(DS.softSpring, value: images.images.count)
            }
            HStack(spacing: 6) {
                if active {
                    Circle().fill(DS.link).frame(width: 6, height: 6)
                    Text("wearing").tight(11.5, .medium).foregroundStyle(DS.link)
                } else {
                    Text("\(pack.author.lowercased()) · \(pack.license)").tight(11.5).foregroundStyle(DS.faint).lineLimit(1)
                }
                Spacer()
                if loading {
                    Text("downloading").tight(11.5, .medium).foregroundStyle(DS.sub)
                } else if hover && !active {
                    Text(installed == nil ? "click to get and wear" : "click to wear").tight(11.5, .medium).foregroundStyle(DS.link)
                        .transition(.opacity)
                } else if installed != nil && !active {
                    Image(systemName: "checkmark.circle.fill").font(.ui(11)).foregroundStyle(DS.faint).help("downloaded")
                }
            }
            .padding(.horizontal, 4)
        }
        .offset(y: hover ? -3 : 0)
        .shadow(color: .black.opacity(hover ? 0.08 : 0), radius: 18, y: 14)
        .animation(DS.spring, value: hover)
        .animation(DS.spring, value: active)
        .onHover { hover = $0 }
        .contentShape(Rectangle())
        .onTapGesture { model.wear(pack: pack) }
        .contextMenu {
            Button(installed == nil ? "get and wear" : "wear it") { model.wear(pack: pack) }
            if let u = URL(string: pack.source) { Link("open the source (\(pack.license))", destination: u) }
            if let item = installed {
                Divider()
                Button("remove the download", role: .destructive) { model.deleteCape(item) }
            }
        }
        .help("\(pack.name) by \(pack.author), \(pack.license)")
    }
}

/// A cape on this Mac, drawn from its own pictures.
struct CapeCard: View {
    @EnvironmentObject var model: AppModel
    let item: CapeItem
    @State private var hover = false

    var active: Bool { model.activeID == item.id }

    var body: some View {
        let cape = CapeCache.shared.cape(item.url)
        VStack(alignment: .leading, spacing: 7) {
            MacWindow(title: item.name.lowercased(), highlighted: active) {
                ZStack {
                    PackBackdrop(dark: false)
                    if let cape {
                        if hover && cape.isAnimated {
                            TimelineView(.animation(minimumInterval: 1.0 / 20)) { ctx in
                                CapeFigures(cape: cape, frame: Int(ctx.date.timeIntervalSinceReferenceDate * 20))
                            }
                        } else {
                            CapeFigures(cape: cape, frame: 0)
                        }
                    }
                }
                .frame(height: 118)
            }
            HStack(spacing: 6) {
                if active {
                    Circle().fill(DS.link).frame(width: 6, height: 6)
                    Text("wearing").tight(11.5, .medium).foregroundStyle(DS.link)
                } else {
                    Text(item.originTitle).tight(11.5).foregroundStyle(DS.faint)
                }
                Spacer()
                if let cape, hover {
                    Text("\(cape.roleCount) of 38 states").tight(11.5).foregroundStyle(DS.faint).transition(.opacity)
                }
            }
            .padding(.horizontal, 4)
        }
        .offset(y: hover ? -3 : 0)
        .shadow(color: .black.opacity(hover ? 0.08 : 0), radius: 18, y: 14)
        .animation(DS.spring, value: hover)
        .onHover { hover = $0 }
        .modifier(CapePointer(cape: cape))
        .contentShape(Rectangle())
        .onTapGesture { model.wear(item) }
        .contextMenu {
            Button("wear it") { model.wear(item) }
            Button("show in finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            if item.origin != .mousecape {
                Divider()
                Button("remove", role: .destructive) { model.deleteCape(item) }
            }
        }
    }
}

/// Hovering a cape card turns the pointer into that cape's arrow.
struct CapePointer: ViewModifier {
    let cape: CapeFile?
    func body(content: Content) -> some View {
        if let cape, let img = cape.image("arrow") {
            content.pointerStyle(.image(Image(nsImage: img), hotSpot: cape.hotspot("arrow")))
        } else {
            content
        }
    }
}

struct CapeFigures: View {
    let cape: CapeFile
    let frame: Int

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            sprite("arrow", 1.6)
            VStack(spacing: 10) { sprite("pointing", 1.0); sprite("ibeam", 1.0) }
            VStack(spacing: 10) { sprite("wait", 0.9); sprite("closed", 1.0) }
        }
    }

    @ViewBuilder func sprite(_ role: String, _ scale: CGFloat) -> some View {
        if let img = cape.image(role, frame: frame) {
            let k = scale * min(1.4, 30 / max(img.size.width, img.size.height))
            Image(nsImage: img).resizable().interpolation(.high).frame(width: img.size.width * k, height: img.size.height * k)
        }
    }
}

struct PackBackdrop: View {
    let dark: Bool
    var body: some View {
        if dark {
            ZStack {
                LinearGradient(colors: [Color(white: 0.1), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
                DotGrid(spacing: 14, color: .white.opacity(0.07))
            }
        } else {
            ZStack { Color.white; DotGrid(spacing: 14, color: .black.opacity(0.07)) }
        }
    }
}

/// Every state a cape has, grouped like the built-in looks.
struct CapeStatesBoard: View {
    let cape: CapeFile

    var body: some View {
        FlowRow(spacing: 22, lineSpacing: 14) {
            ForEach(RoleGroup.allCases) { group in
                VStack(alignment: .leading, spacing: 5) {
                    Text(group.title).tight(11, .medium).foregroundStyle(DS.faint)
                    FlowRow(spacing: 2, maxWidth: 680) {
                        ForEach(CursorRole.all.filter { $0.group == group }) { role in
                            CapeStateTile(cape: cape, role: role)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
    }
}

struct CapeStateTile: View {
    let cape: CapeFile
    let role: CursorRole
    @State private var hover = false

    var body: some View {
        let frames = cape.set(for: role)?.frameCount ?? 1
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(hover ? Color.black.opacity(0.045) : .clear)
            if cape.set(for: role) == nil {
                Image(systemName: "cursorarrow").font(.ui(16)).foregroundStyle(DS.faint.opacity(0.5)).help("\(role.title): uses the macOS cursor")
            } else if frames > 1 {
                TimelineView(.animation(minimumInterval: 1.0 / 24)) { ctx in
                    glyph(Int(ctx.date.timeIntervalSinceReferenceDate / max(0.02, cape.set(for: role)?.frameDuration ?? 0.05)))
                }
            } else {
                glyph(0)
            }
        }
        .frame(width: 50, height: 50)
        .scaleEffect(hover ? 1.08 : 1)
        .animation(DS.spring, value: hover)
        .onHover { hover = $0 }
        .help(role.title)
    }

    @ViewBuilder func glyph(_ f: Int) -> some View {
        if let img = cape.image(role.id, frame: f) {
            let k = min(1.5, 44 / max(img.size.width, img.size.height))
            Image(nsImage: img).resizable().interpolation(.high).frame(width: img.size.width * k, height: img.size.height * k)
        }
    }
}
