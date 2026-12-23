import UIKit

/// Köprü Kur çizimleri: kanyon, şelale, asma köprü, kelime kalasları ve kâşif.
extension GameArt {
    /// Işıklı gökyüzü ve soluk uzak dağlar. `horizon`: ufkun üstten mesafesi.
    static func canyonSky(size: CGSize, horizon: CGFloat) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x5FB9EE, 0xA9E0F5, 0xFFF3D6, 0xD8F0E6], from: .zero, to: CGPoint(x: 0, y: h), locations: [0, 0.36, 0.62, 1])
            let sun = CGPoint(x: w * 0.76, y: horizon - 210)
            glow(ctx, at: sun, radius: w * 0.75, color: 0xFFF7CF, alpha: 0.95)
            fill(ellipse(sun.x, sun.y, 30), 0xFFFDF0)
            ctx.saveGState()
            ctx.setBlendMode(.softLight)
            for i in 0..<7 {
                place(ctx, at: sun, rotation: 1.15 + CGFloat(i) * 0.23) {
                    let ray = line([CGPoint(x: 26, y: -5), CGPoint(x: h, y: -46), CGPoint(x: h, y: 46), CGPoint(x: 26, y: 5)])
                    ray.close()
                    fill(ray, 0xFFFFFF, alpha: 0.32)
                }
            }
            ctx.restoreGState()
            paint(ctx, ridge(width: w, base: horizon - 96, amp: 44, waves: 3.4, phase: 0.9, bottom: h), [0xB4D9EC, 0xDDF1F0])
        }
    }

    /// Yan yana dizildiğinde eki belli olmayan sırt; `waves` tam sayı sıklıklardır.
    private static func tiledRidge(width: CGFloat, base: CGFloat, waves: [(count: CGFloat, amp: CGFloat, phase: CGFloat)], bottom: CGFloat) -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0, y: bottom))
        for x in stride(from: CGFloat(0), through: width, by: 4) {
            p.addLine(to: CGPoint(x: x, y: base - waves.reduce(0) { $0 + $1.amp * sin(x / width * .pi * 2 * $1.count + $1.phase) }))
        }
        p.addLine(to: CGPoint(x: width, y: bottom))
        p.close()
        return p
    }

    /// Kanyonun arka duvarı: `depth` 0 sisli uzak sırt, 1 ağaçlı yakın yamaç.
    static func canyonWall(width: CGFloat, height: CGFloat, depth: Int) -> UIImage {
        canvas(CGSize(width: width, height: height)) { ctx, w, h in
            var rng = SeededGenerator(seed: depth == 0 ? 3 : 14)
            if depth == 0 {
                paint(ctx, tiledRidge(width: w, base: h * 0.3, waves: [(2, h * 0.1, 0.4), (5, h * 0.035, 2)], bottom: h), [0x86C4C9, 0xC3E6DD])
                return
            }
            let slope = tiledRidge(width: w, base: h * 0.34, waves: [(1, h * 0.12, 2.2), (3, h * 0.06, 0.3)], bottom: h)
            paint(ctx, slope, [0x5FB393, 0x8FD0B4, 0xC9EBDD])
            inside(ctx, slope) {
                for _ in 0..<Int(w / 16) {
                    let x = CGFloat.random(in: 20...w - 20, using: &rng), y = CGFloat.random(in: h * 0.2...h * 0.75, using: &rng)
                    let r = CGFloat.random(in: 12...24, using: &rng)
                    fill(ellipse(x, y, r, r * 0.8), 0x4A9F80, alpha: 0.38)
                    fill(ellipse(x - r * 0.25, y - r * 0.25, r * 0.55, r * 0.4), 0xA6E3BD, alpha: 0.5)
                }
            }
            // Sırt çizgisindeki çamlar
            for i in 0..<Int(w / 22) {
                let x = CGFloat(i) * 22 + .random(in: 2...16, using: &rng)
                let t = x / w * .pi * 2
                let y = h * 0.34 - h * 0.12 * sin(t + 2.2) - h * 0.06 * sin(t * 3 + 0.3) + 5
                let s = CGFloat.random(in: 0.7...1.25, using: &rng)
                for k in 0..<3 {
                    let ky = y - CGFloat(k) * 9 * s, kw = (11 - CGFloat(k) * 2.6) * s
                    let tier = line([CGPoint(x: x - kw, y: ky), CGPoint(x: x, y: ky - 17 * s), CGPoint(x: x + kw, y: ky)])
                    tier.close()
                    fill(tier, k == 2 ? 0x5DB592 : 0x469A7C)
                }
            }
        }
    }

    /// Aşağı akan şelale; kenarları yumuşar.
    static let waterfallShader = """
    void main() {
        vec2 p = v_tex_coord;
        float x = p.x * 7.0;
        float lane = sin(x * 2.6 + sin(p.y * 5.0 + u_time) * 0.25) * 0.5 + 0.5;
        float seed = fract(sin(floor(x * 2.0) * 12.9898) * 43758.5453);
        float f = fract(p.y * 1.3 + u_time * (0.75 + seed * 0.25) + seed);
        float streak = smoothstep(0.25, 0.5, f) * (1.0 - smoothstep(0.55, 0.95, f));
        vec3 color = mix(vec3(0.50, 0.82, 0.95), vec3(1.0), clamp(0.3 * lane + 0.6 * streak, 0.0, 1.0));
        float edge = smoothstep(0.0, 0.16, p.x) * smoothstep(1.0, 0.84, p.x) * smoothstep(1.0, 0.97, p.y);
        gl_FragColor = vec4(color, 1.0) * edge * v_color_mix.a;
    }
    """

    /// Çimenli kaya sütunu. Görüntü iki yanda 18 pt taşar; çimin yürünen kenarı üstten `pillarDeck` aşağıdadır.
    static let pillarDeck: CGFloat = 20

    static func canyonPillar(width: CGFloat, height: CGFloat, variant: Int) -> UIImage {
        cached("pillar-\(variant)-\(Int(width))-\(Int(height))", size: CGSize(width: width + 36, height: height)) { ctx, size in
            let l: CGFloat = 18, r = l + width, top = pillarDeck, h = size.height
            var rng = SeededGenerator(seed: UInt64(41 + variant * 7))
            let rock = UIBezierPath()
            rock.move(to: CGPoint(x: l + 2, y: top + 4))
            rock.addLine(to: CGPoint(x: r - 2, y: top + 4))
            var y = top + 4
            var right: [CGPoint] = [], left: [CGPoint] = []
            while y < h {
                y += .random(in: 34...62, using: &rng)
                let k = min(1, y / h)
                right.append(CGPoint(x: r - 7 + k * 20 + .random(in: -5...4, using: &rng), y: y))
                left.append(CGPoint(x: l + 7 - k * 20 + .random(in: -4...5, using: &rng), y: y))
            }
            right.forEach { rock.addLine(to: $0) }
            left.reversed().forEach { rock.addLine(to: $0) }
            rock.close()
            inside(ctx, rock) {
                gradient(ctx, [0xF7C48A, 0xDD9355, 0xA85E3C, 0x74412F], from: CGPoint(x: 0, y: top), to: CGPoint(x: 0, y: h), locations: [0, 0.25, 0.65, 1])
                var band = top + 30
                while band < h {
                    let wave = UIBezierPath()
                    wave.move(to: CGPoint(x: -4, y: band))
                    wave.addCurve(to: CGPoint(x: size.width + 4, y: band + .random(in: -7...7, using: &rng)), controlPoint1: CGPoint(x: size.width * 0.3, y: band + 9), controlPoint2: CGPoint(x: size.width * 0.65, y: band - 9))
                    outline(wave, 0x7A4326, 2.2, alpha: 0.35)
                    outline(wave.offset(y: 4), 0xFFE2B5, 1.8, alpha: 0.4)
                    band += .random(in: 26...46, using: &rng)
                }
                fill(UIBezierPath(rect: CGRect(x: r - width * 0.24, y: 0, width: width, height: h)), 0x3A1C12, alpha: 0.2)
                fill(UIBezierPath(rect: CGRect(x: 0, y: 0, width: l + width * 0.14, height: h)), 0xFFFFFF, alpha: 0.18)
            }
            outline(rock, 0x54301C, 2.8)
            // Sarkan sarmaşıklar
            for k in 0..<3 {
                let x = l + width * (0.16 + 0.33 * CGFloat(k)) + .random(in: -6...6, using: &rng), length = CGFloat.random(in: 26...64, using: &rng)
                let vine = UIBezierPath()
                vine.move(to: CGPoint(x: x, y: top + 10))
                vine.addQuadCurve(to: CGPoint(x: x + 3, y: top + 12 + length), controlPoint: CGPoint(x: x - 7, y: top + length * 0.6))
                outline(vine, 0x2F7D3A, 2.6)
                for j in 0..<Int(length / 11) {
                    fill(ellipse(x + (j.isMultiple(of: 2) ? 4 : -5), top + 18 + CGFloat(j) * 11, 4.4, 3), 0x5FBF58)
                }
            }
            // Çim örtü: alt kenarı püsküllü
            let grass = UIBezierPath()
            grass.move(to: CGPoint(x: l - 8, y: top + 2))
            grass.addCurve(to: CGPoint(x: r + 8, y: top + 2), controlPoint1: CGPoint(x: l + width * 0.25, y: top - 7), controlPoint2: CGPoint(x: r - width * 0.25, y: top - 7))
            var x = r + 8
            while x > l - 8 {
                let next = max(l - 8, x - .random(in: 11...17, using: &rng))
                grass.addQuadCurve(to: CGPoint(x: next, y: top + 11), controlPoint: CGPoint(x: (x + next) / 2, y: top + .random(in: 19...31, using: &rng)))
                x = next
            }
            grass.close()
            paint(ctx, grass, [0xB9F07C, 0x58B84E], stroke: 0x276B2C, width: 2.6)
            for _ in 0..<5 {
                let fx = CGFloat.random(in: l + 4...r - 4, using: &rng)
                fill(ellipse(fx, top + .random(in: 1...6, using: &rng), 2.6), [0xFFFFFF, 0xFFD23F, 0xFF8FB8][Int.random(in: 0..<3, using: &rng)])
            }
        }
    }

    // MARK: Köprü

    static let bridgeMargin: CGFloat = 20
    static let bridgeDeck: CGFloat = 74

    /// Köprü yolunun, uçlarına göre sarkması (`t`: 0 sol uç, 1 sağ uç).
    static func bridgeSag(_ t: CGFloat, span: CGFloat) -> CGFloat { span * 0.075 * 4 * t * (1 - t) }

    /// Ortasında `gap` genişliğinde tahtaları eksik asma köprü.
    static func ropeBridge(span: CGFloat, gap: CGFloat) -> UIImage {
        cached("rope-bridge-\(Int(span))-\(Int(gap))", size: CGSize(width: span + bridgeMargin * 2, height: bridgeDeck + span * 0.075 + 24)) { ctx, _ in
            @MainActor func point(_ t: CGFloat, lift: CGFloat) -> CGPoint {
                CGPoint(x: bridgeMargin + span * t, y: bridgeDeck - lift + bridgeSag(t, span: span) * (lift > 20 ? 1.35 : 1))
            }
            @MainActor func rope(_ lift: CGFloat) -> UIBezierPath { line((0...30).map { point(CGFloat($0) / 30, lift: lift) }) }
            // Tutunma halatı ve askılar
            for i in 1..<14 {
                let t = CGFloat(i) / 14
                outline(line([point(t, lift: 40), point(t, lift: 0)]), 0x6B4522, 2.4)
            }
            for lift in [40, 4] as [CGFloat] {
                outline(rope(lift), 0x54341A, 5)
                outline(rope(lift), 0xE2B679, 2.4)
            }
            // Yol tahtaları (boşluk dışında)
            let count = Int(span / 17)
            for i in 0..<count {
                let t = (CGFloat(i) + 0.5) / CGFloat(count)
                guard abs(t - 0.5) * span > gap / 2 + 6 else { continue }
                let slope = atan(span * 0.075 * 4 * (1 - 2 * t) / span)
                place(ctx, at: point(t, lift: 0), rotation: slope) {
                    paint(ctx, UIBezierPath(roundedRect: CGRect(x: -7.4, y: -3, width: 14.8, height: 12), cornerRadius: 3), i.isMultiple(of: 2) ? [0xE8B273, 0xB67B41] : [0xDCA263, 0xA66D37], stroke: 0x54341A, width: 2)
                }
            }
            for t in [0, 1] as [CGFloat] {
                let base = point(t, lift: 0)
                let post = UIBezierPath(roundedRect: CGRect(x: base.x - 6, y: base.y - 52, width: 12, height: 62), cornerRadius: 4)
                paint(ctx, post, [0xCB8D50, 0x8A5527], horizontal: true, stroke: 0x3F2410, width: 2.6)
                for dy in [-40, -4] as [CGFloat] {
                    paint(ctx, UIBezierPath(roundedRect: CGRect(x: base.x - 8, y: base.y + dy - 4, width: 16, height: 8), cornerRadius: 3), [0xF2D09A, 0xC99A5C], stroke: 0x54341A, width: 1.8)
                }
                paint(ctx, ellipse(base.x, base.y - 53, 7, 5), [0xE5B173, 0xB67B41], stroke: 0x3F2410, width: 2)
            }
        }
    }

    /// Üzerine kelime yazılan kalas.
    static func wordPlank(_ variant: Int, size: CGSize) -> UIImage {
        cached("word-plank-\(variant)-\(Int(size.width))", size: CGSize(width: size.width + 8, height: size.height + 8)) { ctx, _ in
            let r = CGRect(x: 4, y: 3, width: size.width, height: size.height)
            let board = UIBezierPath(roundedRect: r, cornerRadius: 10)
            fill(board.offset(y: 4), 0x2A1608, alpha: 0.35)
            paint(ctx, board, [[0xFFE7B8, 0xEDBE78], [0xFFDFC0, 0xEBAE7C], [0xF8EBBF, 0xDFC27C]][variant % 3])
            inside(ctx, board) {
                var rng = SeededGenerator(seed: UInt64(60 + variant))
                for i in 0..<5 {
                    let y = r.minY + r.height * (0.14 + 0.18 * CGFloat(i))
                    let grain = UIBezierPath()
                    grain.move(to: CGPoint(x: r.minX - 4, y: y))
                    grain.addCurve(to: CGPoint(x: r.maxX + 4, y: y + .random(in: -3...3, using: &rng)), controlPoint1: CGPoint(x: r.minX + r.width * 0.35, y: y + .random(in: -6...6, using: &rng)), controlPoint2: CGPoint(x: r.minX + r.width * 0.7, y: y + .random(in: -6...6, using: &rng)))
                    outline(grain, 0xB37A3C, 1.5, alpha: 0.4)
                }
                fill(UIBezierPath(rect: CGRect(x: r.minX, y: r.minY, width: r.width, height: 5)), 0xFFFFFF, alpha: 0.45)
                fill(UIBezierPath(rect: CGRect(x: r.minX, y: r.maxY - 6, width: r.width, height: 6)), 0x7A4A1C, alpha: 0.25)
            }
            outline(board, 0x54341A, 2.8)
            for x in [r.minX + 9, r.maxX - 9] { paint(ctx, ellipse(x, r.midY, 3), [0xE9EDF5, 0x8D96A8], stroke: 0x3A3F4C, width: 1.2) }
        }
    }

    // MARK: Kâşif

    static var safariHat: UIImage {
        cached("safari-hat", size: CGSize(width: 74, height: 38)) { ctx, _ in
            let crown = UIBezierPath()
            crown.move(to: CGPoint(x: 17, y: 27))
            crown.addCurve(to: CGPoint(x: 57, y: 27), controlPoint1: CGPoint(x: 17, y: -4), controlPoint2: CGPoint(x: 57, y: -4))
            crown.close()
            paint(ctx, ellipse(37, 28, 35, 7.5), [0xE9D6A6, 0xB99A5C], stroke: 0x54401C, width: 2.4)
            paint(ctx, crown, [0xF7E9C2, 0xCDB072], stroke: 0x54401C, width: 2.4)
            inside(ctx, crown) {
                let band = UIBezierPath()
                band.move(to: CGPoint(x: 14, y: 23))
                band.addQuadCurve(to: CGPoint(x: 60, y: 23), controlPoint: CGPoint(x: 37, y: 29))
                outline(band, 0x7A5230, 6)
                fill(ellipse(30, 10, 7, 4), 0xFFFFFF, alpha: 0.5)
            }
            outline(crown, 0x54401C, 2.4)
        }
    }

    static var backpack: UIImage {
        cached("backpack", size: CGSize(width: 40, height: 46)) { ctx, _ in
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 7, y: 2, width: 26, height: 12), cornerRadius: 6), [0x8FD3F7, 0x4A9BDB], stroke: 0x1C4680, width: 2)
            let bag = UIBezierPath(roundedRect: CGRect(x: 4, y: 9, width: 32, height: 35), cornerRadius: 9)
            paint(ctx, bag, [0xFF8C7C, 0xD93A4C], stroke: 0x6E1226, width: 2.4)
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 9, y: 26, width: 22, height: 14), cornerRadius: 4), [0xFFB3A6, 0xE8505E], stroke: 0x6E1226, width: 1.8)
            fill(ellipse(20, 29, 2), 0xFFE27A)
        }
    }

    static var parachute: UIImage {
        cached("parachute", size: CGSize(width: 112, height: 106)) { ctx, _ in
            for x in [8, 34, 56, 78, 104] as [CGFloat] { outline(line([CGPoint(x: x, y: 48), CGPoint(x: 56, y: 104)]), 0x3A3F4C, 1.6) }
            let top = UIBezierPath()
            top.move(to: CGPoint(x: 4, y: 50))
            top.addCurve(to: CGPoint(x: 108, y: 50), controlPoint1: CGPoint(x: 6, y: -14), controlPoint2: CGPoint(x: 106, y: -14))
            for i in 0..<4 { top.addQuadCurve(to: CGPoint(x: 108 - CGFloat(i + 1) * 26, y: 50), controlPoint: CGPoint(x: 95 - CGFloat(i) * 26, y: 40)) }
            top.close()
            inside(ctx, top) {
                gradient(ctx, [0xFF8C7C, 0xE0304A], from: .zero, to: CGPoint(x: 0, y: 52))
                for side in [-1, 1] as [CGFloat] {
                    let panel = UIBezierPath()
                    panel.move(to: CGPoint(x: 56, y: 0))
                    panel.addQuadCurve(to: CGPoint(x: 56 + side * 26, y: 52), controlPoint: CGPoint(x: 56 + side * 26, y: 14))
                    panel.addLine(to: CGPoint(x: 56 + side * 54, y: 52))
                    panel.addQuadCurve(to: CGPoint(x: 56, y: 0), controlPoint: CGPoint(x: 56 + side * 46, y: 6))
                    fill(panel, 0xFFFFFF, alpha: 0.92)
                }
                fill(ellipse(36, 14, 13, 6), 0xFFFFFF, alpha: 0.45)
            }
            outline(top, 0x6E1226, 2.6)
        }
    }

    static func river(width: CGFloat, height: CGFloat) -> UIImage {
        canvas(CGSize(width: width, height: height)) { ctx, w, h in
            gradient(ctx, [0x7FE0E8, 0x34AFCF, 0x1B7FAE], from: .zero, to: CGPoint(x: 0, y: h), locations: [0, 0.4, 1])
            var rng = SeededGenerator(seed: 8)
            for _ in 0..<Int(w / 12) {
                let x = CGFloat.random(in: 0...w, using: &rng), y = CGFloat.random(in: 10...h, using: &rng), l = CGFloat.random(in: 12...34, using: &rng)
                outline(line([CGPoint(x: x, y: y), CGPoint(x: x + l, y: y)]), 0xFFFFFF, 2.4, alpha: .random(in: 0.15...0.4, using: &rng))
            }
        }
    }
}

private extension UIBezierPath {
    func offset(x: CGFloat = 0, y: CGFloat = 0) -> UIBezierPath {
        let copy = UIBezierPath(cgPath: cgPath)
        copy.apply(CGAffineTransform(translationX: x, y: y))
        return copy
    }
}
