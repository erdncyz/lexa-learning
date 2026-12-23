import UIKit

/// Uzay Görevi çizimleri: bulutsu, gezegenler, roket ve göktaşları.
extension GameArt {
    /// Koyu gökyüzü, bulutsular, uzak yıldızlar ve gezegenler. `earth`: Dünya kubbesinin üstten mesafesi.
    static func spaceBackground(size: CGSize, earth: CGFloat) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x0C0D2B, 0x1B1650, 0x3A2272, 0x5B3A97], from: .zero, to: CGPoint(x: w * 0.2, y: h), locations: [0, 0.4, 0.75, 1])
            // Bulutsu
            for (x, y, r, color, alpha) in [(0.15, 0.36, 0.62, 0xE2489B, 0.34), (0.42, 0.48, 0.5, 0x8B4FE8, 0.42), (0.95, 0.28, 0.6, 0x2B8BE8, 0.34),
                                            (0.78, 0.6, 0.55, 0x27C1D9, 0.24), (0.08, 0.72, 0.5, 0x4B5BE8, 0.4), (0.3, 0.3, 0.22, 0xFFB0D8, 0.24)] as [(CGFloat, CGFloat, CGFloat, UInt32, CGFloat)] {
                glow(ctx, at: CGPoint(x: w * x, y: h * y), radius: w * r, color: color, alpha: alpha)
            }
            var rng = SeededGenerator(seed: 41)
            for _ in 0..<Int(w * h / 2600) {
                let r = CGFloat.random(in: 0.4...1.5, using: &rng)
                let tint: UInt32 = [0xFFFFFF, 0xCFE2FF, 0xFFE8C9].randomElement(using: &rng)!
                fill(ellipse(CGFloat.random(in: 0...w, using: &rng), CGFloat.random(in: 0...h, using: &rng), r), tint, alpha: CGFloat.random(in: 0.35...0.95, using: &rng))
            }
            for _ in 0..<7 {
                let p = CGPoint(x: CGFloat.random(in: 0...w, using: &rng), y: CGFloat.random(in: h * 0.3...h * 0.8, using: &rng))
                glow(ctx, at: p, radius: 8, color: 0xFFFFFF, alpha: 0.7)
                fill(ellipse(p.x, p.y, 1.6), 0xFFFFFF)
            }

            // Dünya
            let radius = max(w * 1.15, 420)
            let c = CGPoint(x: w / 2, y: earth + radius)
            for (extra, alpha) in [(46, 0.10), (30, 0.16), (16, 0.26), (7, 0.4)] as [(CGFloat, CGFloat)] {
                fill(ellipse(c.x, c.y, radius + extra), 0x6FD6FF, alpha: alpha)
            }
            let globe = ellipse(c.x, c.y, radius)
            inside(ctx, globe) {
                gradient(ctx, [0x7CE0FF, 0x2E9BE6, 0x1560B0], from: CGPoint(x: 0, y: earth), to: CGPoint(x: 0, y: earth + 190))
                for (x, y, rx, ry) in [(0.12, 60, 74, 34), (0.4, 34, 58, 17), (0.72, 58, 88, 30), (0.98, 88, 60, 34), (0.5, 122, 96, 34)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                    let land = lumpy(in: CGRect(x: w * x - rx, y: earth + y - ry, width: rx * 2, height: ry * 2), bumps: 11, depth: 0.42, rng: &rng)
                    paint(ctx, land, [0xA5E57C, 0x4DB564])
                    outline(land, 0xE9F7B8, 2, alpha: 0.55)
                }
                for (x, y, rx) in [(0.24, 22, 44), (0.6, 82, 56), (0.86, 28, 40), (0.05, 104, 50)] as [(CGFloat, CGFloat, CGFloat)] {
                    for (dx, dy, k) in [(0, 0, 1), (rx * 0.5, 4, 0.7), (-rx * 0.5, 5, 0.6)] as [(CGFloat, CGFloat, CGFloat)] {
                        fill(ellipse(w * x + dx, earth + y + dy, rx * 0.62 * k, 8 * k), 0xFFFFFF, alpha: 0.8)
                    }
                }
            }
            outline(globe, 0xD5F6FF, 2.5, alpha: 0.9)
        }
    }

    /// Halkalı gezegen ve krateri olan ay: arka planda yavaşça süzülür.
    static var ringedPlanet: UIImage {
        cached("ringed-planet", size: CGSize(width: 150, height: 96)) { ctx, _ in
            let c = CGPoint(x: 75, y: 48)
            @MainActor func ring(front: Bool) {
                place(ctx, at: c, rotation: -0.32) {
                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: -80, y: front ? 0 : -40, width: 160, height: 40))
                    outline(ellipse(0, 0, 60, 15), 0xFFD9A0, 7, alpha: 0.95)
                    outline(ellipse(0, 0, 68, 18), 0xE79BC8, 3.5, alpha: 0.85)
                    outline(ellipse(0, 0, 52, 11.5), 0xB77AE0, 2.5, alpha: 0.8)
                    ctx.restoreGState()
                }
            }
            ring(front: false)
            let ball = ellipse(c.x, c.y, 34)
            inside(ctx, ball) {
                radial(ctx, [0xFFE3B0, 0xF7A65B, 0xC4527A, 0x7A2E6E], center: c, radius: 40, focus: CGPoint(x: c.x - 12, y: c.y - 14))
                place(ctx, at: c, rotation: -0.32) {
                    for (y, t) in [(-16, 5), (-3, 7), (12, 5)] as [(CGFloat, CGFloat)] {
                        fill(UIBezierPath(rect: CGRect(x: -40, y: y, width: 80, height: t)), 0xFFF0CF, alpha: 0.22)
                    }
                }
            }
            ring(front: true)
        }
    }

    static var moon: UIImage {
        cached("moon", size: CGSize(width: 70, height: 70)) { ctx, _ in
            glow(ctx, at: CGPoint(x: 35, y: 35), radius: 35, color: 0xDCE6FF, alpha: 0.45)
            let ball = ellipse(35, 35, 23)
            inside(ctx, ball) {
                radial(ctx, [0xFFFFFF, 0xD5DCEE, 0x8E99BC], center: CGPoint(x: 36, y: 36), radius: 27, focus: CGPoint(x: 26, y: 25))
                for (x, y, r) in [(28, 30, 5), (42, 40, 6.5), (30, 47, 3.5), (45, 26, 3)] as [(CGFloat, CGFloat, CGFloat)] {
                    fill(ellipse(x, y, r), 0xA6B0CC, alpha: 0.8)
                    fill(ellipse(x + 0.8, y + 1, r * 0.8), 0xC5CDE2, alpha: 0.9)
                }
            }
        }
    }

    // MARK: Roket

    static let rocketSize = CGSize(width: 76, height: 104)

    /// Yukarı bakan roket; penceresinde mavi yaratık oturur.
    static var rocket: UIImage {
        cached("rocket", size: rocketSize) { ctx, _ in
            for side in [-1, 1] as [CGFloat] {
                let fin = UIBezierPath()
                fin.move(to: CGPoint(x: 38 + side * 17, y: 56))
                fin.addQuadCurve(to: CGPoint(x: 38 + side * 34, y: 90), controlPoint: CGPoint(x: 38 + side * 33, y: 66))
                fin.addQuadCurve(to: CGPoint(x: 38 + side * 14, y: 86), controlPoint: CGPoint(x: 38 + side * 24, y: 80))
                fin.close()
                paint(ctx, fin, [0xFF7A6B, 0xD9343F], stroke: 0x6E1420, width: 2.6)
            }
            let nozzle = UIBezierPath(roundedRect: CGRect(x: 26, y: 84, width: 24, height: 12), cornerRadius: 4)
            paint(ctx, nozzle, [0x8A93A6, 0x4A5266], stroke: 0x252B3B, width: 2.4)
            let hull = UIBezierPath()
            hull.move(to: CGPoint(x: 38, y: 3))
            hull.addCurve(to: CGPoint(x: 55, y: 88), controlPoint1: CGPoint(x: 60, y: 22), controlPoint2: CGPoint(x: 64, y: 62))
            hull.addQuadCurve(to: CGPoint(x: 21, y: 88), controlPoint: CGPoint(x: 38, y: 93))
            hull.addCurve(to: CGPoint(x: 38, y: 3), controlPoint1: CGPoint(x: 12, y: 62), controlPoint2: CGPoint(x: 16, y: 22))
            hull.close()
            paint(ctx, hull, [0xFFFFFF, 0xF1F5FB, 0xB9C5D8], horizontal: true)
            inside(ctx, hull) {
                let nose = UIBezierPath()
                nose.move(to: CGPoint(x: 0, y: 0))
                nose.addLine(to: CGPoint(x: 76, y: 0))
                nose.addLine(to: CGPoint(x: 76, y: 25))
                nose.addQuadCurve(to: CGPoint(x: 0, y: 25), controlPoint: CGPoint(x: 38, y: 33))
                nose.close()
                paint(ctx, nose, [0xFF8A78, 0xE0414B], stroke: 0x6E1420, width: 2)
                let belt = UIBezierPath()
                belt.move(to: CGPoint(x: 10, y: 76))
                belt.addQuadCurve(to: CGPoint(x: 66, y: 76), controlPoint: CGPoint(x: 38, y: 82))
                outline(belt, 0xE0414B, 5)
                fill(ellipse(27, 46, 3.4, 34), 0xFFFFFF, alpha: 0.75)
            }
            outline(hull, 0x2A3350, 2.6)
            // Pencere ve pilot
            let window = ellipse(38, 49, 14)
            inside(ctx, window) {
                gradient(ctx, [0x9CE6FF, 0x3C86D8], from: CGPoint(x: 0, y: 34), to: CGPoint(x: 0, y: 64))
                creature(0).draw(in: CGRect(x: 22, y: 34, width: 32, height: 35))
                fill(ellipse(32, 41, 5.5, 3), 0xFFFFFF, alpha: 0.55)
            }
            outline(window, 0x2A3350, 6)
            outline(window, 0xF5C24A, 3)
        }
    }

    static var rocketFlame: UIImage {
        cached("rocket-flame", size: CGSize(width: 34, height: 54)) { ctx, _ in
            for (w, h, top, bottom) in [(15, 50, 0xFFB13B, 0xF0484A), (10, 36, 0xFFE27A, 0xFF9A2B), (5, 22, 0xFFFFFF, 0xFFF1B0)] as [(CGFloat, CGFloat, UInt32, UInt32)] {
                let p = UIBezierPath()
                p.move(to: CGPoint(x: 17 - w, y: 2))
                p.addCurve(to: CGPoint(x: 17, y: h), controlPoint1: CGPoint(x: 17 - w * 1.15, y: h * 0.45), controlPoint2: CGPoint(x: 17 - w * 0.3, y: h * 0.7))
                p.addCurve(to: CGPoint(x: 17 + w, y: 2), controlPoint1: CGPoint(x: 17 + w * 0.3, y: h * 0.7), controlPoint2: CGPoint(x: 17 + w * 1.15, y: h * 0.45))
                p.close()
                paint(ctx, p, [top, bottom])
            }
        }
    }

    static var laserBolt: UIImage {
        cached("laser-bolt", size: CGSize(width: 34, height: 66)) { ctx, _ in
            ctx.setShadow(offset: .zero, blur: 11, color: UIColor(hex: 0x3BE8FF).cgColor)
            fill(UIBezierPath(roundedRect: CGRect(x: 12, y: 10, width: 10, height: 46), cornerRadius: 5), 0x6FF2FF)
            fill(UIBezierPath(roundedRect: CGRect(x: 14.5, y: 12, width: 5, height: 40), cornerRadius: 2.5), 0xFFFFFF)
        }
    }

    // MARK: Göktaşları

    struct MeteorStyle {
        let rock: [UInt32]
        let crater: UInt32
        let dark: UInt32
        /// Etiketin çerçevesi. Yeşil kullanılmaz: yeşil çerçeve "doğru cevap" demektir.
        let ring: UInt32
    }

    static let meteorStyles: [MeteorStyle] = [
        MeteorStyle(rock: [0xE3B089, 0xA86A45], crater: 0x7E4A2C, dark: 0x43230F, ring: 0xD9803A),
        MeteorStyle(rock: [0xB9C4E8, 0x6E7DB5], crater: 0x4D5A93, dark: 0x232B57, ring: 0x5C74D6),
        MeteorStyle(rock: [0xD9A3E6, 0x8E54B5], crater: 0x683590, dark: 0x351452, ring: 0xA452D8),
        MeteorStyle(rock: [0x9FDCC4, 0x4B9E8A], crater: 0x2F7666, dark: 0x103F36, ring: 0x149FB8)
    ]

    /// Dönen kaya. Işık ayrı katmandadır (`meteorShade`), böylece kaya döndükçe ışık yer değiştirmez.
    static func meteor(_ index: Int) -> UIImage {
        let s = meteorStyles[index % meteorStyles.count]
        return cached("meteor-\(index)", size: CGSize(width: 84, height: 84)) { ctx, _ in
            var rng = SeededGenerator(seed: UInt64(index * 17 + 5))
            let rock = lumpy(in: CGRect(x: 4, y: 4, width: 76, height: 76), bumps: 11, depth: 0.16, rng: &rng)
            inside(ctx, rock) {
                radial(ctx, s.rock, center: CGPoint(x: 42, y: 42), radius: 42)
                for (x, y, r) in [(28, 30, 9), (54, 26, 6), (58, 52, 10), (34, 58, 7), (20, 48, 4), (44, 42, 4)] as [(CGFloat, CGFloat, CGFloat)] {
                    fill(ellipse(x, y, r), s.crater)
                    fill(ellipse(x + r * 0.14, y + r * 0.2, r * 0.78), s.rock[1], alpha: 0.75)
                }
            }
            outline(rock, s.dark, 3)
        }
    }

    static var meteorShade: UIImage {
        cached("meteor-shade", size: CGSize(width: 84, height: 84)) { ctx, _ in
            inside(ctx, ellipse(42, 42, 35)) {
                glow(ctx, at: CGPoint(x: 27, y: 58), radius: 34, color: 0xFFC46B, alpha: 0.6)
                glow(ctx, at: CGPoint(x: 60, y: 20), radius: 40, color: 0x000022, alpha: 0.38)
            }
        }
    }

    static var emberTrail: UIImage {
        cached("ember", size: CGSize(width: 48, height: 48)) { ctx, _ in
            glow(ctx, at: CGPoint(x: 24, y: 24), radius: 24, color: 0xFF7A2B, alpha: 0.9)
            glow(ctx, at: CGPoint(x: 24, y: 24), radius: 13, color: 0xFFE9A0, alpha: 0.9)
        }
    }

    static func meteorShard(_ index: Int, _ part: Int) -> UIImage {
        let s = meteorStyles[index % meteorStyles.count]
        return cached("shard-\(index)-\(part)", size: CGSize(width: 30, height: 30)) { ctx, _ in
            var rng = SeededGenerator(seed: UInt64(part * 13 + 3))
            paint(ctx, lumpy(in: CGRect(x: 3, y: 3, width: 24, height: 24), bumps: 6, depth: 0.45, rng: &rng), s.rock, stroke: s.dark, width: 2.2)
        }
    }

    static var satellite: UIImage {
        cached("satellite", size: CGSize(width: 90, height: 44)) { ctx, _ in
            for side in [-1, 1] as [CGFloat] {
                let panel = UIBezierPath(roundedRect: CGRect(x: side < 0 ? 4 : 60, y: 11, width: 26, height: 20), cornerRadius: 2)
                paint(ctx, panel, [0x6FB3FF, 0x2A5BC0], stroke: 0x16245A, width: 2)
                for i in 1..<3 {
                    let x = panel.bounds.minX + panel.bounds.width * CGFloat(i) / 3
                    outline(line([CGPoint(x: x, y: 12), CGPoint(x: x, y: 30)]), 0xCFE4FF, 1, alpha: 0.7)
                }
                outline(line([CGPoint(x: panel.bounds.minX, y: 21), CGPoint(x: panel.bounds.maxX, y: 21)]), 0xCFE4FF, 1, alpha: 0.7)
                outline(line([CGPoint(x: 45 + side * 9, y: 21), CGPoint(x: 45 + side * 16, y: 21)]), 0x5B6480, 3)
            }
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 35, y: 9, width: 20, height: 25), cornerRadius: 5), [0xFFF2C9, 0xE3B04B], stroke: 0x5A3C0C, width: 2)
            outline(line([CGPoint(x: 45, y: 9), CGPoint(x: 45, y: 3)]), 0x5A3C0C, 2)
            fill(ellipse(45, 3, 2.4), 0xFF5C6A)
        }
    }
}
