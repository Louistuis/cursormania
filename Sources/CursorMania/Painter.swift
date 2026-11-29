import AppKit
import CoreText

/// Draws every cursor state for a style. All geometry is in "base points" with a
/// y-down origin at the top-left of the cursor canvas; the painter scales to the
/// requested size and pixel density.
enum CursorPainter {
    static let animatedFrames = 24

    // MARK: Layout

    struct Layout { var canvas: CGSize; var hotspot: CGPoint }

    static func layout(_ g: Glyph, _ s: CursorStyle) -> Layout {
        switch g {
        case .arrow, .contextMenu, .help, .busy, .copy, .alias, .forbidden:
            return s.shape.isDot ? Layout(canvas: CGSize(width: 36, height: 36), hotspot: CGPoint(x: 14, y: 14))
                                 : Layout(canvas: CGSize(width: 34, height: 42), hotspot: CGPoint(x: 9, y: 8))
        case .wait:
            return Layout(canvas: CGSize(width: 30, height: 30), hotspot: CGPoint(x: 15, y: 15))
        case .ibeam:
            return Layout(canvas: CGSize(width: 24, height: 30), hotspot: CGPoint(x: 12, y: 15))
        case .ibeamHorizontal:
            return Layout(canvas: CGSize(width: 30, height: 24), hotspot: CGPoint(x: 15, y: 12))
        case .pointing, .countUp, .countDown, .countUpDown:
            return s.shape.isDot ? Layout(canvas: CGSize(width: 36, height: 36), hotspot: CGPoint(x: 18, y: 18))
                                 : Layout(canvas: CGSize(width: 34, height: 34), hotspot: CGPoint(x: 13.3, y: 5))
        case .openHand, .closedHand:
            return s.shape.isDot ? Layout(canvas: CGSize(width: 36, height: 36), hotspot: CGPoint(x: 18, y: 18))
                                 : Layout(canvas: CGSize(width: 34, height: 34), hotspot: CGPoint(x: 17, y: 17))
        case .zoomIn, .zoomOut:
            return Layout(canvas: CGSize(width: 32, height: 32), hotspot: CGPoint(x: 13, y: 13))
        default:
            return Layout(canvas: CGSize(width: 30, height: 30), hotspot: CGPoint(x: 15, y: 15))
        }
    }

    static func isAnimated(_ g: Glyph, _ s: CursorStyle) -> Bool {
        switch g {
        case .wait, .busy: return true
        case .arrow, .contextMenu, .help, .copy, .alias, .forbidden, .ibeam, .pointing, .openHand, .closedHand:
            return s.motion != .none
        default: return false
        }
    }

    static func frameDuration(_ g: Glyph, _ s: CursorStyle) -> Double {
        switch g {
        case .wait, .busy: return s.motion == .none ? 1.0 / 30 : 1.0 / 20
        default:
            switch s.motion {
            case .pulse, .breathe, .wobble: return 1.0 / 16
            case .spin: return 1.0 / 14
            case .glint: return 1.0 / 12
            default: return 1.0 / 10
            }
        }
    }

    // MARK: Output

    /// The full set WindowServer wants: 1x, 2x, 5x and 10x images, frames stacked.
    static func imageSet(_ g: Glyph, style s: CursorStyle, userScale: Double) -> CursorImageSet {
        let k = s.scale * userScale
        let lay = layout(g, s)
        let frames = isAnimated(g, s) ? animatedFrames : 1
        let scales: [CGFloat] = frames > 1 ? [1, 2, 5] : [1, 2, 5, 10]
        let images = scales.compactMap { strip(g, s, k: k, px: $0, frames: frames) }
        return CursorImageSet(size: CGSize(width: lay.canvas.width * k, height: lay.canvas.height * k),
                              hotspot: CGPoint(x: lay.hotspot.x * k, y: lay.hotspot.y * k),
                              frameCount: frames, frameDuration: frames > 1 ? frameDuration(g, s) : 0, images: images)
    }

    /// One frame, for previews.
    static func image(_ g: Glyph, style s: CursorStyle, k: Double = 1, px: CGFloat = 2, frame: Int = 0) -> CGImage? {
        let frames = isAnimated(g, s) ? animatedFrames : 1
        let lay = layout(g, s)
        let w = Int((lay.canvas.width * k * px).rounded(.up)), h = Int((lay.canvas.height * k * px).rounded(.up))
        guard let ctx = makeContext(w, h) else { return nil }
        draw(g, s, in: ctx, k: k, px: px, frame: frame % frames, frames: frames, sliceHeight: CGFloat(h))
        return ctx.makeImage()
    }

    private static func strip(_ g: Glyph, _ s: CursorStyle, k: Double, px: CGFloat, frames: Int) -> CGImage? {
        let lay = layout(g, s)
        let w = Int((lay.canvas.width * k * px).rounded()), h = Int((lay.canvas.height * k * px).rounded())
        guard w > 0, h > 0, let ctx = makeContext(w, h * frames) else { return nil }
        for f in 0..<frames {
            ctx.saveGState()
            let y = CGFloat((frames - 1 - f) * h)
            ctx.clip(to: CGRect(x: 0, y: y, width: CGFloat(w), height: CGFloat(h)))
            ctx.translateBy(x: 0, y: y)
            draw(g, s, in: ctx, k: k, px: px, frame: f, frames: frames, sliceHeight: CGFloat(h))
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    static func makeContext(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Draws one frame with the origin at the bottom-left of the frame slice.
    private static func draw(_ g: Glyph, _ s: CursorStyle, in ctx: CGContext, k: Double, px: CGFloat, frame: Int, frames: Int, sliceHeight: CGFloat) {
        if s.shape == .pixel {
            // Pixel themes: draw at one pixel per point with no smoothing, then blow
            // it up with nearest-neighbour so every state reads as pixel art.
            let lay = layout(g, s)
            let lw = Int(lay.canvas.width.rounded(.up)), lh = Int(lay.canvas.height.rounded(.up))
            guard let small = makeContext(lw, lh) else { return }
            small.setShouldAntialias(false)
            small.translateBy(x: 0, y: CGFloat(lh)); small.scaleBy(x: 1, y: -1)
            var flat = s; flat.shadow = 0; flat.glow = nil; flat.gloss = false
            flat.outlineWidth = max(1, flat.outlineWidth.rounded())
            Scene(ctx: small, style: flat, u: 1, frame: frame, frames: frames).draw(g)
            guard let img = small.makeImage() else { return }
            ctx.saveGState()
            ctx.interpolationQuality = .none
            if s.shadow > 0 {
                ctx.setShadow(offset: CGSize(width: 0, height: -1.2 * k * px), blur: 2 * k * px, color: CGColor(gray: 0, alpha: s.shadow))
            }
            ctx.draw(img, in: CGRect(x: 0, y: sliceHeight - CGFloat(lh) * k * px, width: CGFloat(lw) * k * px, height: CGFloat(lh) * k * px))
            ctx.restoreGState()
            return
        }
        ctx.saveGState()
        ctx.translateBy(x: 0, y: sliceHeight)
        ctx.scaleBy(x: k * px, y: -k * px)
        Scene(ctx: ctx, style: s, u: k * px, frame: frame, frames: frames).draw(g)
        ctx.restoreGState()
    }
}

// MARK: - Body

/// A pointer body: its silhouette plus the bits drawn on top of it.
struct Body {
    var path: CGPath
    var details: CGPath? = nil
    var marks: CGPath? = nil
    var shades: [(CGPath, CGFloat)] = []
    var flame: CGPath? = nil

    func applying(_ t: CGAffineTransform) -> Body {
        var m = t
        func tr(_ p: CGPath?) -> CGPath? { p.flatMap { $0.copy(using: &m) } }
        return Body(path: path.copy(using: &m) ?? path, details: tr(details), marks: tr(marks),
                    shades: shades.map { ($0.0.copy(using: &m) ?? $0.0, $0.1) }, flame: tr(flame))
    }
}

// MARK: - Scene

/// One frame of one cursor being drawn.
private struct Scene {
    let ctx: CGContext
    let style: CursorStyle
    /// Device pixels per base point, for shadow and blur sizes.
    let u: CGFloat
    let frame: Int
    let frames: Int

    var t: Double { frames > 1 ? Double(frame) / Double(frames) : 0 }

    // Per-frame look (motion applied).
    var fills: [RGBA] {
        switch style.motion {
        case .hue: return style.fill.map { $0.hueShifted(t) }
        case .breathe: return style.fill.map { $0.brightness(0.82 + 0.18 * (0.5 + 0.5 * cos(2 * .pi * t))) }
        default: return style.fill
        }
    }
    var glow: RGBA? {
        guard var g = style.glow else { return nil }
        if style.motion == .hue { g = g.hueShifted(t) }
        if style.motion == .pulse { g = g.alpha(g.a * (0.45 + 0.55 * (0.5 + 0.5 * sin(2 * .pi * t)))) }
        if style.motion == .rim { g = rimColor.alpha(g.a) }
        return g
    }
    /// The rim colour for this frame: "rainbow rim" walks it round the colour wheel.
    var outline: RGBA { style.motion == .rim ? rimColor : style.outline }
    var rimColor: RGBA {
        RGBA(NSColor(hue: CGFloat((t + 0.55).truncatingRemainder(dividingBy: 1)), saturation: 0.8, brightness: 1, alpha: CGFloat(style.outline.a)))
    }
    /// Gradient angle for this frame ("spin" turns it once per loop).
    var spinAngle: Double { style.angle + (style.motion == .spin ? 360 * t : 0) }
    var glowRadius: Double {
        style.motion == .pulse ? style.glowRadius * (0.55 + 0.75 * (0.5 + 0.5 * sin(2 * .pi * t))) : style.glowRadius
    }

    func draw(_ g: Glyph) {
        let shape = style.shape
        switch g {
        case .arrow: pointer()
        case .contextMenu: pointer(); badge(.menu)
        case .help: pointer(); badge(.question)
        case .copy: pointer(); badge(.plus)
        case .alias: pointer(); badge(.curl)
        case .forbidden: pointer(); badge(.forbidden)
        case .busy: pointer(); spinner(center: badgeCenter, radius: 4.8, width: 2.4, spin: true)
        case .wait: spinner(center: CGPoint(x: 15, y: 15), radius: 9.5, width: 3.8, spin: true)
        case .ibeam:
            paint(shape.isDot ? Paths.capsule(x: 12, y: 15, w: 2.6, h: 19) : Paths.ibeam(center: CGPoint(x: 12, y: 15)))
        case .ibeamHorizontal:
            let p = shape.isDot ? Paths.capsule(x: 15, y: 12, w: 19, h: 2.6) : Paths.ibeam(center: CGPoint(x: 15, y: 12), rotated: true)
            paint(p)
        case .pointing:
            if shape.isDot { paint(Paths.dotLink(c: CGPoint(x: 18, y: 18))) } else { paint(Paths.pointingHand(), details: Paths.pointingDetails()) }
        case .countUp, .countDown, .countUpDown:
            if shape.isDot { paint(Paths.dotLink(c: CGPoint(x: 18, y: 18))) } else { paint(Paths.pointingHand(), details: Paths.pointingDetails()) }
            let sym: Badge = g == .countUp ? .up : (g == .countDown ? .down : .upDown)
            badge(sym, at: CGPoint(x: 26, y: 25))
        case .openHand:
            if shape.isDot { paint(Paths.ring(c: CGPoint(x: 18, y: 18), r: 9, w: 2.6)) } else { paint(Paths.openHand(), details: Paths.openDetails()) }
        case .closedHand:
            if shape.isDot { paint(Paths.circle(CGPoint(x: 18, y: 18), 5.2)) } else { paint(Paths.closedHand(), details: Paths.closedDetails()) }
        case .move: paint(Paths.fourWay(c: CGPoint(x: 15, y: 15), diagonal: false))
        case .resizeSquare: paint(Paths.fourWay(c: CGPoint(x: 15, y: 15), diagonal: true))
        case .resize(let dir, let both): paint(Paths.resize(c: CGPoint(x: 15, y: 15), angle: dir.angle, both: both))
        case .crosshair: paint(Paths.crosshair(c: CGPoint(x: 15, y: 15), thin: false))
        case .crosshairThin: paint(Paths.crosshair(c: CGPoint(x: 15, y: 15), thin: true))
        case .cell: paint(Paths.cell(c: CGPoint(x: 15, y: 15)))
        case .poof: paint(Paths.poof(c: CGPoint(x: 15, y: 15)))
        case .camera: paint(Paths.camera(c: CGPoint(x: 15, y: 15)), details: Paths.cameraDetails(c: CGPoint(x: 15, y: 15)))
        case .cameraAlt:
            paint(Paths.camera(c: CGPoint(x: 15, y: 16)), details: Paths.cameraDetails(c: CGPoint(x: 15, y: 16)))
            paint(Paths.brackets(c: CGPoint(x: 15, y: 15)))
        case .zoomIn, .zoomOut:
            paint(Paths.magnifier(c: CGPoint(x: 13, y: 13)))
            symbolLines(Paths.plusMinus(c: CGPoint(x: 13, y: 13), plus: g == .zoomIn, size: 6))
        }
    }

    // MARK: pointer

    var tip: CGPoint { CGPoint(x: 9, y: 8) }
    var dotCenter: CGPoint { CGPoint(x: 14, y: 14) }
    var badgeCenter: CGPoint { style.shape.isDot ? CGPoint(x: 25, y: 25) : CGPoint(x: 21, y: 26.5) }

    func pointer() {
        let shape = style.shape
        let pivot = shape.isDot ? dotCenter : tip
        var body = basePointer()
        let lean = style.tilt + (style.motion == .wobble ? 8 * sin(2 * .pi * t) : 0)
        if lean != 0 || style.width != 1 || style.length != 1 {
            let m = CGAffineTransform(translationX: pivot.x, y: pivot.y)
                .rotated(by: lean * .pi / 180)
                .scaledBy(x: style.width, y: style.length)
                .translatedBy(x: -pivot.x, y: -pivot.y)
            body = body.applying(m)
        }
        if let flame = body.flame { paintFlame(flame) }
        paint(body.path, details: body.details, marks: body.marks, shades: body.shades)
    }

    /// The body for the arrow-like states, before lean and proportions.
    func basePointer() -> Body {
        let c = style.corners.map { CGFloat(min(max($0, 0), 1)) }
        func poly(_ pts: [CGPoint], _ own: [CGFloat], axis: CGFloat = 0) -> CGPath {
            Paths.roundPoly(pts, c.map { Paths.cornerRadii(pts.count, $0) } ?? own, at: tip, axis: axis)
        }
        func legacy(_ pts: [CGPoint], _ old: () -> CGPath) -> CGPath {
            c.map { Paths.roundPoly(pts, Paths.cornerRadii(pts.count, $0), at: tip) } ?? old()
        }
        switch style.shape {
        case .classic: return Body(path: legacy(Paths.classicPts) { Paths.classicArrow(tip: tip) })
        case .pixel: return Body(path: Paths.classicArrow(tip: tip))
        case .round: return Body(path: legacy(Paths.softPts) { Paths.softArrow(tip: tip) })
        case .chunky: return Body(path: legacy(Paths.chunkyPts) { Paths.chunkyArrow(tip: tip) })
        case .sleek: return Body(path: legacy(Paths.sleekPts) { Paths.sleekArrow(tip: tip) })
        case .needle: return Body(path: legacy(Paths.needlePts) { Paths.needle(tip: tip) })
        case .dart: return Body(path: legacy(Paths.dartPts) { Paths.dart(tip: tip) })
        case .triangle: return Body(path: legacy(Paths.trianglePts) { Paths.triangle(tip: tip) })
        case .pin: return Body(path: Paths.pin(tip: tip))
        case .dot:
            if style.motion == .spin {
                let a = 2 * Double.pi * t - .pi / 4
                return Body(path: Paths.union([Paths.circle(dotCenter, 6.2),
                                               Paths.circle(CGPoint(x: dotCenter.x + 9.6 * cos(a), y: dotCenter.y + 9.6 * sin(a)), 1.7)]))
            }
            return Body(path: Paths.circle(dotCenter, 6.2))
        case .ring:
            let p = CGMutablePath()
            if style.motion == .spin {
                // Three arcs turning a third of a turn per loop, so the loop is seamless.
                for k in 0..<3 {
                    let a0 = 2 * Double.pi * (t / 3 + Double(k) / 3) + 0.32
                    let arc = CGMutablePath()
                    arc.addArc(center: dotCenter, radius: 7.4, startAngle: a0, endAngle: a0 + 2 * .pi / 3 - 0.64, clockwise: false)
                    p.addPath(arc.copy(strokingWithWidth: 2.5, lineCap: .round, lineJoin: .round, miterLimit: 4))
                }
            } else {
                p.addPath(Paths.ring(c: dotCenter, r: 7.4, w: 2.5))
            }
            p.addPath(Paths.circle(dotCenter, 1.6))
            return Body(path: p)
        case .tahoe:
            return Body(path: poly([.init(x: 0, y: 0), .init(x: 0.2, y: 16.8), .init(x: 4.8, y: 13.1), .init(x: 7.5, y: 18.6),
                                    .init(x: 10.9, y: 17.1), .init(x: 8.3, y: 11.9), .init(x: 13.6, y: 11.3)],
                                   [0.7, 2.4, 1.1, 2.0, 2.0, 1.1, 2.4]))
        case .swoosh: return Body(path: Paths.swoosh(tip: tip))
        case .kite:
            let pts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 6.4, y: -5.8), .init(x: 20.4, y: 0), .init(x: 6.4, y: 5.8)]
            let place = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: 60 * .pi / 180)
            func tri(_ q: [CGPoint]) -> CGPath { let m = CGMutablePath(); m.addLines(between: q.map { $0.applying(place) }); m.closeSubpath(); return m }
            let cross = CGPoint(x: 6.4, y: 0)
            let spars = CGMutablePath()
            spars.addLines(between: [CGPoint(x: 0.8, y: 0), CGPoint(x: 19.4, y: 0)].map { $0.applying(place) })
            spars.addLines(between: [CGPoint(x: 6.4, y: -5.0), CGPoint(x: 6.4, y: 5.0)].map { $0.applying(place) })
            return Body(path: poly(pts, [0.5, 1.2, 1.4, 1.2], axis: 60), details: spars,
                        shades: [(tri([.zero, pts[1], cross]), 0.22), (tri([cross, pts[2], pts[3]]), -0.12)])
        case .blade: return Body(path: Paths.blade(tip: tip))
        case .block:
            return Body(path: poly([.init(x: 0, y: 0), .init(x: 0, y: 17.8), .init(x: 4.7, y: 13.9), .init(x: 7.4, y: 20.0),
                                    .init(x: 11.4, y: 18.2), .init(x: 8.7, y: 12.4), .init(x: 14.2, y: 12.4)],
                                   [0.45, 0.8, 0.4, 0.8, 0.8, 0.4, 0.8]))
        case .drop: return Body(path: Paths.drop(tip: tip))
        case .heart: return Body(path: Paths.heart(tip: tip))
        case .star:
            let a: CGFloat = 52 * .pi / 180, R: CGFloat = 9.8, ri: CGFloat = 4.2
            let cc = CGPoint(x: R * cos(a), y: R * sin(a))
            var pts: [CGPoint] = []
            for k in 0..<10 {
                let ang = a + .pi + CGFloat(k) * .pi / 5
                let rr = k.isMultiple(of: 2) ? R : ri
                pts.append(CGPoint(x: cc.x + rr * cos(ang), y: cc.y + rr * sin(ang)))
            }
            pts[0] = .zero
            return Body(path: poly(pts, (0..<10).map { $0 == 0 ? 0.4 : ($0.isMultiple(of: 2) ? 0.7 : 0.5) }))
        case .gem: return Paths.gem(tip: tip, radii: c.map { Paths.cornerRadii(6, $0) })
        case .bubble: return Paths.bubble(tip: tip)
        case .feather: return Paths.feather(tip: tip)
        case .plane: return Paths.plane(tip: tip, radii: c.map { Paths.cornerRadii(4, $0) })
        case .rocket: return Paths.rocket(tip: tip, flicker: frames > 1 ? 1.3 * sin(6 * .pi * t) : 0)
        case .ghost: return Paths.ghost(tip: tip)
        }
    }

    /// Rocket exhaust: a warm flame behind the body.
    func paintFlame(_ p: CGPath) {
        ctx.saveGState()
        if style.outlineWidth > 0 {
            ctx.addPath(p)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(style.outlineWidth * 1.6)
            ctx.setStrokeColor(outline.cg)
            ctx.strokePath()
        }
        ctx.addPath(p)
        ctx.clip()
        linear([RGBA(0xfff6b0), RGBA(0xffa21f), RGBA(0xff4a2e)], 58, p.boundingBoxOfPath)
        ctx.restoreGState()
    }

    // MARK: styled paint

    func paint(_ path: CGPath, details: CGPath? = nil, marks: CGPath? = nil, shades: [(CGPath, CGFloat)] = []) {
        let bounds = path.boundingBoxOfPath.insetBy(dx: -0.5, dy: -0.5)
        ctx.saveGState()
        if let glow {
            ctx.setShadow(offset: .zero, blur: glowRadius * u, color: glow.cg)
        } else if style.shadow > 0 {
            ctx.setShadow(offset: CGSize(width: 0, height: -1.3 * u), blur: 2.6 * u, color: CGColor(gray: 0, alpha: style.shadow))
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)

        // 3D depth: the silhouette swept towards the bottom right, drawn behind the face.
        let side: CGPath? = style.depth > 0 ? Paths.extrude(path, CGFloat(style.depth)) : nil
        if let rim2 = style.rim2, style.rim2Width > 0 {
            for p in [side, path].compactMap({ $0 }) { ctx.addPath(p) }
            ctx.setLineJoin(.round); ctx.setLineCap(.round)
            ctx.setLineWidth((max(0, style.outlineWidth) + style.rim2Width) * 2)
            ctx.setStrokeColor(rim2.cg)
            ctx.strokePath()
        }
        if let side {
            if style.outlineWidth > 0 {
                ctx.addPath(side)
                ctx.setLineJoin(.round); ctx.setLineCap(.round)
                ctx.setLineWidth(style.outlineWidth * 2)
                ctx.setStrokeColor(outline.cg)
                ctx.strokePath()
            }
            ctx.addPath(side)
            ctx.setFillColor(sideColor.cg)
            ctx.fillPath(using: .winding)
        }

        // Outline: stroke the whole silhouette, then punch the inside out so
        // overlapping parts (fingers, palm) leave no inner seams.
        if style.outlineWidth > 0 {
            ctx.addPath(path)
            ctx.setLineJoin(.round); ctx.setLineCap(.round)
            ctx.setLineWidth(style.outlineWidth * 2)
            ctx.setStrokeColor(outline.cg)
            ctx.strokePath()
            ctx.addPath(path)
            ctx.setBlendMode(.clear)
            ctx.fillPath(using: .winding)
            ctx.setBlendMode(.normal)
        }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip(using: .winding)
        if style.finish == .hollow {
            // Outline only: a whisper of the colour inside, the rim does the talking.
            ctx.setFillColor((fills.first ?? .white).alpha(0.16).cg)
            ctx.fill(bounds)
            ctx.addPath(path.normalized(using: .winding))
            ctx.setLineWidth(max(1.6, style.outlineWidth * 1.6))
            ctx.setLineJoin(.round)
            ctx.setStrokeColor((fills.first ?? .white).alpha(1).cg)
            ctx.strokePath()
        } else if !material(path, bounds) {
            fill(bounds)
            finishOverlay(path, bounds)
        }
        for (p, a) in shades {
            ctx.addPath(p)
            ctx.setFillColor(CGColor(gray: a > 0 ? 1 : 0, alpha: abs(a)))
            ctx.fillPath()
        }
        if style.inset > 0 {
            innerShadow(path.normalized(using: .winding), bounds, color: CGColor(gray: 0, alpha: min(0.85, style.inset * 0.75)),
                        blur: 2.4 * u, offset: CGSize(width: 0.5 * u, height: -1.1 * u))
        }
        if style.gloss || style.motion == .shimmer || style.finish == .bevel || style.finish == .chrome { gloss(bounds) }
        if let details {
            ctx.addPath(details)
            ctx.setLineWidth(0.85)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(outline.alpha(outline.a * 0.55).cg)
            ctx.strokePath()
        }
        if let marks {
            ctx.addPath(marks)
            ctx.setFillColor(markInk.cg)
            ctx.fillPath(using: .winding)
        }
        ctx.restoreGState()
        if style.motion == .glint { glint(bounds) }

        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// The colour of the extruded sides.
    var sideColor: RGBA {
        if style.finish == .hollow || style.finish == .neon { return (fills.first ?? .white).mix(.black, 0.55) }
        let darkest = fills.min { $0.luminance < $1.luminance } ?? .black
        return darkest.alpha(max(darkest.a, 0.9)).mix(.black, darkest.luminance < 0.12 ? 0.0 : 0.38).mix(.white, darkest.luminance < 0.12 ? 0.22 : 0)
    }

    /// Eyes, dots and windows on the fun bodies: the rim colour when it stands out, else plain contrast.
    var markInk: RGBA {
        if style.finish == .hollow || style.finish == .neon { return (fills.first ?? .white).alpha(1) }
        let lum = fills.map(\.luminance).reduce(0, +) / Double(max(fills.count, 1))
        if style.outlineWidth > 0, abs(outline.luminance - lum) > 0.45 { return outline.alpha(1) }
        return lum > 0.55 ? RGBA(0x1d1d1f) : .white
    }

    /// A shadow that falls inside the shape, from a fill of everything outside it.
    func innerShadow(_ solid: CGPath, _ r: CGRect, color: CGColor, blur: CGFloat, offset: CGSize) {
        ctx.saveGState()
        ctx.setShadow(offset: offset, blur: blur, color: color)
        let m = CGMutablePath()
        m.addRect(r.insetBy(dx: -30, dy: -30))
        m.addPath(solid)
        ctx.addPath(m)
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
    }

    /// A lit crescent along the top-left edges: the shape minus itself nudged down-right.
    func rimLight(_ solid: CGPath, _ r: CGRect, alpha: Double, shift: CGFloat = 1.0) {
        ctx.saveGState()
        let m = CGMutablePath()
        m.addPath(solid)
        m.addPath(solid, transform: CGAffineTransform(translationX: shift * 0.8, y: shift))
        ctx.addPath(m)
        ctx.setFillColor(CGColor(gray: 1, alpha: alpha))
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
    }

    /// Twinkle: two four-point stars that bloom and fade, half a loop apart.
    func glint(_ r: CGRect) {
        guard frames > 1 else { return }
        for (fx, fy, phase, size) in [(0.3, 0.32, 0.0, 3.6), (0.66, 0.7, 0.5, 2.6)] {
            let k = max(0, sin(2 * .pi * (t - phase)))
            let s = CGFloat(size * pow(k, 1.5))
            guard s > 0.2 else { continue }
            let c = CGPoint(x: r.minX + r.width * fx, y: r.minY + r.height * fy)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x, y: c.y - s))
            p.addQuadCurve(to: CGPoint(x: c.x + s, y: c.y), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + s), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x - s, y: c.y), control: c)
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - s), control: c)
            radial(c, s * 0.9, .white, 0.75)
            ctx.addPath(p)
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.98))
            ctx.fillPath()
        }
    }

    func linear(_ cs: [RGBA], _ angle: Double, _ r: CGRect) {
        if cs.count == 1 { ctx.setFillColor(cs[0].cg); ctx.fill(r); return }
        guard let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cs.map(\.cg) as CFArray, locations: nil) else { return }
        let a = angle * .pi / 180
        let d = CGPoint(x: cos(a), y: sin(a))
        let half = (abs(r.width * d.x) + abs(r.height * d.y)) / 2
        let c = CGPoint(x: r.midX, y: r.midY)
        ctx.drawLinearGradient(grad, start: CGPoint(x: c.x - d.x * half, y: c.y - d.y * half),
                               end: CGPoint(x: c.x + d.x * half, y: c.y + d.y * half),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func radial(_ c: CGPoint, _ radius: CGFloat, _ col: RGBA, _ a: Double) {
        let cs = [col.alpha(a).cg, col.alpha(0).cg] as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cs, locations: [0, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
    }

    struct Seeded {
        var s: UInt64
        mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(s >> 33) / CGFloat(1 << 31) }
    }

    func fill(_ r: CGRect) {
        var colors = fills
        var angle = spinAngle
        if style.finish == .chrome {
            // Polished bands of light and dark, tinted by the first colour.
            let tint = colors[0]
            colors = [tint.mix(.white, 0.88), tint.mix(.black, 0.12), tint.mix(.white, 0.6), tint.mix(.black, 0.5), tint.mix(.white, 0.35), tint.mix(.white, 0.9)]
            angle = 105 + (style.motion == .spin ? 360 * t : 0)
        }
        if style.finish == .holo {
            holo(r)
            return
        }
        if colors.count == 1 {
            ctx.setFillColor(colors[0].cg)
            ctx.fill(r)
            return
        }
        guard let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cg) as CFArray, locations: nil) else { return }
        let a = angle * .pi / 180
        let d = CGPoint(x: cos(a), y: sin(a))
        let half = (abs(r.width * d.x) + abs(r.height * d.y)) / 2
        let c = CGPoint(x: r.midX, y: r.midY)
        ctx.drawLinearGradient(grad, start: CGPoint(x: c.x - d.x * half, y: c.y - d.y * half),
                               end: CGPoint(x: c.x + d.x * half, y: c.y + d.y * half),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// Iridescent foil: a rainbow swirl over the base colour.
    func holo(_ r: CGRect) {
        let base = fills.first ?? .white
        ctx.setFillColor(base.cg)
        ctx.fill(r)
        let hues: [RGBA] = [RGBA(0xff9ad5), RGBA(0xffe28a), RGBA(0x9dffc4), RGBA(0x8fd8ff), RGBA(0xc7a2ff), RGBA(0xff9ad5)]
        // A conic sweep built from thin wedges.
        let c = CGPoint(x: r.minX + r.width * 0.42, y: r.minY + r.height * 0.45)
        let radius = hypot(r.width, r.height)
        let steps = 72
        let start = 2 * Double.pi * t + 0.6
        for i in 0..<steps {
            let f = Double(i) / Double(steps)
            let x = f * Double(hues.count - 1)
            let k = min(Int(x), hues.count - 2)
            ctx.setFillColor(hues[k].mix(hues[k + 1], x - Double(k)).alpha(0.82).cg)
            let a0 = start + 2 * .pi * f, a1 = a0 + 2 * .pi / Double(steps) + 0.01
            ctx.move(to: c)
            ctx.addArc(center: c, radius: radius, startAngle: a0, endAngle: a1, clockwise: false)
            ctx.closePath()
            ctx.fillPath()
        }
        let sheen = [CGColor(gray: 1, alpha: 0.5), CGColor(gray: 1, alpha: 0)] as CFArray
        if let s = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: sheen, locations: [0, 1]) {
            ctx.drawLinearGradient(s, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.midX, y: r.midY), options: [])
        }
    }

    /// Ink for patterns: light on dark bodies, dark on light ones.
    var patternInk: CGColor {
        let lum = fills.map(\.luminance).reduce(0, +) / Double(max(fills.count, 1))
        return lum < 0.55 ? CGColor(gray: 1, alpha: 0.38) : CGColor(gray: 0, alpha: 0.2)
    }

    func finishOverlay(_ path: CGPath, _ r: CGRect) {
        switch style.finish {
        case .stripes:
            ctx.setStrokeColor(patternInk)
            ctx.setLineWidth(1.3)
            var x = r.minX - r.height
            let shift = CGFloat(t) * 3.6
            while x < r.maxX + r.height {
                ctx.move(to: CGPoint(x: x + shift, y: r.minY)); ctx.addLine(to: CGPoint(x: x + shift + r.height, y: r.maxY))
                x += 3.6
            }
            ctx.strokePath()
        case .dots:
            ctx.setFillColor(patternInk)
            var row = 0
            var y = r.minY + 1
            while y < r.maxY {
                var x = r.minX + (row.isMultiple(of: 2) ? 1 : 2.8)
                while x < r.maxX { ctx.fillEllipse(in: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)); x += 3.6 }
                y += 3.1; row += 1
            }
        case .checker:
            ctx.setFillColor(patternInk)
            let s: CGFloat = 2.6
            var y = r.minY, row = 0
            while y < r.maxY {
                var x = r.minX + (row.isMultiple(of: 2) ? 0 : s)
                while x < r.maxX { ctx.fill(CGRect(x: x, y: y, width: s, height: s)); x += s * 2 }
                y += s; row += 1
            }
        case .carbon:
            // Tight woven twill: alternating light and dark slivers.
            let s: CGFloat = 1.6
            var y = r.minY, row = 0
            while y < r.maxY {
                var x = r.minX, col = 0
                while x < r.maxX {
                    let light = (row + col).isMultiple(of: 2)
                    ctx.setFillColor(CGColor(gray: light ? 1 : 0, alpha: light ? 0.13 : 0.22))
                    ctx.fill(CGRect(x: x, y: y, width: s * 2, height: s))
                    x += s * 2; col += 1
                }
                y += s; row += 1
            }
        case .glitter:
            // Seeded sparkles, so every frame and every size agree; they twinkle when animated.
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
            for i in 0..<70 {
                let x = r.minX + rnd() * r.width, y = r.minY + rnd() * r.height
                let size = 0.35 + rnd() * 0.9
                let phase = rnd()
                let tw = frames > 1 ? 0.35 + 0.65 * abs(sin(.pi * (Double(phase) + t))) : 0.55 + 0.45 * Double(phase)
                let col = i % 5 == 0 ? style.accent.alpha(tw) : RGBA.white.alpha(tw * 0.95)
                ctx.setFillColor(col.cg)
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: size, height: size))
            }
        case .bevel:
            // Lit from the top-left: a bright inner rim above, a soft dark one below.
            ctx.saveGState()
            ctx.translateBy(x: 0.9, y: 0.9)
            ctx.addPath(path)
            ctx.setLineWidth(2.2)
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.75))
            ctx.strokePath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.translateBy(x: -0.8, y: -0.8)
            ctx.addPath(path)
            ctx.setLineWidth(2.4)
            ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.28))
            ctx.strokePath()
            ctx.restoreGState()
        default:
            break
        }
    }

    /// The newer materials. Returns false for finishes drawn by fill + finishOverlay.
    func material(_ path: CGPath, _ r: CGRect) -> Bool {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)
        let base = fills.first ?? .white
        let lum = fills.map(\.luminance).reduce(0, +) / Double(max(fills.count, 1))
        switch style.finish {
        case .frost:
            // Frosted glass: a pale see-through tint, a haze from the top, fine grain and a bright inner rim.
            linear(fills.map { $0.mix(.white, 0.3).alpha($0.a * 0.5) }, spinAngle, r)
            if let g = CGGradient(colorsSpace: sRGB, colors: [CGColor(gray: 1, alpha: 0.42), CGColor(gray: 1, alpha: 0.04)] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX, y: r.maxY), options: [])
            }
            var rng = Seeded(s: 0x51ED270B27D4EB2F)
            for _ in 0..<Int(r.width * r.height / 4) {
                let x = r.minX + rng.next() * r.width, y = r.minY + rng.next() * r.height
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.12 + 0.22 * rng.next()))
                ctx.fill(CGRect(x: x, y: y, width: 0.45, height: 0.45))
            }
            ctx.addPath(path.normalized(using: .winding))
            ctx.setLineWidth(1.5); ctx.setLineJoin(.round)
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
            ctx.strokePath()
        case .neon:
            // A glass tube lit from inside, running round the edge.
            let solid = path.normalized(using: .winding)
            ctx.setFillColor(base.mix(.black, 0.82).alpha(0.9).cg)
            ctx.fill(r)
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 3.4 * u, color: base.alpha(1).cg)
            ctx.addPath(solid.copy(strokingWithWidth: 2.6, lineCap: .round, lineJoin: .round, miterLimit: 4))
            ctx.setFillColor(base.alpha(0.75).cg)
            ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.addPath(solid.copy(strokingWithWidth: 2.4, lineCap: .round, lineJoin: .round, miterLimit: 4))
            ctx.clip()
            linear(fills.map { $0.alpha(1) }, spinAngle, r)
            ctx.restoreGState()
            ctx.addPath(solid)
            ctx.setLineWidth(0.8); ctx.setLineJoin(.round)
            ctx.setStrokeColor(base.mix(.white, 0.75).cg)
            ctx.strokePath()
        case .jelly:
            // Translucent candy: lighter on top, a deep coloured edge inside, a wet highlight.
            let solid = path.normalized(using: .winding)
            let cs = fills.map { $0.alpha(min($0.a, 0.82)) }
            linear([cs[0].mix(.white, 0.3)] + (cs.count > 1 ? Array(cs.dropFirst()) : [cs[0]]), spinAngle, r)
            let deep = (fills.min { $0.luminance < $1.luminance } ?? base).mix(.black, 0.35)
            innerShadow(solid, r, color: deep.alpha(0.95).cg, blur: 2.6 * u, offset: CGSize(width: 0, height: -0.6 * u))
            rimLight(solid, r, alpha: 0.7, shift: 1.1)
        case .pearl:
            // Soft white with a pastel sheen that shifts across it.
            let solid = path.normalized(using: .winding)
            let b = base.alpha(1).mix(.white, 0.55)
            linear([b.mix(.white, 0.35), b, b.mix(RGBA(0xd9cfff), 0.3)], 90, r)
            let big = max(r.width, r.height)
            radial(CGPoint(x: r.maxX - r.width * 0.15, y: r.minY + r.height * 0.4), big * 0.6, RGBA(0xffbfe3), 0.55)
            radial(CGPoint(x: r.minX + r.width * 0.25, y: r.maxY - r.height * 0.15), big * 0.55, RGBA(0xb5ecff), 0.55)
            radial(CGPoint(x: r.midX + r.width * 0.4 * CGFloat(sin(2 * .pi * t)), y: r.midY), big * 0.35, RGBA(0xd4ffe6), 0.4)
            innerShadow(solid, r, color: CGColor(gray: 0, alpha: 0.2), blur: 2.2 * u, offset: CGSize(width: 0, height: -0.8 * u))
            rimLight(solid, r, alpha: 0.85, shift: 1.0)
        case .brushed:
            // Brushed metal: soft bands of light with fine streaks across them.
            let tint = base.alpha(1)
            linear([tint.mix(.white, 0.62), tint.mix(.white, 0.18), tint.mix(.black, 0.22), tint.mix(.white, 0.42), tint.mix(.white, 0.08)], 90, r)
            var rng = Seeded(s: 0xB5AD4ECEDA1CE2A9)
            var y = r.minY
            while y < r.maxY {
                let v = rng.next()
                ctx.setFillColor(v > 0.5 ? CGColor(gray: 1, alpha: (v - 0.5) * 0.5) : CGColor(gray: 0, alpha: (0.5 - v) * 0.32))
                ctx.fill(CGRect(x: r.minX, y: y, width: r.width, height: 0.3))
                y += 0.36
            }
        case .foil:
            // Crinkled foil: small facets catching the light at random.
            let tint = base.alpha(1)
            linear(fills.count > 1 ? fills.map { $0.alpha(1) } : [tint.mix(.white, 0.4), tint, tint.mix(.black, 0.2), tint.mix(.white, 0.25)], 100 + (spinAngle - style.angle), r)
            var rng = Seeded(s: 0x2545F4914F6CDD1D)
            let step: CGFloat = 2.9
            let cols = Int(r.width / step) + 3, rows = Int(r.height / step) + 3
            var pts: [[CGPoint]] = []
            for j in 0..<rows {
                var row: [CGPoint] = []
                for i in 0..<cols {
                    row.append(CGPoint(x: r.minX - step + CGFloat(i) * step + (rng.next() - 0.5) * 1.6,
                                       y: r.minY - step + CGFloat(j) * step + (rng.next() - 0.5) * 1.6))
                }
                pts.append(row)
            }
            for j in 0..<(rows - 1) {
                for i in 0..<(cols - 1) {
                    for tri in [[pts[j][i], pts[j][i + 1], pts[j + 1][i]], [pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]] {
                        let v = rng.next()
                        ctx.setFillColor(v > 0.5 ? CGColor(gray: 1, alpha: (v - 0.5) * 1.0) : CGColor(gray: 0, alpha: (0.5 - v) * 0.42))
                        ctx.move(to: tri[0]); ctx.addLine(to: tri[1]); ctx.addLine(to: tri[2]); ctx.closePath()
                        ctx.fillPath()
                    }
                }
            }
            gloss(r, force: true)
        case .marble:
            // Stone: a pale ground, soft clouds and thin veins.
            let ground = base.alpha(1)
            let vein = fills.count > 1 ? fills[fills.count - 1].alpha(1) : (ground.luminance > 0.5 ? ground.mix(.black, 0.55) : ground.mix(.white, 0.8))
            ctx.setFillColor(ground.cg); ctx.fill(r)
            var rng = Seeded(s: 0x9E3779B97F4A7C15 ^ 0x5bd1e995)
            for _ in 0..<3 {
                radial(CGPoint(x: r.minX + rng.next() * r.width, y: r.minY + rng.next() * r.height), max(r.width, r.height) * 0.45, ground.mix(vein, 0.22), 0.7)
            }
            for i in 0..<5 {
                let y0 = r.minY + rng.next() * r.height, y1 = r.minY + rng.next() * r.height
                let p = CGMutablePath()
                p.move(to: CGPoint(x: r.minX - 1, y: y0))
                p.addCurve(to: CGPoint(x: r.maxX + 1, y: y1),
                           control1: CGPoint(x: r.minX + r.width * 0.35, y: y0 + (rng.next() - 0.5) * r.height * 0.8),
                           control2: CGPoint(x: r.minX + r.width * 0.65, y: y1 + (rng.next() - 0.5) * r.height * 0.8))
                ctx.addPath(p)
                ctx.setLineWidth(i < 2 ? 0.55 : 0.3)
                ctx.setStrokeColor(vein.alpha(i < 2 ? 0.7 : 0.45).cg)
                ctx.strokePath()
            }
            gloss(r, force: true, strength: 0.6)
        case .wood:
            // Wood: long wavy grain under a satin varnish.
            let light = base.alpha(1)
            let dark = fills.count > 1 ? fills[1].alpha(1) : light.mix(.black, 0.38)
            linear([light, light.mix(dark, 0.3), light.mix(.white, 0.06), light.mix(dark, 0.2)], 0, r)
            var rng = Seeded(s: 0xD1B54A32D192ED03)
            var x = r.minX - 2
            while x < r.maxX + 2 {
                let p = CGMutablePath()
                let amp = 0.3 + rng.next() * 0.5, ph = rng.next() * 6
                var y = r.minY - 1
                p.move(to: CGPoint(x: x, y: y))
                while y < r.maxY + 1 {
                    y += 0.8
                    p.addLine(to: CGPoint(x: x + amp * sin(y * 0.55 + ph) + 0.5 * sin(y * 0.17 + x * 0.3), y: y))
                }
                ctx.addPath(p)
                ctx.setLineWidth(0.25 + rng.next() * 0.5)
                ctx.setStrokeColor(dark.alpha(0.25 + 0.4 * rng.next()).cg)
                ctx.strokePath()
                x += 0.9 + rng.next() * 0.9
            }
            gloss(r, force: true, strength: 0.45)
        case .denim:
            // Denim: diagonal twill, flecks and a row of stitches inside the edge.
            linear(fills.map { $0.alpha(1) }, spinAngle, r)
            var x = r.minX - r.height
            var odd = false
            while x < r.maxX + 1 {
                ctx.move(to: CGPoint(x: x, y: r.maxY)); ctx.addLine(to: CGPoint(x: x + r.height * 0.6, y: r.minY))
                ctx.setLineWidth(0.34)
                ctx.setStrokeColor(odd ? CGColor(gray: 1, alpha: 0.14) : CGColor(gray: 0, alpha: 0.18))
                ctx.strokePath()
                x += 0.8; odd.toggle()
            }
            var rng = Seeded(s: 0x94D049BB133111EB)
            for _ in 0..<Int(r.width * r.height / 3) {
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.1 + 0.15 * rng.next()))
                ctx.fill(CGRect(x: r.minX + rng.next() * r.width, y: r.minY + rng.next() * r.height, width: 0.5, height: 0.35))
            }
            if min(r.width, r.height) > 7 {
                let solid = path.normalized(using: .winding)
                let thread = lum > 0.6 ? RGBA(0x2b3f66) : RGBA(0xf0a83a)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                ctx.addPath(solid)
                ctx.setLineDash(phase: 0, lengths: [1.1, 0.8])
                ctx.setLineWidth(3.0); ctx.setLineCap(.butt)
                ctx.setStrokeColor(thread.cg)
                ctx.strokePath()
                ctx.setLineDash(phase: 0, lengths: [])
                ctx.addPath(solid)
                ctx.setLineWidth(1.7)
                ctx.setBlendMode(.clear)
                ctx.strokePath()
                ctx.setBlendMode(.normal)
                ctx.endTransparencyLayer()
            }
        case .halftone:
            // Pop-art dots that grow from one corner to the other.
            let ink = fills.count > 1 ? fills[1].alpha(1) : (lum > 0.5 ? base.mix(.black, 0.45) : base.mix(.white, 0.6))
            ctx.setFillColor(base.alpha(1).cg); ctx.fill(r)
            ctx.setFillColor(ink.cg)
            let s: CGFloat = 2.2
            let c = CGPoint(x: r.midX, y: r.midY)
            let n = Int((r.width + r.height) / s) + 2
            for i in -n...n {
                for j in -n...n {
                    let p = CGPoint(x: c.x + (CGFloat(i) - CGFloat(j)) * s * 0.7071, y: c.y + (CGFloat(i) + CGFloat(j)) * s * 0.7071)
                    guard p.x > r.minX - s, p.x < r.maxX + s, p.y > r.minY - s, p.y < r.maxY + s else { continue }
                    let f = max(0, min(1, ((p.x - r.minX) / r.width + (p.y - r.minY) / r.height) / 2))
                    let rad = 0.18 + 0.95 * f
                    ctx.fillEllipse(in: CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2))
                }
            }
        case .aurora:
            // Night sky with slow ribbons of colour drifting through it.
            let pal: [RGBA] = fills.count > 1 ? fills.map { $0.alpha(1) } : [base.alpha(1), base.alpha(1).hueShifted(0.16), base.alpha(1).hueShifted(-0.2)]
            ctx.setFillColor((pal.last ?? base).mix(.black, 0.8).alpha(1).cg); ctx.fill(r)
            let big = max(r.width, r.height)
            for (i, col) in pal.enumerated() {
                let a = 2 * Double.pi * (t + Double(i) / Double(pal.count))
                let cc = CGPoint(x: r.midX + r.width * 0.38 * CGFloat(cos(a)), y: r.midY + r.height * 0.34 * CGFloat(sin(a + Double(i) * 1.7)))
                radial(cc, big * 0.46, col, 0.92)
            }
            var x = r.minX
            while x < r.maxX {
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.07))
                ctx.fill(CGRect(x: x, y: r.minY, width: 0.35, height: r.height))
                x += 1.1
            }
            gloss(r, force: true, strength: 0.5)
        default:
            return false
        }
        return true
    }

    func gloss(_ r: CGRect, force: Bool = false, strength: CGFloat = 1) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        if force {
            let colors = [CGColor(gray: 1, alpha: 0.62 * strength), CGColor(gray: 1, alpha: 0.08 * strength), CGColor(gray: 1, alpha: 0)] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.45, 0.6]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX + r.width * 0.3, y: r.maxY), options: [])
            }
            return
        }
        glossOld(r)
    }

    func glossOld(_ r: CGRect) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        if style.gloss || style.finish == .bevel || style.finish == .chrome {
            // Soft top highlight, like light hitting glass.
            let colors = [CGColor(gray: 1, alpha: 0.62), CGColor(gray: 1, alpha: 0.08), CGColor(gray: 1, alpha: 0)] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.45, 0.6]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX + r.width * 0.3, y: r.maxY), options: [])
            }
        }
        if style.motion == .shimmer {
            let pos = -0.4 + 1.8 * t
            let colors = [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 0.75), CGColor(gray: 1, alpha: 0)] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.5, 1]) {
                let x = r.minX + (r.width + r.height) * pos
                ctx.drawLinearGradient(g, start: CGPoint(x: x - 5, y: r.minY), end: CGPoint(x: x + 5, y: r.minY + 6), options: [])
            }
        }
    }

    /// White strokes drawn over a filled glyph (zoom plus/minus).
    func symbolLines(_ p: CGPath) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setLineWidth(1.9); ctx.setLineCap(.round)
        let dark = (fills.first?.luminance ?? 0) < 0.6
        ctx.setStrokeColor((dark ? RGBA.white : RGBA.black).alpha(0.95).cg)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: badges

    enum Badge { case plus, curl, forbidden, question, menu, up, down, upDown }

    func badge(_ kind: Badge, at center: CGPoint? = nil) {
        let c = center ?? badgeCenter
        let r: CGFloat = 5.4
        let color: RGBA
        switch kind {
        case .plus: color = RGBA(0x30c45a)
        case .forbidden: color = RGBA(0xff3b30)
        default: color = style.accent.luminance > 0.62 ? style.accent.mix(.black, 0.38) : style.accent
        }
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -0.8 * u), blur: 1.8 * u, color: CGColor(gray: 0, alpha: 0.35))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: c.x - r - 1.1, y: c.y - r - 1.1, width: (r + 1.1) * 2, height: (r + 1.1) * 2))
        ctx.setFillColor(color.cg)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.setLineWidth(1.5); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        switch kind {
        case .plus:
            ctx.move(to: CGPoint(x: c.x - 2.6, y: c.y)); ctx.addLine(to: CGPoint(x: c.x + 2.6, y: c.y))
            ctx.move(to: CGPoint(x: c.x, y: c.y - 2.6)); ctx.addLine(to: CGPoint(x: c.x, y: c.y + 2.6))
            ctx.strokePath()
        case .forbidden:
            ctx.setLineWidth(1.3)
            ctx.strokeEllipse(in: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6))
            ctx.move(to: CGPoint(x: c.x - 2.1, y: c.y + 2.1)); ctx.addLine(to: CGPoint(x: c.x + 2.1, y: c.y - 2.1))
            ctx.strokePath()
        case .curl:
            ctx.addArc(center: CGPoint(x: c.x + 0.6, y: c.y + 0.8), radius: 2.3, startAngle: .pi, endAngle: .pi * 1.75, clockwise: false)
            ctx.strokePath()
            let tipP = CGPoint(x: c.x + 2.9, y: c.y - 1.4)
            ctx.move(to: CGPoint(x: tipP.x - 2.2, y: tipP.y - 0.6)); ctx.addLine(to: tipP); ctx.addLine(to: CGPoint(x: tipP.x - 0.4, y: tipP.y + 2.1))
            ctx.strokePath()
            ctx.move(to: CGPoint(x: c.x - 1.7, y: c.y + 0.8)); ctx.addLine(to: CGPoint(x: c.x - 1.7, y: c.y + 2.8)); ctx.strokePath()
        case .question:
            text("?", at: c, size: 8.4)
        case .menu:
            ctx.setLineWidth(1.2)
            for dy in [-2.0, 0.0, 2.0] { ctx.move(to: CGPoint(x: c.x - 2.5, y: c.y + dy)); ctx.addLine(to: CGPoint(x: c.x + 2.5, y: c.y + dy)) }
            ctx.strokePath()
        case .up, .down, .upDown:
            func chevron(_ dir: CGFloat, _ oy: CGFloat) {
                ctx.move(to: CGPoint(x: c.x - 2.2, y: c.y + oy + 1.1 * dir))
                ctx.addLine(to: CGPoint(x: c.x, y: c.y + oy - 1.1 * dir))
                ctx.addLine(to: CGPoint(x: c.x + 2.2, y: c.y + oy + 1.1 * dir))
            }
            if kind == .up { chevron(1, 0) } else if kind == .down { chevron(-1, 0) } else { chevron(1, -1.6); chevron(-1, 1.6) }
            ctx.strokePath()
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    func text(_ s: String, at c: CGPoint, size: CGFloat) {
        let font = NSFont.systemFont(ofSize: size, weight: .heavy)
        let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor.white])
        let line = CTLineCreateWithAttributedString(attr)
        let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: c.x - b.width / 2 - b.minX, y: c.y + b.height / 2 + b.minY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // MARK: spinner

    func spinner(center c: CGPoint, radius r: CGFloat, width w: CGFloat, spin: Bool) {
        let colors = fills.count > 1 ? fills : [fills[0], fills[0]]
        let accentDot = fills.count == 1 && fills[0].luminance < 0.15 || fills[0].luminance > 0.9
        let ring = accentDot ? [style.accent, style.accent.hueShifted(0.08)] : colors
        ctx.saveGState()
        if let glow {
            ctx.setShadow(offset: .zero, blur: glowRadius * u, color: glow.cg)
        } else if style.shadow > 0 {
            ctx.setShadow(offset: CGSize(width: 0, height: -1 * u), blur: 2 * u, color: CGColor(gray: 0, alpha: style.shadow))
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        // Outline ring and faint track.
        ctx.setLineWidth(w + style.outlineWidth * 2)
        ctx.setStrokeColor(outline.cg)
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.setLineWidth(w)
        ctx.setBlendMode(.clear)
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.setBlendMode(.normal)
        ctx.setStrokeColor(ring[0].alpha(0.22).cg)
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        // Comet arc that fades from its head.
        let start = spin ? 2 * .pi * t : 0
        let segments = 40
        let sweep = 1.6 * Double.pi
        ctx.setLineCap(.butt)
        for i in 0..<segments {
            let f = Double(i) / Double(segments)
            let a0 = start + sweep * f
            let a1 = start + sweep * (f + 1.0 / Double(segments)) + 0.02
            let col = interpolate(ring, f).alpha(pow(f, 1.4))
            ctx.setStrokeColor(col.cg)
            ctx.addArc(center: c, radius: r, startAngle: a0, endAngle: a1, clockwise: false)
            ctx.strokePath()
        }
        // Rounded head.
        let head = start + sweep
        ctx.setFillColor(interpolate(ring, 1).cg)
        let hc = CGPoint(x: c.x + r * cos(head), y: c.y + r * sin(head))
        ctx.fillEllipse(in: CGRect(x: hc.x - w / 2, y: hc.y - w / 2, width: w, height: w))
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    func interpolate(_ cs: [RGBA], _ f: Double) -> RGBA {
        guard cs.count > 1 else { return cs[0] }
        let x = min(max(f, 0), 1) * Double(cs.count - 1)
        let i = min(Int(x), cs.count - 2)
        return cs[i].mix(cs[i + 1], x - Double(i))
    }
}

// MARK: - Paths

private enum Paths {
    static func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)
    }

    static func rotRect(_ c: CGPoint, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ deg: CGFloat) -> CGPath {
        var t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: deg * .pi / 180)
        return CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: &t)
    }

    static func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func ring(c: CGPoint, r: CGFloat, w: CGFloat) -> CGPath {
        circle(c, r).copy(strokingWithWidth: w, lineCap: .round, lineJoin: .round, miterLimit: 4)
    }

    static func polygon(_ pts: [CGPoint], radius: CGFloat, offset o: CGPoint = .zero, transform: CGAffineTransform = .identity) -> CGPath {
        let p = pts.map { CGPoint(x: $0.x + o.x, y: $0.y + o.y).applying(transform) }
        let path = CGMutablePath()
        let n = p.count
        let start = CGPoint(x: (p[n - 1].x + p[0].x) / 2, y: (p[n - 1].y + p[0].y) / 2)
        path.move(to: start)
        for i in 0..<n {
            path.addArc(tangent1End: p[i], tangent2End: p[(i + 1) % n], radius: radius)
        }
        path.closeSubpath()
        return path
    }

    static func union(_ parts: [CGPath]) -> CGPath {
        let m = CGMutablePath()
        for p in parts { m.addPath(p) }
        return m
    }

    // Pointers. The tip sits exactly on the hotspot.
    static func classicArrow(tip: CGPoint) -> CGPath {
        let p = CGMutablePath()
        let pts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 0, y: 16.8), .init(x: 4.0, y: 13.1), .init(x: 6.6, y: 19.3),
                              .init(x: 9.4, y: 18.2), .init(x: 6.9, y: 12.3), .init(x: 12.3, y: 12.3)]
        p.move(to: tip)
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: tip.x + q.x, y: tip.y + q.y)) }
        p.closeSubpath()
        return p
    }

    static func sleekArrow(tip: CGPoint) -> CGPath {
        polygon([.init(x: -0.3, y: -0.6), .init(x: 0.2, y: 16.4), .init(x: 4.8, y: 12.4), .init(x: 11.8, y: 11.8)], radius: 1.3, offset: tip)
    }

    static func softArrow(tip: CGPoint) -> CGPath {
        polygon([.init(x: -0.4, y: -0.7), .init(x: -0.2, y: 17.2), .init(x: 4.1, y: 13.4), .init(x: 6.7, y: 19.4),
                 .init(x: 9.6, y: 18.2), .init(x: 7.1, y: 12.4), .init(x: 12.8, y: 12.2)], radius: 1.5, offset: tip)
    }

    static func chunkyArrow(tip: CGPoint) -> CGPath {
        polygon([.init(x: -0.4, y: -0.6), .init(x: -0.2, y: 18.6), .init(x: 5.0, y: 14.6), .init(x: 8.0, y: 21.2),
                 .init(x: 12.2, y: 19.4), .init(x: 9.4, y: 13.4), .init(x: 15.6, y: 13.2)], radius: 1.8, offset: tip)
    }

    static func needle(tip: CGPoint) -> CGPath {
        polygon([.init(x: -0.3, y: -0.6), .init(x: 0.1, y: 20.2), .init(x: 3.4, y: 16.2), .init(x: 8.2, y: 16.0)], radius: 0.9, offset: tip)
    }

    static func triangle(tip: CGPoint) -> CGPath {
        polygon([.init(x: -0.5, y: -0.5), .init(x: 15.0, y: 5.6), .init(x: 5.6, y: 15.0)], radius: 1.4, offset: tip)
    }

    static func pin(tip: CGPoint) -> CGPath {
        // A teardrop with its point on the hotspot.
        let c = CGPoint(x: tip.x + 9.2, y: tip.y + 9.2)
        let m = CGMutablePath()
        m.addPath(circle(c, 7.4))
        m.addPath(rr(tip.x, tip.y, 9.2, 9.2, 0.9))
        return m
    }

    static func dart(tip: CGPoint) -> CGPath {
        polygon([.init(x: -0.5, y: -0.5), .init(x: 15.2, y: 6.4), .init(x: 7.6, y: 7.9), .init(x: 6.0, y: 15.4)], radius: 1.1, offset: tip)
    }

    // Point lists (tip at 0,0) of the original bodies, for the corner roundness knob.
    static let classicPts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 0, y: 16.8), .init(x: 4.0, y: 13.1), .init(x: 6.6, y: 19.3),
                                        .init(x: 9.4, y: 18.2), .init(x: 6.9, y: 12.3), .init(x: 12.3, y: 12.3)]
    static let softPts: [CGPoint] = [.init(x: 0, y: 0), .init(x: -0.2, y: 17.2), .init(x: 4.1, y: 13.4), .init(x: 6.7, y: 19.4),
                                     .init(x: 9.6, y: 18.2), .init(x: 7.1, y: 12.4), .init(x: 12.8, y: 12.2)]
    static let chunkyPts: [CGPoint] = [.init(x: 0, y: 0), .init(x: -0.2, y: 18.6), .init(x: 5.0, y: 14.6), .init(x: 8.0, y: 21.2),
                                       .init(x: 12.2, y: 19.4), .init(x: 9.4, y: 13.4), .init(x: 15.6, y: 13.2)]
    static let sleekPts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 0.2, y: 16.4), .init(x: 4.8, y: 12.4), .init(x: 11.8, y: 11.8)]
    static let needlePts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 0.1, y: 20.2), .init(x: 3.4, y: 16.2), .init(x: 8.2, y: 16.0)]
    static let trianglePts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 15.0, y: 5.6), .init(x: 5.6, y: 15.0)]
    static let dartPts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 15.2, y: 6.4), .init(x: 7.6, y: 7.9), .init(x: 6.0, y: 15.4)]

    /// Corner radii for the roundness knob: the tip stays sharper than the rest.
    static func cornerRadii(_ n: Int, _ c: CGFloat) -> [CGFloat] {
        (0..<n).map { $0 == 0 ? 0.2 + c * 1.5 : 0.25 + c * 3.4 }
    }

    /// A polygon with per-corner radii. pts are relative to the tip (index 0), along an axis
    /// rotated `axis` degrees. The tip vertex is pushed out so the rounded tip still lands on the hotspot.
    static func roundPoly(_ pts: [CGPoint], _ radii: [CGFloat], at o: CGPoint, axis: CGFloat = 0) -> CGPath {
        let rot = CGAffineTransform(rotationAngle: axis * .pi / 180)
        var p = pts.map { $0.applying(rot) }
        let n = p.count
        func sub(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
        func len(_ a: CGPoint) -> CGFloat { hypot(a.x, a.y) }
        func unit(_ a: CGPoint) -> CGPoint { let l = max(len(a), 0.0001); return CGPoint(x: a.x / l, y: a.y / l) }
        func angle(_ i: Int) -> CGFloat {
            let e1 = unit(sub(p[(i + n - 1) % n], p[i])), e2 = unit(sub(p[(i + 1) % n], p[i]))
            return acos(max(-1, min(1, e1.x * e2.x + e1.y * e2.y)))
        }
        var r = radii
        for i in 0..<n {
            let shortest = min(len(sub(p[(i + n - 1) % n], p[i])), len(sub(p[(i + 1) % n], p[i])))
            r[i] = max(0.05, min(r[i], 0.48 * shortest * tan(angle(i) / 2)))
        }
        let e1 = unit(sub(p[n - 1], p[0])), e2 = unit(sub(p[1], p[0]))
        let bis = unit(CGPoint(x: e1.x + e2.x, y: e1.y + e2.y))
        let d = r[0] / sin(angle(0) / 2) - r[0]
        p[0] = CGPoint(x: -bis.x * d, y: -bis.y * d)
        let path = CGMutablePath()
        let q = p.map { CGPoint(x: $0.x + o.x, y: $0.y + o.y) }
        path.move(to: CGPoint(x: (q[n - 1].x + q[0].x) / 2, y: (q[n - 1].y + q[0].y) / 2))
        for i in 0..<n { path.addArc(tangent1End: q[i], tangent2End: q[(i + 1) % n], radius: r[i]) }
        path.closeSubpath()
        return path
    }

    /// Places a path drawn along +x with its tip at the origin onto the canvas.
    static func place(_ p: CGPath, _ tip: CGPoint, _ axis: CGFloat) -> CGPath {
        var m = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: axis * .pi / 180)
        return p.copy(using: &m) ?? p
    }

    /// The swept copies that make the 3D side.
    static func extrude(_ p: CGPath, _ depth: CGFloat) -> CGPath {
        let m = CGMutablePath()
        let steps = max(2, Int((depth / 0.55).rounded(.up)))
        for k in 1...steps {
            let f = depth * CGFloat(k) / CGFloat(steps)
            m.addPath(p, transform: CGAffineTransform(translationX: f * 0.5, y: f * 0.87))
        }
        return m
    }

    static func swoosh(tip o: CGPoint) -> CGPath {
        let p = CGMutablePath()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x, y: o.y + y) }
        p.move(to: pt(0, 0))
        p.addLine(to: pt(0, 15.4))
        p.addQuadCurve(to: pt(1.5, 16.0), control: pt(0.1, 17.0))
        p.addLine(to: pt(4.7, 12.9))
        p.addQuadCurve(to: pt(10.6, 19.6), control: pt(6.2, 17.4))
        p.addQuadCurve(to: pt(12.0, 17.9), control: pt(12.4, 20.0))
        p.addQuadCurve(to: pt(8.0, 11.8), control: pt(9.0, 14.6))
        p.addLine(to: pt(12.4, 11.5))
        p.addQuadCurve(to: pt(12.6, 10.0), control: pt(14.0, 11.2))
        p.closeSubpath()
        return p
    }

    static func blade(tip o: CGPoint) -> CGPath {
        let p = CGMutablePath()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x, y: o.y + y) }
        p.move(to: pt(0, 0))
        p.addQuadCurve(to: pt(0.9, 20.2), control: pt(2.4, 9.6))
        p.addLine(to: pt(5.4, 13.6))
        p.addLine(to: pt(16.2, 11.4))
        p.addQuadCurve(to: pt(0, 0), control: pt(6.8, 6.6))
        p.closeSubpath()
        return p
    }

    static func drop(tip: CGPoint) -> CGPath {
        let p = CGMutablePath()
        let c = CGPoint(x: 11.4, y: 0), r: CGFloat = 6.4
        let phi = CGFloat.pi - acos(r / c.x)
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: c.x + r * cos(phi), y: -r * sin(phi)), control: CGPoint(x: 4.4, y: -1.7))
        p.addArc(center: c, radius: r, startAngle: -phi, endAngle: phi, clockwise: false)
        p.addQuadCurve(to: .zero, control: CGPoint(x: 4.4, y: 1.7))
        p.closeSubpath()
        return place(p, tip, 56)
    }

    static func heart(tip: CGPoint) -> CGPath {
        let lobe: CGFloat = 5.1, cx: CGFloat = 10.8, cy: CGFloat = 4.9
        let d = hypot(cx, cy)
        let a = atan2(cy, cx) + asin(lobe / d), tl = sqrt(d * d - lobe * lobe)
        let wedge = CGMutablePath()
        wedge.move(to: .zero)
        wedge.addLine(to: CGPoint(x: tl * cos(a), y: -tl * sin(a)))
        wedge.addLine(to: CGPoint(x: cx - 1.2, y: 0))
        wedge.addLine(to: CGPoint(x: tl * cos(a), y: tl * sin(a)))
        wedge.closeSubpath()
        let shape = wedge.union(circle(CGPoint(x: cx, y: -cy), lobe)).union(circle(CGPoint(x: cx, y: cy), lobe))
        return place(shape, tip, 45)
    }

    static func gem(tip: CGPoint, radii: [CGFloat]?) -> Body {
        let pts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 4.8, y: -4.9), .init(x: 16.4, y: -3.8), .init(x: 19.6, y: 0),
                              .init(x: 16.4, y: 3.8), .init(x: 4.8, y: 4.9)]
        let outline = roundPoly(pts, radii ?? [0.35, 0.6, 0.6, 0.9, 0.6, 0.6], at: .zero)
        func poly(_ q: [CGPoint]) -> CGPath { let m = CGMutablePath(); m.addLines(between: q); m.closeSubpath(); return m }
        let mid = CGPoint(x: 6.8, y: 0)
        let shades: [(CGPath, CGFloat)] = [
            (poly([.zero, pts[1], mid]), 0.42),
            (poly([pts[1], pts[2], pts[3], mid]), 0.2),
            (poly([mid, pts[3], pts[4], pts[5]]), -0.16),
            (poly([.zero, mid, pts[5]]), -0.06),
        ]
        let det = CGMutablePath()
        det.move(to: pts[1]); det.addLine(to: mid); det.addLine(to: pts[5])
        det.move(to: mid); det.addLine(to: CGPoint(x: 18.4, y: 0))
        var m = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: 60 * .pi / 180)
        return Body(path: outline.copy(using: &m)!, details: det.copy(using: &m),
                    shades: shades.map { ($0.0.copy(using: &m)!, $0.1) })
    }

    static func bubble(tip o: CGPoint) -> Body {
        let body = rr(o.x + 3.4, o.y + 4.0, 17.4, 13.6, 6.2)
        let tail = roundPoly([.init(x: 0, y: 0), .init(x: 10.0, y: 5.0), .init(x: 5.0, y: 10.2)], [0.35, 0.6, 0.6], at: o)
        let marks = CGMutablePath()
        for k in 0..<3 { marks.addEllipse(in: CGRect(x: o.x + 7.9 + CGFloat(k) * 3.9 - 1.15, y: o.y + 10.8 - 1.15, width: 2.3, height: 2.3)) }
        return Body(path: body.union(tail), marks: marks)
    }

    static func feather(tip: CGPoint) -> Body {
        let vane = CGMutablePath()
        vane.move(to: .zero)
        vane.addQuadCurve(to: CGPoint(x: 19.6, y: -0.8), control: CGPoint(x: 7.8, y: -9.6))
        vane.addQuadCurve(to: CGPoint(x: 15.8, y: 2.2), control: CGPoint(x: 19.0, y: 1.6))
        vane.addLine(to: CGPoint(x: 15.0, y: 1.4))
        vane.addQuadCurve(to: .zero, control: CGPoint(x: 9.0, y: 7.0))
        vane.closeSubpath()
        let shaft = rr(17.0, -0.75, 7.6, 1.5, 0.75)
        let det = CGMutablePath()
        det.move(to: CGPoint(x: 2.4, y: -0.3)); det.addQuadCurve(to: CGPoint(x: 18.0, y: 0), control: CGPoint(x: 10, y: -0.9))
        for (u, du, dv) in [(6.5, 2.6, -3.2), (10.5, 2.6, -3.6), (14.4, 2.0, -2.8), (8.2, 2.2, 2.6), (12.0, 1.8, 2.2)] as [(CGFloat, CGFloat, CGFloat)] {
            det.move(to: CGPoint(x: u, y: -0.5 * (u / 18))); det.addLine(to: CGPoint(x: u + du, y: dv))
        }
        var m = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: 62 * .pi / 180)
        return Body(path: vane.union(shaft).copy(using: &m)!, details: det.copy(using: &m))
    }

    static func plane(tip: CGPoint, radii: [CGFloat]?) -> Body {
        let pts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 20.0, y: -7.2), .init(x: 14.0, y: 1.0), .init(x: 17.6, y: 7.8)]
        let outline = roundPoly(pts, radii ?? [0.35, 0.8, 0.5, 0.8], at: .zero)
        func poly(_ q: [CGPoint]) -> CGPath { let m = CGMutablePath(); m.addLines(between: q); m.closeSubpath(); return m }
        let det = CGMutablePath()
        det.move(to: CGPoint(x: 1.0, y: 0.1)); det.addLine(to: pts[2])
        var m = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: 56 * .pi / 180)
        return Body(path: outline.copy(using: &m)!, details: det.copy(using: &m),
                    shades: [(poly([.zero, pts[1], pts[2]]).copy(using: &m)!, 0.2), (poly([.zero, pts[2], pts[3]]).copy(using: &m)!, -0.16)])
    }

    static func rocket(tip: CGPoint, flicker: CGFloat) -> Body {
        let hull = CGMutablePath()
        hull.move(to: .zero)
        hull.addQuadCurve(to: CGPoint(x: 7.6, y: -3.7), control: CGPoint(x: 3.0, y: -3.4))
        hull.addLine(to: CGPoint(x: 16.8, y: -3.5))
        hull.addQuadCurve(to: CGPoint(x: 16.8, y: 3.5), control: CGPoint(x: 18.4, y: 0))
        hull.addLine(to: CGPoint(x: 7.6, y: 3.7))
        hull.addQuadCurve(to: .zero, control: CGPoint(x: 3.0, y: 3.4))
        hull.closeSubpath()
        let finA = roundPoly([.init(x: 11.4, y: -3.4), .init(x: 18.6, y: -8.0), .init(x: 19.4, y: -7.4), .init(x: 18.0, y: -3.0)], [0.4, 0.6, 0.6, 0.4], at: .zero)
        let finB = roundPoly([.init(x: 11.4, y: 3.4), .init(x: 18.0, y: 3.0), .init(x: 19.4, y: 7.4), .init(x: 18.6, y: 8.0)], [0.4, 0.4, 0.6, 0.6], at: .zero)
        let nozzle = rr(16.4, -2.3, 2.8, 4.6, 0.8)
        let body = hull.union(finA).union(finB).union(nozzle)
        let window = ring(c: CGPoint(x: 9.2, y: 0), r: 1.9, w: 0.9).union(circle(CGPoint(x: 9.2, y: 0), 0.5))
        let flame = CGMutablePath()
        let L = 24.6 + flicker
        flame.move(to: CGPoint(x: 18.8, y: -1.9))
        flame.addQuadCurve(to: CGPoint(x: L, y: 0), control: CGPoint(x: 21.6, y: -2.2))
        flame.addQuadCurve(to: CGPoint(x: 18.8, y: 1.9), control: CGPoint(x: 21.6, y: 2.2))
        flame.closeSubpath()
        var m = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: 58 * .pi / 180)
        let band = CGMutablePath()
        band.addRect(CGRect(x: 13.4, y: -4, width: 1.0, height: 8))
        return Body(path: body.copy(using: &m)!, marks: window.copy(using: &m), shades: [(band.copy(using: &m)!, -0.14)], flame: flame.copy(using: &m))
    }

    static func ghost(tip: CGPoint) -> Body {
        let p = CGMutablePath()
        let w: CGFloat = 6.6, hem: CGFloat = 16.6
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: 7.4, y: -w), control: CGPoint(x: 1.0, y: -w))
        p.addLine(to: CGPoint(x: hem, y: -w))
        let n = 3
        for k in 0..<n {
            let v0 = -w + CGFloat(k) * 2 * w / CGFloat(n), v1 = v0 + 2 * w / CGFloat(n)
            p.addQuadCurve(to: CGPoint(x: hem, y: v1), control: CGPoint(x: hem + 4.4, y: (v0 + v1) / 2))
        }
        p.addLine(to: CGPoint(x: 7.4, y: w))
        p.addQuadCurve(to: .zero, control: CGPoint(x: 1.0, y: w))
        p.closeSubpath()
        let eyes = CGMutablePath()
        eyes.addEllipse(in: CGRect(x: 7.2, y: -3.6, width: 2.6, height: 2.0))
        eyes.addEllipse(in: CGRect(x: 7.2, y: 1.6, width: 2.6, height: 2.0))
        var m = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: 58 * .pi / 180)
        return Body(path: p.copy(using: &m)!, marks: eyes.copy(using: &m))
    }

    static func capsule(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> CGPath {
        rr(x - w / 2, y - h / 2, w, h, min(w, h) / 2)
    }

    static func ibeam(center c: CGPoint, rotated: Bool = false) -> CGPath {
        let parts = [
            rr(-4.6, -9.6, 9.2, 2.3, 1.15),
            rr(-1.1, -9.2, 2.2, 18.4, 0.6),
            rr(-4.6, 7.3, 9.2, 2.3, 1.15),
            rr(-2.8, -0.8, 5.6, 1.6, 0.8),
        ]
        let m = CGMutablePath()
        var t = CGAffineTransform(translationX: c.x, y: c.y)
        if rotated { t = t.rotated(by: .pi / 2) }
        for p in parts { m.addPath(p, transform: t) }
        return m
    }

    static func dotLink(c: CGPoint) -> CGPath {
        union([ring(c: c, r: 9.5, w: 2.4), circle(c, 3.6)])
    }

    // Hands.
    static func pointingHand() -> CGPath {
        union([
            rr(11.0, 2.8, 4.6, 15.5, 2.3),
            rr(15.3, 10.6, 4.2, 8.6, 2.1),
            rr(19.2, 11.8, 4.0, 8.0, 2.0),
            rr(22.9, 13.4, 3.6, 7.2, 1.8),
            rr(11.0, 14.6, 15.5, 13.6, 5.2),
            rotRect(CGPoint(x: 9.6, y: 20.2), 4.4, 9.6, 2.2, -42),
        ])
    }

    static func pointingDetails() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 15.4, y: 15.3)); p.addLine(to: CGPoint(x: 15.4, y: 18.4))
        p.move(to: CGPoint(x: 19.3, y: 16.4)); p.addLine(to: CGPoint(x: 19.3, y: 19.0))
        p.move(to: CGPoint(x: 22.9, y: 17.6)); p.addLine(to: CGPoint(x: 22.9, y: 19.6))
        return p
    }

    static func openHand() -> CGPath {
        union([
            rotRect(CGPoint(x: 12.0, y: 11.0), 4.0, 12.5, 2.0, -14),
            rotRect(CGPoint(x: 16.2, y: 9.0), 4.1, 13.5, 2.05, -3),
            rotRect(CGPoint(x: 20.3, y: 10.0), 3.9, 12.5, 1.95, 7),
            rotRect(CGPoint(x: 24.0, y: 13.2), 3.5, 10.0, 1.75, 18),
            rr(10.2, 13.6, 15.8, 13.8, 5.6),
            rotRect(CGPoint(x: 8.9, y: 19.6), 4.2, 10.4, 2.1, -50),
        ])
    }

    static func openDetails() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 14.3, y: 15.0)); p.addLine(to: CGPoint(x: 14.1, y: 17.6))
        p.move(to: CGPoint(x: 18.3, y: 14.8)); p.addLine(to: CGPoint(x: 18.3, y: 17.4))
        p.move(to: CGPoint(x: 22.2, y: 15.6)); p.addLine(to: CGPoint(x: 22.0, y: 18.0))
        return p
    }

    static func closedHand() -> CGPath {
        union([
            rr(9.8, 9.6, 4.1, 7.0, 2.05),
            rr(13.7, 8.8, 4.1, 7.6, 2.05),
            rr(17.6, 9.2, 4.0, 7.2, 2.0),
            rr(21.3, 10.4, 3.7, 6.6, 1.85),
            rr(9.6, 12.4, 15.8, 13.8, 5.6),
            rotRect(CGPoint(x: 9.2, y: 18.4), 4.0, 8.4, 2.0, -64),
        ])
    }

    static func closedDetails() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 13.8, y: 13.0)); p.addLine(to: CGPoint(x: 13.8, y: 15.6))
        p.move(to: CGPoint(x: 17.6, y: 13.0)); p.addLine(to: CGPoint(x: 17.6, y: 15.6))
        p.move(to: CGPoint(x: 21.3, y: 13.4)); p.addLine(to: CGPoint(x: 21.3, y: 15.8))
        return p
    }

    // Arrows for move and resize, built along the x axis then rotated.
    static func doubleArrow(length L: CGFloat) -> [CGPoint] {
        let hl: CGFloat = 6.2, hw: CGFloat = 7.6, t: CGFloat = 2.4
        return [.init(x: -L / 2, y: 0), .init(x: -L / 2 + hl, y: -hw / 2), .init(x: -L / 2 + hl, y: -t / 2),
                .init(x: L / 2 - hl, y: -t / 2), .init(x: L / 2 - hl, y: -hw / 2), .init(x: L / 2, y: 0),
                .init(x: L / 2 - hl, y: hw / 2), .init(x: L / 2 - hl, y: t / 2), .init(x: -L / 2 + hl, y: t / 2),
                .init(x: -L / 2 + hl, y: hw / 2)]
    }

    static func resize(c: CGPoint, angle: Double, both: Bool) -> CGPath {
        let rot = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: angle * .pi / 180)
        if both {
            let diag = Int(angle) % 90 != 0
            return polygon(doubleArrow(length: diag ? 19 : 21), radius: 0.5, transform: rot)
        }
        let L: CGFloat = 17, hl: CGFloat = 6.4, hw: CGFloat = 7.8, t: CGFloat = 2.4
        let arrow: [CGPoint] = [.init(x: L / 2, y: 0), .init(x: L / 2 - hl, y: -hw / 2), .init(x: L / 2 - hl, y: -t / 2),
                                .init(x: -L / 2 + 1.6, y: -t / 2), .init(x: -L / 2 + 1.6, y: t / 2),
                                .init(x: L / 2 - hl, y: t / 2), .init(x: L / 2 - hl, y: hw / 2)]
        let m = CGMutablePath()
        m.addPath(polygon(arrow, radius: 0.5, transform: rot))
        var bt = rot
        m.addPath(CGPath(roundedRect: CGRect(x: -L / 2 - 0.8, y: -6, width: 2.4, height: 12), cornerWidth: 1, cornerHeight: 1, transform: &bt))
        return m
    }

    static func fourWay(c: CGPoint, diagonal: Bool) -> CGPath {
        let a: CGFloat = diagonal ? 45 : 0
        let m = CGMutablePath()
        for extra: CGFloat in [0, 90] {
            let rot = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: (a + extra) * .pi / 180)
            m.addPath(polygon(doubleArrow(length: diagonal ? 22 : 23), radius: 0.5, transform: rot))
        }
        m.addPath(rr(c.x - 2.2, c.y - 2.2, 4.4, 4.4, 1))
        return m
    }

    static func crosshair(c: CGPoint, thin: Bool) -> CGPath {
        let t: CGFloat = thin ? 1.2 : 2.0, gap: CGFloat = thin ? 2.6 : 3.2, len: CGFloat = thin ? 11.5 : 10
        var parts = [
            rr(c.x - t / 2, c.y - len, t, len - gap, t / 2), rr(c.x - t / 2, c.y + gap, t, len - gap, t / 2),
            rr(c.x - len, c.y - t / 2, len - gap, t, t / 2), rr(c.x + gap, c.y - t / 2, len - gap, t, t / 2),
        ]
        if !thin { parts.append(circle(c, 1.3)) }
        return union(parts)
    }

    static func cell(c: CGPoint) -> CGPath {
        union([rr(c.x - 3.2, c.y - 10, 6.4, 20, 1.4), rr(c.x - 10, c.y - 3.2, 20, 6.4, 1.4)])
    }

    static func poof(c: CGPoint) -> CGPath {
        union([circle(CGPoint(x: c.x - 5, y: c.y + 2), 5), circle(CGPoint(x: c.x + 1, y: c.y - 3), 6.2),
               circle(CGPoint(x: c.x + 6, y: c.y + 2.5), 4.6), rr(c.x - 9, c.y + 1, 18, 6.4, 3.2)])
    }

    static func camera(c: CGPoint) -> CGPath {
        union([rr(c.x - 9, c.y - 5, 18, 12.5, 3), rr(c.x - 3.6, c.y - 7.6, 7.2, 3.6, 1.4)])
    }

    static func cameraDetails(c: CGPoint) -> CGPath {
        let p = CGMutablePath()
        p.addEllipse(in: CGRect(x: c.x - 3.2, y: c.y - 2.0, width: 6.4, height: 6.4))
        return p
    }

    static func brackets(c: CGPoint) -> CGPath {
        let m = CGMutablePath()
        let s: CGFloat = 13.5, l: CGFloat = 3.6, t: CGFloat = 1.6
        for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] {
            let x = c.x + CGFloat(sx) * s, y = c.y + CGFloat(sy) * s
            m.addPath(rr(sx < 0 ? x : x - t, sy < 0 ? y : y - l, t, l, t / 2))
            m.addPath(rr(sx < 0 ? x : x - l, sy < 0 ? y : y - t, l, t, t / 2))
        }
        return m
    }

    static func magnifier(c: CGPoint) -> CGPath {
        let m = CGMutablePath()
        m.addPath(circle(c, 8.2))
        m.addPath(rotRect(CGPoint(x: c.x + 9.6, y: c.y + 9.6), 3.6, 9, 1.8, -45))
        return m
    }

    static func plusMinus(c: CGPoint, plus: Bool, size s: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: c.x - s / 2, y: c.y)); p.addLine(to: CGPoint(x: c.x + s / 2, y: c.y))
        if plus { p.move(to: CGPoint(x: c.x, y: c.y - s / 2)); p.addLine(to: CGPoint(x: c.x, y: c.y + s / 2)) }
        return p
    }
}
