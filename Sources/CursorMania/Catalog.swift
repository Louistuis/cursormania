import Foundation

/// The built-in looks. Each one is a complete set: every cursor state is drawn
/// from the same style.
enum Catalog {
    static let themes: [CursorTheme] = build()

    private static func t(_ name: String, _ cat: ThemeCategory, _ make: (inout CursorStyle) -> Void) -> CursorTheme {
        var s = CursorStyle()
        make(&s)
        let id = cat.rawValue + "." + name.lowercased().replacingOccurrences(of: " ", with: "-")
        return CursorTheme(id: id, name: name, category: cat, style: s)
    }

    private static func build() -> [CursorTheme] {
        var all: [CursorTheme] = []

        // Essentials: quiet, Mac-like.
        all += [
            t("Graphite", .essentials) { _ in },
            t("Snow", .essentials) { $0.fill = [.white]; $0.outline = .black; $0.outlineWidth = 1.1 },
            t("Midnight", .essentials) { $0.fill = [RGBA(0x1c2a4a)]; $0.accent = RGBA(0x5e8bff) },
            t("Slate", .essentials) { $0.fill = [RGBA(0x5b6472)] },
            t("Ink", .essentials) { $0.shape = .sleek; $0.fill = [RGBA(0x111111)] },
            t("Paper", .essentials) { $0.shape = .sleek; $0.fill = [RGBA(0xfafafa)]; $0.outline = RGBA(0x1a1a1a); $0.outlineWidth = 1.1 },
            t("Espresso", .essentials) { $0.shape = .sleek; $0.fill = [RGBA(0x3b2a20)]; $0.outline = RGBA(0xf6efe7); $0.accent = RGBA(0xc8875a) },
            t("Dart", .essentials) { $0.shape = .dart; $0.fill = [RGBA(0x1d1d1f)] },
            t("Dart White", .essentials) { $0.shape = .dart; $0.fill = [.white]; $0.outline = RGBA(0x1d1d1f); $0.outlineWidth = 1.1 },
        ]

        // Color pop: one bright colour, white rim.
        let pops: [(String, UInt32)] = [("Tangerine", 0xff8a00), ("Lime", 0x7ed321), ("Bubblegum", 0xff5fa2), ("Ocean", 0x0a84ff),
                                        ("Grape", 0x8e44ff), ("Lemon", 0xffd60a), ("Cherry", 0xe5243b), ("Mint", 0x2fd6a3),
                                        ("Sky", 0x5ac8fa), ("Coral", 0xff6f61), ("Teal", 0x0fb5ae), ("Indigo", 0x4b4bf0)]
        for (i, p) in pops.enumerated() {
            all.append(t(p.0, .pop) {
                $0.shape = i.isMultiple(of: 2) ? .sleek : .classic
                $0.fill = [RGBA(p.1)]
                $0.accent = RGBA(p.1)
                if RGBA(p.1).luminance > 0.75 { $0.outline = RGBA(0x1d1d1f); $0.outlineWidth = 1.1 }
            })
        }

        // Gradients.
        let grads: [(String, [UInt32], Double)] = [
            ("Sunset", [0xffb347, 0xff5e62, 0xc33ea0], 90), ("Aurora", [0x43e97b, 0x38f9d7, 0x7f5cff], 120),
            ("Peach", [0xffd3a5, 0xfd6585], 90), ("Blue Hour", [0x5ee7ff, 0x2a5bff, 0x1b1f6b], 90),
            ("Lavender Haze", [0xe0c3fc, 0x8ec5fc], 60), ("Fire", [0xffe259, 0xff7a00, 0xe52d27], 90),
            ("Tropic", [0x00f5a0, 0x00d9f5], 90), ("Cotton Candy", [0xffc3e1, 0xa1c4fd], 45),
            ("Dusk", [0x41295a, 0x2f0743, 0xff6a88], 90), ("Lagoon", [0x0f2027, 0x2c9fa8, 0x9df0e0], 90),
        ]
        for (i, g) in grads.enumerated() {
            all.append(t(g.0, .gradient) {
                $0.shape = [.sleek, .classic, .dart][i % 3]
                $0.fill = g.1.map { RGBA($0) }
                $0.angle = g.2
                $0.accent = RGBA(g.1[g.1.count / 2])
                if $0.fill.allSatisfy({ $0.luminance > 0.7 }) { $0.outline = RGBA(0x2a2a2a); $0.outlineWidth = 1.0 }
            })
        }

        // Neon: dark core, coloured rim and glow.
        let neons: [(String, UInt32, UInt32?)] = [("Neon Cyan", 0x00f0ff, nil), ("Neon Pink", 0xff2bd6, nil), ("Neon Lime", 0xb6ff00, nil),
                                                  ("Neon Violet", 0x9d4dff, nil), ("Neon Orange", 0xff7b00, nil), ("Laser Red", 0xff1f3d, nil),
                                                  ("Synthwave", 0xff2bd6, 0x00e5ff), ("Electric", 0x2f6bff, 0x00f0ff)]
        for (i, n) in neons.enumerated() {
            all.append(t(n.0, .neon) {
                $0.shape = i.isMultiple(of: 2) ? .sleek : .classic
                $0.fill = [RGBA(0x0b0b14)]
                $0.outline = RGBA(n.1)
                $0.outlineWidth = 1.5
                $0.glow = RGBA(n.2 ?? n.1, 0.95)
                $0.glowRadius = 6
                $0.shadow = 0
                $0.accent = RGBA(n.1)
                if let second = n.2 { $0.fill = [RGBA(n.1, 0.9), RGBA(second, 0.9)]; $0.outline = RGBA(0x0b0b14); $0.outlineWidth = 1.2 }
            })
        }

        // Glass: see-through fill, bright rim, soft highlight.
        let glass: [(String, UInt32, Double)] = [("Frosted", 0xffffff, 0.42), ("Ice", 0xbfe9ff, 0.5), ("Rose Glass", 0xffb3c7, 0.5),
                                                 ("Smoke", 0x2b2b30, 0.55), ("Aqua", 0x4fd1ff, 0.55), ("Amber Glass", 0xffc061, 0.55)]
        for (i, g) in glass.enumerated() {
            all.append(t(g.0, .glass) {
                $0.shape = i.isMultiple(of: 2) ? .sleek : .dart
                $0.fill = [RGBA(g.1, g.2 + 0.2), RGBA(g.1, g.2 - 0.15)]
                $0.outline = g.1 == 0x2b2b30 ? RGBA(1, 1, 1, 0.85) : RGBA(0x1d1d1f, 0.55)
                $0.outlineWidth = 1.0
                $0.gloss = true
                $0.shadow = 0.28
                $0.accent = RGBA(g.1 == 0xffffff ? 0x0a84ff : g.1)
            })
        }

        // Metal: multi-stop gradients that read as polished.
        let metals: [(String, [UInt32])] = [("Gold", [0xfff1b8, 0xe6b84a, 0x9c6b12, 0xf5d77a]), ("Rose Gold", [0xffe0d6, 0xe8a598, 0xa9665a, 0xf3c2b5]),
                                            ("Silver", [0xffffff, 0xc9ccd1, 0x7c828a, 0xe8eaed]), ("Bronze", [0xf3c38b, 0xb87333, 0x6b3d17, 0xd8955a]),
                                            ("Titanium", [0xd9dcd6, 0x8a8f8c, 0x45494a, 0xb7bbb6]), ("Space Black", [0x5a5a5e, 0x2a2a2d, 0x0c0c0d, 0x3c3c40])]
        for (i, m) in metals.enumerated() {
            all.append(t(m.0, .metal) {
                $0.shape = i.isMultiple(of: 2) ? .classic : .sleek
                $0.fill = m.1.map { RGBA($0) }
                $0.angle = 70
                $0.gloss = true
                $0.outline = m.0 == "Space Black" ? RGBA(0xd0d0d0) : RGBA(0x2a2118, 0.9)
                $0.outlineWidth = 1.0
                $0.accent = RGBA(m.1[1])
            })
        }

        // Pixel art.
        all += [
            t("Classic Pixel", .pixel) { $0.shape = .pixel; $0.scale = 1.15 },
            t("Pixel Inverse", .pixel) { $0.shape = .pixel; $0.fill = [.white]; $0.outline = .black; $0.scale = 1.15 },
            t("Handheld", .pixel) { $0.shape = .pixel; $0.fill = [RGBA(0x8bac0f)]; $0.outline = RGBA(0x0f380f); $0.accent = RGBA(0x306230); $0.scale = 1.15 },
            t("Terminal", .pixel) { $0.shape = .pixel; $0.fill = [RGBA(0x00ff66)]; $0.outline = RGBA(0x001a0a); $0.accent = RGBA(0x00cc52); $0.scale = 1.15 },
            t("Amber CRT", .pixel) { $0.shape = .pixel; $0.fill = [RGBA(0xffb000)]; $0.outline = RGBA(0x2a1600); $0.accent = RGBA(0xff8800); $0.scale = 1.15 },
            t("Pixel Pink", .pixel) { $0.shape = .pixel; $0.fill = [RGBA(0xff77c8)]; $0.outline = RGBA(0x3a0026); $0.accent = RGBA(0xff3aa6); $0.scale = 1.15 },
            t("Pixel Sky", .pixel) { $0.shape = .pixel; $0.fill = [RGBA(0x7fd4ff), RGBA(0x2a6dff)]; $0.outline = RGBA(0x061433); $0.scale = 1.15 },
        ]

        // Dots, like the iPad pointer.
        all += [
            t("Dot Graphite", .dots) { $0.shape = .dot; $0.fill = [RGBA(0x1d1d1f, 0.85)]; $0.outline = RGBA(1, 1, 1, 0.9); $0.outlineWidth = 1.2 },
            t("Dot Snow", .dots) { $0.shape = .dot; $0.fill = [RGBA(1, 1, 1, 0.92)]; $0.outline = RGBA(0, 0, 0, 0.55); $0.outlineWidth = 1 },
            t("Dot Blue", .dots) { $0.shape = .dot; $0.fill = [RGBA(0x0a84ff)]; $0.outline = .white },
            t("Dot Glass", .dots) { $0.shape = .dot; $0.fill = [RGBA(1, 1, 1, 0.55), RGBA(1, 1, 1, 0.25)]; $0.outline = RGBA(0, 0, 0, 0.45); $0.outlineWidth = 0.9; $0.gloss = true },
            t("Halo", .dots) { $0.shape = .ring; $0.fill = [RGBA(0x1d1d1f)]; $0.outline = RGBA(1, 1, 1, 0.95); $0.outlineWidth = 1 },
            t("Halo Neon", .dots) { $0.shape = .ring; $0.fill = [RGBA(0x00f0ff)]; $0.outline = RGBA(0x001018); $0.glow = RGBA(0x00f0ff, 0.9); $0.shadow = 0; $0.accent = RGBA(0x00b8ff) },
            t("Dot Sunset", .dots) { $0.shape = .dot; $0.fill = [RGBA(0xffb347), RGBA(0xff5e62)]; $0.outline = .white },
        ]

        // Animated.
        all += [
            t("Rainbow", .animated) { $0.shape = .sleek; $0.fill = [RGBA(0xff3b6b), RGBA(0xffb02e)]; $0.motion = .hue },
            t("Disco", .animated) { $0.shape = .classic; $0.fill = [RGBA(0x0b0b14)]; $0.outline = RGBA(0xff2bd6); $0.glow = RGBA(0xff2bd6, 0.95); $0.shadow = 0; $0.outlineWidth = 1.5; $0.motion = .hue },
            t("Pulse Cyan", .animated) { $0.shape = .sleek; $0.fill = [RGBA(0x0b0b14)]; $0.outline = RGBA(0x00f0ff); $0.glow = RGBA(0x00f0ff); $0.glowRadius = 6; $0.shadow = 0; $0.outlineWidth = 1.5; $0.motion = .pulse },
            t("Pulse Magenta", .animated) { $0.shape = .dart; $0.fill = [RGBA(0x1a0016)]; $0.outline = RGBA(0xff4fd8); $0.glow = RGBA(0xff4fd8); $0.glowRadius = 6; $0.shadow = 0; $0.outlineWidth = 1.5; $0.motion = .pulse },
            t("Shimmer Gold", .animated) { $0.shape = .classic; $0.fill = [RGBA(0xfff1b8), RGBA(0xe6b84a), RGBA(0x9c6b12)]; $0.outline = RGBA(0x2a2118, 0.9); $0.outlineWidth = 1; $0.motion = .shimmer },
            t("Shimmer Silver", .animated) { $0.shape = .sleek; $0.fill = [RGBA(0xffffff), RGBA(0xb9bdc4), RGBA(0x6e747c)]; $0.outline = RGBA(0x1d1d1f, 0.8); $0.outlineWidth = 1; $0.motion = .shimmer },
            t("Breathing Mint", .animated) { $0.shape = .sleek; $0.fill = [RGBA(0x2fd6a3)]; $0.motion = .breathe; $0.accent = RGBA(0x2fd6a3) },
            t("Rainbow Dot", .animated) { $0.shape = .dot; $0.fill = [RGBA(0xff3b6b), RGBA(0xffb02e)]; $0.motion = .hue },
            t("Rainbow Pixel", .animated) { $0.shape = .pixel; $0.fill = [RGBA(0xff3b6b)]; $0.motion = .hue; $0.scale = 1.15 },
        ]

        all += more()
        all += fresh()

        // Big and bold, for visibility.
        all += [
            t("XL Black", .bold) { $0.scale = 1.6; $0.outlineWidth = 1.5 },
            t("XL White", .bold) { $0.scale = 1.6; $0.fill = [.white]; $0.outline = .black; $0.outlineWidth = 1.4 },
            t("XL Hi-Vis", .bold) { $0.scale = 1.6; $0.shape = .sleek; $0.fill = [RGBA(0xffe600)]; $0.outline = .black; $0.outlineWidth = 1.6; $0.accent = RGBA(0xff7a00) },
            t("XL Magenta", .bold) { $0.scale = 1.6; $0.shape = .sleek; $0.fill = [RGBA(0xff1fa8)]; $0.outline = .white; $0.outlineWidth = 1.5 },
            t("XL Cyan", .bold) { $0.scale = 1.6; $0.fill = [RGBA(0x00d7ff)]; $0.outline = .black; $0.outlineWidth = 1.5 },
            t("XXL Black", .bold) { $0.scale = 2.1; $0.outlineWidth = 1.5 },
        ]
        return all
    }

    /// Palettes shared with the maker, so what you can build matches what ships.
    static let colors: [(String, UInt32)] = [
        ("Ruby", 0xe0115f), ("Cherry", 0xe5243b), ("Tomato", 0xff4b3e), ("Coral", 0xff6f61), ("Tangerine", 0xff8a00),
        ("Apricot", 0xffa94d), ("Marigold", 0xffc107), ("Lemon", 0xffd60a), ("Chartreuse", 0xc6f000), ("Lime", 0x7ed321),
        ("Kelly", 0x2fbf4a), ("Emerald", 0x0fa968), ("Mint", 0x2fd6a3), ("Teal", 0x0fb5ae), ("Turquoise", 0x22d3ee),
        ("Sky", 0x5ac8fa), ("Azure", 0x1e90ff), ("Ocean", 0x0a84ff), ("Cobalt", 0x0047ab), ("Navy", 0x1b2a6b),
        ("Indigo", 0x4b4bf0), ("Violet", 0x7f3cff), ("Grape", 0x8e44ff), ("Orchid", 0xc061e0), ("Magenta", 0xff1fa8),
        ("Bubblegum", 0xff5fa2), ("Rose", 0xff8fab), ("Wine", 0x7b1e3a), ("Chocolate", 0x5c3a21), ("Caramel", 0xc68642),
        ("Sand", 0xd8c3a5), ("Olive", 0x7a7d2c), ("Forest", 0x1f5c3b), ("Ash", 0x8e8e93), ("Charcoal", 0x2c2c2e), ("Ivory", 0xfffbf0),
    ]

    static let pastels: [(String, UInt32)] = [
        ("Blush", 0xffc8dd), ("Peach Milk", 0xffd6c2), ("Butter", 0xfff3b0), ("Pistachio", 0xd4f0c0), ("Seafoam", 0xb8f2e6),
        ("Baby Blue", 0xbde0fe), ("Periwinkle", 0xc3c7ff), ("Lilac", 0xe0c3fc), ("Cotton", 0xf8d7f0), ("Fog", 0xdfe3ea),
        ("Melon", 0xffb5a7), ("Matcha", 0xc9e4a6), ("Lavender", 0xd7c9ff), ("Powder", 0xcde7f0), ("Shell", 0xfbe4d8), ("Mist", 0xe8f4f2),
    ]

    static let gradients: [(String, [UInt32])] = [
        ("Sunset", [0xffb347, 0xff5e62, 0xc33ea0]), ("Aurora", [0x43e97b, 0x38f9d7, 0x7f5cff]), ("Peach", [0xffd3a5, 0xfd6585]),
        ("Blue Hour", [0x5ee7ff, 0x2a5bff, 0x1b1f6b]), ("Fire", [0xffe259, 0xff7a00, 0xe52d27]), ("Tropic", [0x00f5a0, 0x00d9f5]),
        ("Cotton Candy", [0xffc3e1, 0xa1c4fd]), ("Dusk", [0x41295a, 0xff6a88]), ("Lagoon", [0x0f2027, 0x2c9fa8, 0x9df0e0]),
        ("Mango", [0xffe000, 0xff6a00]), ("Berry", [0x8e2de2, 0xff0080]), ("Ocean Deep", [0x2e3192, 0x1bffff]),
        ("Grapefruit", [0xff9a9e, 0xfad0c4]), ("Forest Mist", [0x134e5e, 0x71b280]), ("Candy Cane", [0xff4b5c, 0xffffff]),
        ("Galaxy", [0x0f0c29, 0x302b63, 0xc471ed]),
    ]

    private static func more() -> [CursorTheme] {
        var all: [CursorTheme] = []
        let bodies: [ArrowShape] = [.round, .chunky, .sleek, .needle, .triangle, .pin, .classic, .dart]

        // Shapes: every body, in a few signature colourways.
        let showcase: [(String, UInt32, RGBA)] = [("Ink", 0x161618, .white), ("Snow", 0xffffff, RGBA(0x1d1d1f)), ("Azure", 0x1e90ff, .white), ("Coral", 0xff6f61, .white)]
        for body in [ArrowShape.round, .chunky, .needle, .triangle, .pin] {
            for (cname, hex, rim) in showcase {
                all.append(t("\(body.title.capitalized) \(cname)", .shapes) {
                    $0.shape = body; $0.fill = [RGBA(hex)]; $0.outline = rim
                    $0.outlineWidth = hex == 0xffffff ? 1.1 : 1.3; $0.accent = hex == 0xffffff || hex == 0x161618 ? RGBA(0x0a84ff) : RGBA(hex)
                })
            }
        }

        // Spectrum: a full wheel of solid colours on soft and chunky bodies.
        for (i, c) in colors.enumerated() {
            all.append(t(c.0, .spectrum) {
                $0.shape = bodies[i % 3]
                $0.fill = [RGBA(c.1)]
                $0.accent = RGBA(c.1)
                if RGBA(c.1).luminance > 0.72 { $0.outline = RGBA(0x1d1d1f); $0.outlineWidth = 1.1 }
            })
        }

        // Pastel: soft fills with a tinted rim instead of black.
        for (i, c) in pastels.enumerated() {
            all.append(t(c.0, .pastel) {
                $0.shape = [ArrowShape.round, .pin, .sleek, .triangle][i % 4]
                $0.fill = [RGBA(c.1)]
                $0.outline = RGBA(c.1).mix(.black, 0.62)
                $0.outlineWidth = 1.1
                $0.shadow = 0.25
                $0.accent = RGBA(c.1).mix(.black, 0.3)
            })
        }

        // Aqua: bevelled candy, lit from the top left.
        let aquas: [(String, [UInt32])] = [("Aqua Blue", [0x9fd3ff, 0x2a86ff]), ("Aqua Graphite", [0xd6d9de, 0x6b717c]), ("Aqua Lime", [0xd9ff9b, 0x5bc21a]),
                                           ("Aqua Tangerine", [0xffd59b, 0xff7a00]), ("Aqua Grape", [0xd9b8ff, 0x7b2cff]), ("Aqua Strawberry", [0xffb3c1, 0xff2d55]),
                                           ("Aqua Mint", [0xbdfbe6, 0x16c79a]), ("Aqua Lemon", [0xfff6a8, 0xf5c400]), ("Aqua Sky", [0xc9f1ff, 0x22aee8]),
                                           ("Aqua Rose", [0xffd6e6, 0xf06ba8]), ("Aqua Smoke", [0x8a8f98, 0x26292e]), ("Aqua Pearl", [0xffffff, 0xd8dde6])]
        for (i, a) in aquas.enumerated() {
            all.append(t(a.0, .aqua) {
                $0.shape = [ArrowShape.round, .chunky, .pin][i % 3]
                $0.fill = a.1.map { RGBA($0) }
                $0.finish = .bevel
                $0.outline = RGBA(a.1[1]).mix(.black, 0.55)
                $0.outlineWidth = 1.0
                $0.accent = RGBA(a.1[1])
            })
        }

        // Chrome and holo foil.
        let chromes: [(String, UInt32)] = [("Chrome", 0xc8ccd2), ("Gold Chrome", 0xe6b84a), ("Rose Chrome", 0xe8a598), ("Blue Chrome", 0x6aa8ff),
                                           ("Black Chrome", 0x3a3d42), ("Green Chrome", 0x4cd38a), ("Purple Chrome", 0xa784ff)]
        for (i, c) in chromes.enumerated() {
            all.append(t(c.0, .chrome) {
                $0.shape = [ArrowShape.sleek, .classic, .chunky, .needle][i % 4]
                $0.fill = [RGBA(c.1)]
                $0.finish = .chrome
                $0.outline = RGBA(c.1).mix(.black, 0.7)
                $0.outlineWidth = 0.9
                $0.accent = RGBA(c.1).mix(.black, 0.2)
            })
        }
        let holos: [(String, UInt32, ArrowShape)] = [("Holo", 0xf4f4ff, .sleek), ("Holo Pearl", 0xffffff, .round), ("Holo Night", 0x22223a, .classic),
                                                     ("Holo Pin", 0xf4f4ff, .pin), ("Holo Dot", 0xf4f4ff, .dot), ("Holo Shift", 0xf4f4ff, .chunky)]
        for h in holos {
            all.append(t(h.0, .chrome) {
                $0.shape = h.2
                $0.fill = [RGBA(h.1)]
                $0.finish = .holo
                $0.outline = h.1 == 0x22223a ? RGBA(0xd8d8ff) : RGBA(0x3a3a55, 0.85)
                $0.outlineWidth = 1.0
                $0.accent = RGBA(0xb06bff)
                if h.0 == "Holo Shift" { $0.motion = .hue }
            })
        }

        // Patterns.
        let patterns: [(String, Finish, [UInt32], RGBA)] = [
            ("Candy Stripe", .stripes, [0xff4b5c], .white), ("Mint Stripe", .stripes, [0x2fd6a3], .white), ("Navy Stripe", .stripes, [0x1b2a6b], .white),
            ("Sunny Stripe", .stripes, [0xffd60a], RGBA(0x1d1d1f)), ("Zebra", .stripes, [0xffffff], RGBA(0x1d1d1f)),
            ("Polka Red", .dots, [0xe5243b], .white), ("Polka Blue", .dots, [0x1e90ff], .white), ("Polka Pink", .dots, [0xff8fab], .white),
            ("Polka Black", .dots, [0x161618], .white), ("Polka Cream", .dots, [0xfff3d6], RGBA(0x3b2a20)),
            ("Checker", .checker, [0xffffff], RGBA(0x1d1d1f)), ("Racing", .checker, [0x161618], .white), ("Picnic", .checker, [0xe5243b], .white),
            ("Lime Check", .checker, [0x7ed321], .white),
            ("Carbon", .carbon, [0x2a2a2e], RGBA(0xd0d0d0)), ("Carbon Red", .carbon, [0x8a1020], .white), ("Carbon Blue", .carbon, [0x14306b], .white),
            ("Carbon Gold", .carbon, [0x7a5a12], RGBA(0xffe9a8)),
            ("Rainbow Stripe", .stripes, [0xff3b6b, 0xffb02e, 0x2fd6a3, 0x1e90ff, 0x8e44ff], .white),
            ("Galaxy Dots", .dots, [0x0f0c29, 0x302b63, 0xc471ed], .white),
        ]
        for (i, p) in patterns.enumerated() {
            all.append(t(p.0, .pattern) {
                $0.shape = [ArrowShape.chunky, .round, .classic, .pin][i % 4]
                $0.fill = p.2.map { RGBA($0) }
                $0.angle = 120
                $0.finish = p.1
                $0.outline = p.3
                $0.outlineWidth = 1.2
                $0.accent = RGBA(p.2[0])
            })
        }

        // Glitter.
        let glitters: [(String, [UInt32], RGBA)] = [("Disco Silver", [0xb9bdc4, 0x5d636c], RGBA(0x1d1d1f)), ("Party Gold", [0xffe082, 0xc8901a], RGBA(0x3a2a08)),
                                                    ("Pink Fizz", [0xff7ac6, 0xc2187a], .white), ("Night Sky", [0x0f0c29, 0x302b63], .white),
                                                    ("Mermaid", [0x2fd6c7, 0x6b4bff], .white), ("Ruby Slipper", [0xff2d55, 0x8a0020], .white),
                                                    ("Emerald City", [0x34e08a, 0x0b6b3a], .white), ("Champagne", [0xfff1d6, 0xd8b98a], RGBA(0x3a2a08)),
                                                    ("Cosmic", [0x7f5cff, 0x00d4ff], .white), ("Frost Glitter", [0xe6f7ff, 0x9ad7ff], RGBA(0x10324a))]
        for (i, g) in glitters.enumerated() {
            all.append(t(g.0, .sparkle) {
                $0.shape = [ArrowShape.sleek, .round, .chunky, .pin, .dart][i % 5]
                $0.fill = g.1.map { RGBA($0) }
                $0.finish = .glitter
                $0.outline = g.2
                $0.outlineWidth = 1.1
                $0.accent = RGBA(g.1[0])
                if i.isMultiple(of: 3) { $0.motion = .breathe }
            })
        }

        // Outline only.
        let outlines: [(String, UInt32)] = [("Line White", 0xffffff), ("Line Black", 0x161618), ("Line Blue", 0x1e90ff), ("Line Pink", 0xff3aa6),
                                            ("Line Lime", 0x9be22d), ("Line Orange", 0xff8a00), ("Line Violet", 0x8e44ff), ("Line Red", 0xff2d2d)]
        for (i, o) in outlines.enumerated() {
            all.append(t(o.0, .outline) {
                $0.shape = [ArrowShape.sleek, .classic, .round, .triangle][i % 4]
                $0.fill = [RGBA(o.1)]
                $0.finish = .hollow
                $0.outline = o.1 == 0xffffff ? RGBA(0x1d1d1f, 0.9) : .white
                $0.outlineWidth = 1.0
                $0.accent = RGBA(o.1 == 0xffffff ? 0x0a84ff : o.1)
            })
        }

        // More gradients on fresh bodies.
        for (i, g) in gradients.suffix(6).enumerated() {
            all.append(t(g.0, .gradient) {
                $0.shape = [ArrowShape.pin, .chunky, .needle, .round, .triangle, .sleek][i]
                $0.fill = g.1.map { RGBA($0) }
                $0.angle = 100
                $0.accent = RGBA(g.1[0])
                if $0.fill.allSatisfy({ $0.luminance > 0.7 }) { $0.outline = RGBA(0x2a2a2a); $0.outlineWidth = 1.0 }
            })
        }
        return all
    }

    // MARK: - New bodies, materials and form factors

    /// A look from a body, fill and finish, with readable defaults for rim, accent and badges.
    private static func L(_ name: String, _ cat: ThemeCategory, _ shape: ArrowShape, _ fill: [UInt32], _ finish: Finish = .flat,
                          _ more: (inout CursorStyle) -> Void = { _ in }) -> CursorTheme {
        t(name, cat) { s in
            s.shape = shape
            s.fill = fill.map { RGBA($0) }
            s.finish = finish
            let lum = s.fill.map(\.luminance).reduce(0, +) / Double(s.fill.count)
            s.accent = lum > 0.9 || lum < 0.14 ? RGBA(0x0a84ff) : (lum > 0.75 ? s.fill[0].mix(.black, 0.4) : s.fill[s.fill.count / 2])
            if lum > 0.72 { s.outline = RGBA(0x1d1d1f); s.outlineWidth = 1.1 }
            switch finish {
            case .frost:
                s.outline = lum < 0.3 ? RGBA(1, 1, 1, 0.85) : RGBA(0x1d1d1f, 0.5)
                s.outlineWidth = 1.0; s.shadow = 0.26
            case .neon:
                s.outline = RGBA(0x0b0b14); s.outlineWidth = 1.0
                s.glow = RGBA(fill[0], 0.8); s.glowRadius = 4.5; s.shadow = 0
            case .foil, .brushed, .pearl, .marble:
                if lum > 0.5 { s.outline = s.fill[0].mix(.black, 0.72); s.outlineWidth = 1.0 }
            case .wood:
                s.outline = s.fill.last!.mix(.black, 0.7); s.outlineWidth = 1.1
            case .halftone:
                s.outline = RGBA(0x161618); s.outlineWidth = 1.2
            default: break
            }
            more(&s)
        }
    }

    private static func glow(_ s: inout CursorStyle, _ hex: UInt32, _ r: Double = 6) {
        s.glow = RGBA(hex, 0.95); s.glowRadius = r; s.shadow = 0
    }

    private static func fresh() -> [CursorTheme] {
        var all: [CursorTheme] = []

        // Modern: the tahoe and swoosh bodies, leaning, slimmer, rounder.
        all += [
            L("tahoe", .modern, .tahoe, [0x1d1d1f]),
            L("tahoe snow", .modern, .tahoe, [0xffffff]),
            L("tahoe blue", .modern, .tahoe, [0x0a84ff]),
            L("tahoe sand", .modern, .tahoe, [0xd8c3a5]) { $0.outline = RGBA(0x3b2a20); $0.outlineWidth = 1.1 },
            L("swoosh", .modern, .swoosh, [0x161618]),
            L("swoosh white", .modern, .swoosh, [0xffffff]),
            L("lean", .modern, .classic, [0x1d1d1f]) { $0.tilt = -18 },
            L("lean white", .modern, .classic, [0xffffff]) { $0.tilt = -18 },
            L("diagonal", .modern, .sleek, [0x111111]) { $0.tilt = -30 },
            L("upright", .modern, .tahoe, [0x2c2c2e]) { $0.tilt = 8 },
            L("soft corner", .modern, .classic, [0x2c2c2e]) { $0.corners = 0.8 },
            L("squircle", .modern, .tahoe, [0xf5f5f7]) { $0.corners = 1 },
            L("slim", .modern, .round, [0x111111]) { $0.width = 0.82; $0.length = 1.12 },
            L("wide", .modern, .chunky, [0x3a3a3c]) { $0.width = 1.15; $0.length = 0.9 },
            L("pressed", .modern, .tahoe, [0x3a3a3c]) { $0.inset = 0.7 },
            L("studio", .modern, .swoosh, [0x48484a, 0x111111]) { $0.gloss = true },
            L("double line", .modern, .classic, [0x111111]) { $0.rim2 = RGBA(0x111111); $0.rim2Width = 1.0 },
            L("blade", .modern, .blade, [0x161618]),
            L("blade white", .modern, .blade, [0xffffff]),
        ]

        // Fun bodies: one signature look for every new silhouette.
        all += [
            L("heart red", .bodies, .heart, [0xff2d55]),
            L("heart blush", .bodies, .heart, [0xffc8dd]) { $0.outline = RGBA(0xb0476e); $0.outlineWidth = 1.1 },
            L("star gold", .bodies, .star, [0xfff1b8, 0xe6b84a]) { $0.outline = RGBA(0x5c3a08); $0.outlineWidth = 1.1; $0.gloss = true },
            L("star blue", .bodies, .star, [0x1e90ff]),
            L("drop aqua", .bodies, .drop, [0x7fdcff, 0x0a84ff]) { $0.gloss = true },
            L("drop ink", .bodies, .drop, [0x161618]),
            L("gem ruby", .bodies, .gem, [0xe0115f]),
            L("gem emerald", .bodies, .gem, [0x0fa968]),
            L("gem sapphire", .bodies, .gem, [0x1e4fd8]),
            L("bubble", .bodies, .bubble, [0xffffff]),
            L("bubble blue", .bodies, .bubble, [0x0a84ff]),
            L("quill", .bodies, .feather, [0xfffbf0]) { $0.outline = RGBA(0x2a2118) },
            L("quill ink", .bodies, .feather, [0x1b2a6b]),
            L("plane", .bodies, .plane, [0xffffff]),
            L("plane sky", .bodies, .plane, [0x5ac8fa]),
            L("rocket", .bodies, .rocket, [0xf2f2f7]) { $0.accent = RGBA(0xe5243b) },
            L("rocket red", .bodies, .rocket, [0xe5243b]),
            L("ghost", .bodies, .ghost, [0xffffff]),
            L("kite", .bodies, .kite, [0xff6f61, 0xffc107]),
            L("block", .bodies, .block, [0x1e90ff]) { $0.depth = 2.2 },
        ]

        // Frosted glass.
        all += [
            L("frost", .frosted, .tahoe, [0xffffff], .frost),
            L("frost blue", .frosted, .tahoe, [0x5ac8fa], .frost),
            L("frost pink", .frosted, .round, [0xff8fab], .frost),
            L("frost mint", .frosted, .swoosh, [0x2fd6a3], .frost),
            L("frost lilac", .frosted, .sleek, [0xc3a2ff], .frost),
            L("frost smoke", .frosted, .tahoe, [0x2c2c2e], .frost),
            L("frost amber", .frosted, .chunky, [0xffc061], .frost),
            L("frost drop", .frosted, .drop, [0x9ad7ff], .frost),
            L("frost dot", .frosted, .dot, [0xffffff], .frost),
            L("frost ring", .frosted, .ring, [0xbfe9ff], .frost),
            L("ice crystal", .frosted, .gem, [0xbfe9ff], .frost),
            L("frost bubble", .frosted, .bubble, [0xe0c3fc], .frost),
            L("frost heart", .frosted, .heart, [0xff8fab], .frost),
            L("frost plane", .frosted, .plane, [0xd0f0ff], .frost),
        ]

        // Candy: translucent jelly.
        all += [
            L("gummy red", .candy, .round, [0xff2d55], .jelly),
            L("gummy orange", .candy, .round, [0xff8a00], .jelly),
            L("gummy lemon", .candy, .round, [0xffd60a], .jelly) { $0.outline = RGBA(0x7a5a00); $0.outlineWidth = 1.1 },
            L("gummy lime", .candy, .round, [0x7ed321], .jelly),
            L("gummy blue", .candy, .round, [0x1e90ff], .jelly),
            L("gummy grape", .candy, .round, [0x8e44ff], .jelly),
            L("gummy pink", .candy, .round, [0xff5fa2], .jelly),
            L("jelly bean", .candy, .pin, [0xff6f61], .jelly),
            L("lollipop", .candy, .dot, [0xff5fa2, 0xffd60a], .jelly),
            L("candy heart", .candy, .heart, [0xff4b5c], .jelly),
            L("candy star", .candy, .star, [0xffc107], .jelly),
            L("bubblegum", .candy, .bubble, [0xff8fab], .jelly),
            L("sour apple", .candy, .gem, [0x9be22d], .jelly),
            L("cola", .candy, .drop, [0x8a3b12], .jelly),
            L("peppermint", .candy, .ring, [0xff4b5c], .stripes) { $0.outline = .white },
            L("rock candy", .candy, .gem, [0xffc3e1, 0xa1c4fd], .foil),
            L("taffy", .candy, .chunky, [0xffb5a7], .pearl),
        ]

        // Luxury: foil, brushed metal, pearl and stone.
        all += [
            L("gold leaf", .luxury, .tahoe, [0xe6b84a], .foil),
            L("rose gold leaf", .luxury, .round, [0xe8a598], .foil),
            L("silver leaf", .luxury, .sleek, [0xc9ccd1], .foil),
            L("brushed steel", .luxury, .tahoe, [0xb9bdc4], .brushed),
            L("brushed gold", .luxury, .classic, [0xe6b84a], .brushed),
            L("brushed titanium", .luxury, .swoosh, [0x8a8f8c], .brushed),
            L("brushed black", .luxury, .tahoe, [0x3a3a3c], .brushed),
            L("pearl", .luxury, .round, [0xffffff], .pearl),
            L("pink pearl", .luxury, .drop, [0xffc8dd], .pearl),
            L("carrara", .luxury, .tahoe, [0xf4f2ee, 0x7c828a], .marble),
            L("nero", .luxury, .tahoe, [0x1d1d1f, 0xf5f5f7], .marble),
            L("verde", .luxury, .classic, [0x1f5c3b, 0xd8f0e0], .marble),
            L("onyx gold", .luxury, .swoosh, [0x161618, 0xe6b84a], .marble) { $0.outline = RGBA(0xe6b84a) },
            L("rose marble", .luxury, .round, [0xfbe4d8, 0xc0806a], .marble),
            L("gilded gem", .luxury, .gem, [0xe6b84a], .foil),
            L("diamond", .luxury, .gem, [0xe8f6ff], .frost) { $0.outline = RGBA(0x1d1d1f, 0.75); $0.motion = .glint },
            L("crown star", .luxury, .star, [0xf5d77a], .foil),
            L("velvet", .luxury, .tahoe, [0x7b1e3a, 0x3a0a1c]) { $0.inset = 0.75; $0.outline = RGBA(0xf3c2b5) },
            L("emerald cut", .luxury, .gem, [0x4cd38a], .chrome),
        ]

        // Textures: wood, denim, halftone.
        all += [
            L("oak", .textures, .tahoe, [0xc68642], .wood),
            L("walnut", .textures, .classic, [0x7a4a2a, 0x3e2414], .wood) { $0.outline = RGBA(0xf6efe7) },
            L("maple", .textures, .round, [0xe8c39a, 0xb07a48], .wood),
            L("birch", .textures, .sleek, [0xf2e6d0, 0xc9b28a], .wood),
            L("cherry wood", .textures, .swoosh, [0xa0482a, 0x5c2412], .wood) { $0.outline = RGBA(0xfff1e6) },
            L("ebony", .textures, .tahoe, [0x3a2e28, 0x0f0a08], .wood) { $0.outline = RGBA(0xf6efe7) },
            L("denim", .textures, .tahoe, [0x2b4a7a], .denim),
            L("light wash", .textures, .round, [0x7a9cc6], .denim),
            L("black denim", .textures, .classic, [0x2a2a2e], .denim),
            L("pink denim", .textures, .chunky, [0xe58fb0], .denim),
            L("linen", .textures, .sleek, [0xe9e2d0], .denim),
            L("pop art", .textures, .tahoe, [0xffd60a, 0xe5243b], .halftone),
            L("comic blue", .textures, .classic, [0x5ac8fa, 0x0047ab], .halftone),
            L("newsprint", .textures, .round, [0xf4efe6, 0x1d1d1f], .halftone),
            L("pop pink", .textures, .swoosh, [0xff8fab, 0x7f3cff], .halftone),
            L("wood block", .textures, .block, [0xd09a5a], .wood) { $0.depth = 1.8 },
            L("denim heart", .textures, .heart, [0x2b4a7a], .denim),
        ]

        // Y2K: shiny, bubbly, a bit much on purpose.
        all += [
            L("cyber chrome", .y2k, .swoosh, [0xb0c4ff], .chrome) { $0.rim2 = RGBA(0x00e5ff); $0.rim2Width = 0.9 },
            L("butterfly", .y2k, .heart, [0xffc8dd], .pearl) { $0.rim2 = RGBA(0xff5fa2); $0.rim2Width = 0.9 },
            L("bubble pop", .y2k, .bubble, [0x9ad7ff, 0xff8fab], .jelly),
            L("glitter phone", .y2k, .star, [0xff7ac6, 0xc2187a], .glitter) { $0.outline = .white },
            L("holo star", .y2k, .star, [0xf4f4ff], .holo) { $0.outline = RGBA(0x3a3a55, 0.85); $0.outlineWidth = 1.0 },
            L("holo heart", .y2k, .heart, [0xf4f4ff], .holo) { $0.outline = RGBA(0x3a3a55, 0.85); $0.outlineWidth = 1.0 },
            L("frosted tips", .y2k, .blade, [0x9ad7ff], .frost),
            L("lip gloss", .y2k, .heart, [0xff5fa2], .jelly) { $0.motion = .glint },
            L("baby pink", .y2k, .round, [0xffc8dd]) { $0.outline = .white; $0.outlineWidth = 1.2; $0.rim2 = RGBA(0xff5fa2); $0.rim2Width = 1.0 },
            L("aqua blob", .y2k, .drop, [0x22d3ee], .jelly),
            L("cyber", .y2k, .swoosh, [0x00f0ff, 0xff2bd6], .neon),
            L("clear grape", .y2k, .swoosh, [0xb388ff], .frost),
            L("silver star", .y2k, .star, [0xc8ccd2], .chrome) { $0.outline = RGBA(0x2a2d33); $0.outlineWidth = 0.9; $0.motion = .glint },
            L("flip phone", .y2k, .bubble, [0xc0c8d8], .brushed),
            L("dial up", .y2k, .plane, [0x5ac8fa, 0x1e3a8a], .halftone),
            L("sparkle heart", .y2k, .heart, [0xffb3c1, 0xff2d55], .glitter) { $0.motion = .glint; $0.outline = .white },
        ]

        // Retro: beige boxes, diners and records.
        all += [
            L("platinum", .retro, .classic, [0xe3e3e3, 0xb4b4b4], .bevel) { $0.outline = RGBA(0x2a2a2a); $0.outlineWidth = 1.0 },
            L("beige box", .retro, .chunky, [0xefe6cf, 0xcdbf9c], .bevel) { $0.outline = RGBA(0x5c4a32); $0.outlineWidth = 1.0 },
            L("teal tower", .retro, .classic, [0x2ab3b3, 0x007070], .bevel) { $0.outline = RGBA(0x002a2a); $0.outlineWidth = 1.0 },
            L("diner", .retro, .tahoe, [0xffffff], .checker) { $0.outline = RGBA(0xe5243b); $0.outlineWidth = 1.4 },
            L("vinyl", .retro, .ring, [0x161618]) { $0.gloss = true; $0.rim2 = RGBA(0xff4b5c); $0.rim2Width = 0.8 },
            L("cassette", .retro, .block, [0xff8a00], .stripes) { $0.depth = 1.6; $0.outline = RGBA(0x2a1600) },
            L("groovy", .retro, .swoosh, [0xff8a00, 0xffc107, 0xc33ea0]) { $0.angle = 0 },
            L("avocado", .retro, .round, [0x7a7d2c]) { $0.outline = RGBA(0xf6efe7) },
            L("mustard", .retro, .chunky, [0xd4a017]) { $0.outline = RGBA(0x3b2a08); $0.outlineWidth = 1.1 },
            L("film noir", .retro, .tahoe, [0x3a3a3c, 0x000000]) { $0.inset = 0.5 },
            L("newsreel", .retro, .classic, [0xe8e2d0, 0x2a2a2a], .halftone),
            L("jukebox", .retro, .tahoe, [0xff4b5c, 0xffc107], .neon),
            L("typewriter", .retro, .block, [0x3a3a3c], .brushed) { $0.depth = 1.6; $0.outline = .white },
            L("pastel 80s", .retro, .plane, [0xff8fab, 0x5ac8fa]),
            L("neon motel", .retro, .kite, [0xff2bd6], .neon),
            L("polaroid", .retro, .bubble, [0xfaf8f2]) { $0.inset = 0.3 },
        ]

        // Gamer: sharp bodies, rgb and glow.
        all += [
            L("rgb", .gamer, .tahoe, [0x0b0b14]) { $0.motion = .rim; $0.outlineWidth = 1.5; glow(&$0, 0xff2bd6, 5) },
            L("rgb blade", .gamer, .blade, [0x0b0b14]) { $0.motion = .rim; $0.outlineWidth = 1.5; glow(&$0, 0x00f0ff, 5) },
            L("toxic", .gamer, .blade, [0x0b0b14]) { $0.outline = RGBA(0x9be22d); $0.outlineWidth = 1.5; glow(&$0, 0x9be22d) },
            L("plasma", .gamer, .swoosh, [0xff2bd6, 0x2f6bff], .neon),
            L("sniper", .gamer, .needle, [0xff1f3d]) { $0.outline = RGBA(0x0b0b14); $0.outlineWidth = 1.2 },
            L("carbon blade", .gamer, .blade, [0x2a2a2e], .carbon) { $0.outline = RGBA(0xff1f3d); $0.outlineWidth = 1.3 },
            L("stealth", .gamer, .kite, [0x1d1d1f]) { $0.outline = RGBA(0xa8a8b0); $0.inset = 0.6 },
            L("energy", .gamer, .swoosh, [0x0b0b14]) { $0.outline = RGBA(0x00f0ff); $0.outlineWidth = 1.5; $0.motion = .pulse; glow(&$0, 0x00f0ff) },
            L("lava", .gamer, .swoosh, [0xffe259, 0xff7a00, 0xe52d27]) { $0.outline = RGBA(0x2a0600); $0.outlineWidth = 1.1; glow(&$0, 0xff5a00, 5) },
            L("frost blade", .gamer, .blade, [0x9ad7ff], .frost) { glow(&$0, 0x9ad7ff, 4) },
            L("dragon", .gamer, .gem, [0x8a0020, 0xff2d55]) { $0.outline = RGBA(0xffd0d8); glow(&$0, 0xff2d55, 5) },
            L("victory", .gamer, .star, [0xf5d77a], .foil) { $0.motion = .glint },
            L("boss", .gamer, .block, [0xe5243b]) { $0.depth = 2.4; $0.outline = RGBA(0x111111); $0.outlineWidth = 1.5 },
            L("hex", .gamer, .gem, [0x14306b], .carbon) { $0.outline = RGBA(0x5ac8fa) },
            L("ion", .gamer, .plane, [0x00f0ff], .neon),
            L("nitro", .gamer, .rocket, [0x161618]) { $0.outline = RGBA(0xff7b00); $0.outlineWidth = 1.3; glow(&$0, 0xff7b00, 5) },
        ]

        // Cute: ghosts, hearts, bubbles.
        all += [
            L("boo", .cute, .ghost, [0xfaf8ff]) { $0.outline = RGBA(0x3a3a8a); $0.outlineWidth = 1.1 },
            L("boo pink", .cute, .ghost, [0xffc8dd]) { $0.outline = RGBA(0x8a3a5c); $0.outlineWidth = 1.1 },
            L("boo mint", .cute, .ghost, [0xb8f2e6]) { $0.outline = RGBA(0x1f6b5c); $0.outlineWidth = 1.1 },
            L("night boo", .cute, .ghost, [0x2c2c2e]) { glow(&$0, 0xc3a2ff, 4) },
            L("love", .cute, .heart, [0xff5fa2]),
            L("crush", .cute, .heart, [0xffc3e1, 0xff5fa2], .jelly),
            L("wish", .cute, .star, [0xfff3b0]) { $0.outline = RGBA(0x8a6a00); $0.outlineWidth = 1.1 },
            L("twinkle", .cute, .star, [0xffd60a]) { $0.motion = .glint; $0.outline = RGBA(0x5c3a08); $0.outlineWidth = 1.1 },
            L("chatter", .cute, .bubble, [0xc3c7ff]) { $0.outline = RGBA(0x3a3a8a); $0.outlineWidth = 1.1 },
            L("secret note", .cute, .bubble, [0xffd6c2]) { $0.outline = RGBA(0x8a4a2a); $0.outlineWidth = 1.1 },
            L("paper boat", .cute, .plane, [0xfde2e4]) { $0.outline = RGBA(0x9a4a5a); $0.outlineWidth = 1.1 },
            L("dewdrop", .cute, .drop, [0xbde0fe], .jelly),
            L("petal", .cute, .drop, [0xffb5c8], .pearl),
            L("sprinkles", .cute, .pin, [0xff8fab], .glitter) { $0.outline = .white },
            L("bunny", .cute, .round, [0xffffff]) { $0.rim2 = RGBA(0xffc8dd); $0.rim2Width = 1.3 },
            L("marshmallow", .cute, .chunky, [0xfff6f9]) { $0.corners = 1; $0.inset = 0.25; $0.outline = RGBA(0xc99ab0) },
            L("gumdrop", .cute, .kite, [0xc061e0], .jelly),
        ]

        // Nature.
        all += [
            L("fern", .nature, .feather, [0x2fbf4a]),
            L("autumn leaf", .nature, .feather, [0xffb347, 0xe5243b]),
            L("rain", .nature, .drop, [0x5ac8fa], .jelly),
            L("dew", .nature, .drop, [0xbfe9ff], .frost),
            L("moss", .nature, .round, [0x4f7a3a]) { $0.outline = RGBA(0xe6f5d6) },
            L("sunflower", .nature, .star, [0xffc107]) { $0.outline = RGBA(0x5c3a21); $0.outlineWidth = 1.2 },
            L("coral reef", .nature, .kite, [0xff6f61, 0xffb5a7]),
            L("tide", .nature, .swoosh, [0x2e3192, 0x1bffff]),
            L("sea glass", .nature, .gem, [0x6fd6c2], .frost),
            L("driftwood", .nature, .tahoe, [0xb9a58a, 0x7a6a55], .wood),
            L("bamboo", .nature, .needle, [0xd8c36a, 0x8a7a2a], .wood),
            L("pebble", .nature, .drop, [0x9e9a94, 0x5c5a56], .marble),
            L("blossom", .nature, .heart, [0xffc8dd], .pearl),
            L("honey", .nature, .drop, [0xffb000], .jelly),
            L("forest", .nature, .tahoe, [0x1f5c3b, 0x71b280]),
            L("sunrise", .nature, .plane, [0xffd3a5, 0xfd6585]),
            L("thunder", .nature, .blade, [0xffd60a]) { $0.outline = RGBA(0x1d1d1f); $0.outlineWidth = 1.2 },
        ]

        // Space.
        all += [
            L("launch", .space, .rocket, [0xe5e5ea]) { $0.accent = RGBA(0xff7b00) },
            L("red rocket", .space, .rocket, [0xe5243b, 0x8a0020]),
            L("nebula", .space, .tahoe, [0xff2bd6, 0x7f5cff, 0x00d4ff], .aurora) { $0.motion = .spin },
            L("northern lights", .space, .swoosh, [0x43e97b, 0x38f9d7, 0x7f5cff], .aurora) { $0.motion = .spin },
            L("galaxy star", .space, .star, [0x0f0c29, 0x302b63, 0xc471ed], .glitter) { $0.outline = .white },
            L("comet", .space, .blade, [0xffffff, 0x9ad7ff]) { $0.outline = RGBA(0x0b2a4a); $0.outlineWidth = 1.0; glow(&$0, 0x5ac8fa, 5) },
            L("supernova", .space, .star, [0xffe259, 0xff7a00]) { $0.outline = RGBA(0x2a0600); $0.outlineWidth = 1.0; glow(&$0, 0xff7a00, 6) },
            L("black hole", .space, .ring, [0x0b0b14]) { $0.outline = RGBA(0x7f5cff); $0.outlineWidth = 1.3; $0.motion = .spin; glow(&$0, 0x7f5cff, 5) },
            L("orbit", .space, .dot, [0xf2f2f7]) { $0.motion = .spin },
            L("moonstone", .space, .drop, [0xdfe3ea], .pearl),
            L("mars", .space, .round, [0xe2725b, 0x8a3b12]),
            L("saturn", .space, .ring, [0xf3c38b, 0xc68642]) { $0.motion = .spin; $0.outline = RGBA(0x3a2410); $0.outlineWidth = 1.0 },
            L("starfield", .space, .kite, [0x0f0c29, 0x302b63], .glitter),
            L("alien", .space, .ghost, [0x9be22d]) { $0.outline = RGBA(0x0b2a00); $0.outlineWidth = 1.1; glow(&$0, 0x9be22d, 4) },
            L("star sailor", .space, .plane, [0x7f5cff, 0x00d4ff, 0xff2bd6], .aurora),
            L("deep space", .space, .tahoe, [0x0f0c29, 0x302b63, 0xc471ed]) { $0.motion = .glint },
            L("moon dust", .space, .tahoe, [0x8e8e93], .foil),
        ]

        // New members for the existing shelves.
        all += [
            L("glass heart", .glass, .heart, [0xffb3c7]) { $0.fill = [RGBA(0xffb3c7, 0.7), RGBA(0xffb3c7, 0.35)]; $0.gloss = true; $0.outline = RGBA(0x1d1d1f, 0.55); $0.outlineWidth = 1.0 },
            L("glass star", .glass, .star, [0xbfe9ff]) { $0.fill = [RGBA(0xbfe9ff, 0.7), RGBA(0xbfe9ff, 0.35)]; $0.gloss = true; $0.outline = RGBA(0x1d1d1f, 0.55); $0.outlineWidth = 1.0 },
            L("glass tahoe", .glass, .tahoe, [0xffffff]) { $0.fill = [RGBA(1, 1, 1, 0.62), RGBA(1, 1, 1, 0.27)]; $0.gloss = true; $0.outline = RGBA(0x1d1d1f, 0.55); $0.outlineWidth = 1.0 },

            L("tube pink", .neon, .tahoe, [0xff2bd6], .neon),
            L("tube cyan", .neon, .swoosh, [0x00f0ff], .neon),
            L("tube lime", .neon, .sleek, [0xb6ff00], .neon),
            L("neon heart", .neon, .heart, [0xff2d55], .neon),
            L("neon star", .neon, .star, [0xffd60a], .neon),
            L("neon ghost", .neon, .ghost, [0x9d4dff], .neon),

            L("spin ring", .animated, .ring, [0x1d1d1f]) { $0.motion = .spin; $0.outline = RGBA(1, 1, 1, 0.95); $0.outlineWidth = 1 },
            L("spin dot", .animated, .dot, [0x0a84ff]) { $0.motion = .spin },
            L("twinkle gold", .animated, .tahoe, [0xfff1b8, 0xe6b84a, 0x9c6b12]) { $0.motion = .glint; $0.outline = RGBA(0x2a2118, 0.9); $0.outlineWidth = 1 },
            L("wobble", .animated, .tahoe, [0xff5fa2]) { $0.motion = .wobble },
            L("rainbow rim", .animated, .classic, [0x111111]) { $0.motion = .rim; $0.outlineWidth = 1.6 },
            L("rainbow rim dot", .animated, .dot, [0x111111]) { $0.motion = .rim; $0.outlineWidth = 1.6 },
            L("aurora drift", .animated, .round, [0x43e97b, 0x7f5cff, 0x00d4ff], .aurora) { $0.motion = .breathe },
            L("twinkle snow", .animated, .swoosh, [0xffffff]) { $0.motion = .glint; $0.outline = RGBA(0x1d1d1f) },
            L("spinning gradient", .animated, .chunky, [0xff3b6b, 0xffb02e, 0x2fd6a3]) { $0.motion = .spin },
            L("wobble ghost", .animated, .ghost, [0xffffff]) { $0.motion = .wobble },

            L("aqua gem", .aqua, .gem, [0x9fd3ff, 0x2a86ff], .bevel) { $0.outline = RGBA(0x0a2a66); $0.outlineWidth = 1.0 },
            L("aqua heart", .aqua, .heart, [0xffb3c1, 0xff2d55], .bevel) { $0.outline = RGBA(0x66001a); $0.outlineWidth = 1.0 },
            L("aqua drop", .aqua, .drop, [0xbdfbe6, 0x16c79a], .bevel) { $0.outline = RGBA(0x064a38); $0.outlineWidth = 1.0 },
            L("aqua tahoe", .aqua, .tahoe, [0xd6d9de, 0x6b717c], .bevel) { $0.outline = RGBA(0x24272c); $0.outlineWidth = 1.0 },

            L("polka heart", .pattern, .heart, [0xe5243b], .dots),
            L("checker block", .pattern, .block, [0xffffff], .checker) { $0.depth = 1.8 },
            L("stripe kite", .pattern, .kite, [0x1b2a6b], .stripes),
            L("carbon gem", .pattern, .gem, [0x2a2a2e], .carbon) { $0.outline = RGBA(0xd0d0d0) },

            L("line heart", .outline, .heart, [0xff3aa6], .hollow) { $0.outlineWidth = 1.0 },
            L("line star", .outline, .star, [0xffd60a], .hollow) { $0.outlineWidth = 1.0 },
            L("line ghost", .outline, .ghost, [0xffffff], .hollow) { $0.outline = RGBA(0x1d1d1f, 0.9); $0.outlineWidth = 1.0 },
            L("line tahoe", .outline, .tahoe, [0x1e90ff], .hollow) { $0.outlineWidth = 1.0 },

            L("dot frost", .dots, .dot, [0xbde0fe], .frost),
            L("dot jelly", .dots, .dot, [0xff5fa2], .jelly),
            L("dot pearl", .dots, .dot, [0xffffff], .pearl),
            L("ring tube", .dots, .ring, [0x00f0ff], .neon),

            L("xl tahoe", .bold, .tahoe, [0x111111]) { $0.scale = 1.6; $0.outlineWidth = 1.5 },
            L("xl block", .bold, .block, [0xffe600]) { $0.scale = 1.6; $0.depth = 2; $0.outline = .black; $0.outlineWidth = 1.5 },
            L("xl heart", .bold, .heart, [0xff1fa8]) { $0.scale = 1.6; $0.outlineWidth = 1.5 },

            L("chrome star", .chrome, .star, [0xc8ccd2], .chrome) { $0.outline = RGBA(0x2a2d33); $0.outlineWidth = 0.9 },
            L("chrome rocket", .chrome, .rocket, [0xc8ccd2], .chrome) { $0.outline = RGBA(0x2a2d33); $0.outlineWidth = 0.9 },
            L("holo gem", .chrome, .gem, [0xf4f4ff], .holo) { $0.outline = RGBA(0x3a3a55, 0.85); $0.outlineWidth = 1.0 },
            L("holo ghost", .chrome, .ghost, [0xf4f4ff], .holo) { $0.outline = RGBA(0x3a3a55, 0.85); $0.outlineWidth = 1.0 },

            L("glitter heart", .sparkle, .heart, [0xff7ac6, 0xc2187a], .glitter) { $0.outline = .white },
            L("glitter ghost", .sparkle, .ghost, [0xb9bdc4, 0x5d636c], .glitter) { $0.outline = RGBA(0x1d1d1f) },
            L("glitter star", .sparkle, .star, [0xffe082, 0xc8901a], .glitter) { $0.outline = RGBA(0x3a2a08) },

            L("blush heart", .pastel, .heart, [0xffc8dd]) { $0.outline = RGBA(0xffc8dd).mix(.black, 0.62); $0.shadow = 0.25 },
            L("butter star", .pastel, .star, [0xfff3b0]) { $0.outline = RGBA(0xfff3b0).mix(.black, 0.62); $0.shadow = 0.25 },
            L("lilac ghost", .pastel, .ghost, [0xe0c3fc]) { $0.outline = RGBA(0xe0c3fc).mix(.black, 0.62); $0.shadow = 0.25 },
            L("seafoam bubble", .pastel, .bubble, [0xb8f2e6]) { $0.outline = RGBA(0xb8f2e6).mix(.black, 0.62); $0.shadow = 0.25 },

            L("gold star", .metal, .star, [0xfff1b8, 0xe6b84a, 0x9c6b12, 0xf5d77a]) { $0.angle = 70; $0.gloss = true; $0.outline = RGBA(0x2a2118, 0.9); $0.outlineWidth = 1.0 },
            L("silver rocket", .metal, .rocket, [0xffffff, 0xc9ccd1, 0x7c828a, 0xe8eaed]) { $0.angle = 70; $0.gloss = true; $0.outline = RGBA(0x2a2118, 0.9); $0.outlineWidth = 1.0 },
            L("bronze gem", .metal, .gem, [0xf3c38b, 0xb87333, 0x6b3d17, 0xd8955a]) { $0.angle = 70; $0.gloss = true; $0.outline = RGBA(0x2a2118, 0.9); $0.outlineWidth = 1.0 },
        ]
        return all
    }
}
