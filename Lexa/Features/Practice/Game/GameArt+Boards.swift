import UIKit

/// Hafıza Kartları, Harf Çarkı ve Kelime Avı'nın arka planları ve kart arkası.
extension GameArt {
    // MARK: Arka planlar

    /// Hafıza Kartları: yıldızlı, bulutlu mor bir gece.
    static func magicNight(size: CGSize) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x2C1F73, 0x4B36A8, 0x7F57CF, 0xC58BE6], from: .zero, to: CGPoint(x: 0, y: h), locations: [0, 0.35, 0.72, 1])
            glow(ctx, at: CGPoint(x: w * 0.5, y: h * 0.52), radius: max(w, h) * 0.55, color: 0xB48CFF, alpha: 0.5)
            var rng = SeededGenerator(seed: 12)
            // İnce baklava deseni
            let step: CGFloat = 46
            for row in 0..<Int(h / step * 2) + 2 {
                for column in 0..<Int(w / step) + 2 {
                    let c = CGPoint(x: CGFloat(column) * step + (row.isMultiple(of: 2) ? 0 : step / 2), y: CGFloat(row) * step / 2)
                    let diamond = line([CGPoint(x: c.x, y: c.y - 7), CGPoint(x: c.x + 5, y: c.y), CGPoint(x: c.x, y: c.y + 7), CGPoint(x: c.x - 5, y: c.y)])
                    diamond.close()
                    fill(diamond, 0xFFFFFF, alpha: 0.045)
                }
            }
            for i in 0..<Int(w * h / 5200) {
                let p = CGPoint(x: .random(in: 0...w, using: &rng), y: .random(in: 0...h * 0.8, using: &rng))
                if i.isMultiple(of: 7) {
                    let side = CGFloat.random(in: 12...22, using: &rng)
                    sparkle.draw(in: CGRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side), blendMode: .normal, alpha: 0.85)
                } else {
                    fill(ellipse(p.x, p.y, .random(in: 0.6...1.8, using: &rng)), 0xFFFFFF, alpha: .random(in: 0.3...0.9, using: &rng))
                }
            }
            // Hilal
            // Dar ekranda canlarla puan arasında, geniş ekranda kartın sağında durur.
            let moon = w < 600 ? CGPoint(x: w * 0.59, y: h > 750 ? 86 : 43) : CGPoint(x: w * 0.86, y: h * 0.075)
            glow(ctx, at: moon, radius: 70, color: 0xFFEFB0, alpha: 0.6)
            let crescent = UIBezierPath(arcCenter: moon, radius: 24, startAngle: -.pi * 0.62, endAngle: .pi * 0.62, clockwise: true)
            crescent.addQuadCurve(to: CGPoint(x: moon.x + cos(-.pi * 0.62) * 24, y: moon.y + sin(-.pi * 0.62) * 24), controlPoint: CGPoint(x: moon.x + 13, y: moon.y))
            paint(ctx, crescent, [0xFFF8D2, 0xFFD974])
            // Bulut denizi
            for (base, color, alpha) in [(0.86, 0xA878E0, 0.55), (0.92, 0xC79BEE, 0.7), (0.975, 0xE8CDFB, 0.85)] as [(CGFloat, UInt32, CGFloat)] {
                let sea = UIBezierPath()
                var x: CGFloat = -30
                while x < w + 30 {
                    let r = CGFloat.random(in: 26...52, using: &rng)
                    sea.append(ellipse(x, h * base + r * 0.7, r, r * 0.8))
                    x += r * 1.1
                }
                sea.append(UIBezierPath(rect: CGRect(x: 0, y: h * base + 26, width: w, height: h)))
                sea.usesEvenOddFillRule = false
                fill(sea, color, alpha: alpha)
            }
        }
    }

    /// Harf Çarkı: güneşin doğduğu dağ gölü; çarkın durduğu alt yarı koyudur.
    static func lagoon(size: CGSize) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x6FD0E8, 0xBDF0EA, 0xFFF0C2, 0xFFD9A0], from: .zero, to: CGPoint(x: 0, y: h * 0.52), locations: [0, 0.45, 0.8, 1])
            let sun = CGPoint(x: w * 0.5, y: h * 0.4)
            glow(ctx, at: sun, radius: w * 0.8, color: 0xFFF7CF, alpha: 0.95)
            fill(ellipse(sun.x, sun.y, 44), 0xFFFBE6)
            for (y, color, bottom, amp, waves, phase) in [(0.41, 0xA9DDD6, 0xD3F0E2, 44, 3.2, 0.5), (0.47, 0x6FC2BC, 0xA8E0D0, 36, 4.1, 2.1), (0.525, 0x3FA5A1, 0x6FC7B8, 26, 5.2, 4.0)] as [(CGFloat, UInt32, UInt32, CGFloat, CGFloat, CGFloat)] {
                paint(ctx, ridge(width: w, base: h * y, amp: amp, waves: waves, phase: phase, bottom: h * 0.62), [color, bottom])
            }
            // Göl
            let lake = CGRect(x: 0, y: h * 0.56, width: w, height: h * 0.44)
            gradient(ctx, [0x6FD3C9, 0x2A9C98, 0x12676F, 0x0C4B59], from: CGPoint(x: 0, y: lake.minY), to: CGPoint(x: 0, y: h), locations: [0, 0.25, 0.7, 1], clip: lake)
            var rng = SeededGenerator(seed: 27)
            for i in 0..<26 {
                let y = lake.minY + 6 + CGFloat(i) * 5, reach = 60 - CGFloat(i) * 1.4
                outline(line([CGPoint(x: sun.x - reach * .random(in: 0.3...1, using: &rng), y: y), CGPoint(x: sun.x + reach * .random(in: 0.3...1, using: &rng), y: y)]), 0xFFF3C4, 2.2, alpha: 0.5 - CGFloat(i) * 0.016)
            }
            for _ in 0..<Int(w / 9) {
                let x = CGFloat.random(in: 0...w, using: &rng), y = CGFloat.random(in: lake.minY + 20...h, using: &rng), l = CGFloat.random(in: 10...40, using: &rng)
                outline(line([CGPoint(x: x, y: y), CGPoint(x: x + l, y: y)]), 0xFFFFFF, 1.8, alpha: .random(in: 0.05...0.18, using: &rng))
            }
            for (x, height, lean) in [(0.02, 150, 26), (0.1, 110, 30), (0.98, 170, -30), (0.9, 118, -26)] as [(CGFloat, CGFloat, CGFloat)] {
                palm(ctx, at: CGPoint(x: w * x, y: h * 0.585), height: height, lean: lean, trunk: 0x2B6F6C, leaf: 0x237A74)
            }
            fill(ridge(width: w, base: h * 0.575, amp: 5, waves: 7, phase: 1, bottom: h * 0.592), 0x1F6E6A)
        }
    }

    /// Kelime Avı: güneş vuran ahşap masa, köşelerde kalem ve yapraklar.
    static func woodenDesk(size: CGSize) -> UIImage {
        canvas(size) { ctx, w, h in
            var rng = SeededGenerator(seed: 33)
            let plank = max(74, w / 5)
            var x: CGFloat = 0, i = 0
            while x < w {
                let r = CGRect(x: x, y: 0, width: plank, height: h)
                gradient(ctx, [[0xF3D3A2, 0xE4B679], [0xEEC993, 0xDDAB6B], [0xF6DBAF, 0xE8BD84]][i % 3], from: CGPoint(x: r.minX, y: 0), to: CGPoint(x: r.maxX, y: 0), clip: r)
                ctx.saveGState()
                ctx.clip(to: r)
                for _ in 0..<7 {
                    let gx = r.minX + .random(in: 4...plank - 4, using: &rng)
                    let grain = UIBezierPath()
                    grain.move(to: CGPoint(x: gx, y: -10))
                    grain.addCurve(to: CGPoint(x: gx + .random(in: -10...10, using: &rng), y: h + 10), controlPoint1: CGPoint(x: gx + .random(in: -16...16, using: &rng), y: h * 0.33), controlPoint2: CGPoint(x: gx + .random(in: -16...16, using: &rng), y: h * 0.66))
                    outline(grain, 0xB07C42, .random(in: 1...2.2, using: &rng), alpha: 0.24)
                }
                for _ in 0..<2 where Bool.random(using: &rng) {
                    let knot = CGPoint(x: r.minX + .random(in: 18...plank - 18, using: &rng), y: .random(in: 30...h - 30, using: &rng))
                    for k in 0..<3 { outline(ellipse(knot.x, knot.y, 4 + CGFloat(k) * 4, 7 + CGFloat(k) * 7), 0x9C6A34, 1.6, alpha: 0.3) }
                }
                ctx.restoreGState()
                fill(UIBezierPath(rect: CGRect(x: r.maxX - 1.5, y: 0, width: 3, height: h)), 0x8A5A2B, alpha: 0.45)
                x += plank
                i += 1
            }
            glow(ctx, at: CGPoint(x: w * 0.2, y: 0), radius: h * 0.8, color: 0xFFFBE0, alpha: 0.65)
            // Pencereden düşen yaprak gölgeleri
            for (cx, cy, turn) in [(1.02, 0.02, 2.5), (0.9, 0.1, 2.2), (1.04, 0.2, 2.9), (-0.04, 0.94, -0.6), (0.1, 1.02, -1.1)] as [(CGFloat, CGFloat, CGFloat)] {
                place(ctx, at: CGPoint(x: w * cx, y: h * cy), rotation: turn) {
                    let leaf = UIBezierPath()
                    leaf.move(to: .zero)
                    leaf.addQuadCurve(to: CGPoint(x: 150, y: 0), controlPoint: CGPoint(x: 70, y: -54))
                    leaf.addQuadCurve(to: .zero, controlPoint: CGPoint(x: 70, y: 54))
                    fill(leaf, 0x5E7A3A, alpha: 0.2)
                }
            }
            place(ctx, at: CGPoint(x: w - 62, y: h - 30), rotation: -0.62) { pencil(ctx) }
        }
    }

    private static func pencil(_ ctx: CGContext) {
        let body = UIBezierPath(rect: CGRect(x: -70, y: -8, width: 124, height: 16))
        fill(UIBezierPath(roundedRect: CGRect(x: -84, y: -2, width: 164, height: 16), cornerRadius: 7), 0x5A3A18, alpha: 0.28)
        paint(ctx, body, [0xFFD95E, 0xF2AE24, 0xD98C12], stroke: 0x6E4705, width: 2)
        fill(UIBezierPath(rect: CGRect(x: -70, y: -3, width: 124, height: 3)), 0xFFFFFF, alpha: 0.4)
        let tip = line([CGPoint(x: 54, y: -8), CGPoint(x: 78, y: 0), CGPoint(x: 54, y: 8)])
        tip.close()
        paint(ctx, tip, [0xFFE6C4, 0xE9C08E], stroke: 0x6E4705, width: 2)
        let lead = line([CGPoint(x: 69, y: -3), CGPoint(x: 78, y: 0), CGPoint(x: 69, y: 3)])
        lead.close()
        fill(lead, 0x33302E)
        paint(ctx, UIBezierPath(rect: CGRect(x: -78, y: -8, width: 10, height: 16)), [0xF2F5FA, 0x98A2B8], stroke: 0x4A4F5C, width: 1.8)
        paint(ctx, UIBezierPath(roundedRect: CGRect(x: -92, y: -8, width: 15, height: 16), cornerRadius: 5), [0xFFB3C4, 0xF0688C], stroke: 0x7F2442, width: 2)
    }

    // MARK: Kart

    /// Hafıza kartının arkası: yıldızlı mor desen.
    static func cardBack(size: CGSize) -> UIImage {
        cached("card-back-\(Int(size.width))x\(Int(size.height))", size: size) { ctx, size in
            let w = size.width, h = size.height
            let card = UIBezierPath(roundedRect: CGRect(x: 1.5, y: 1.5, width: w - 3, height: h - 3), cornerRadius: 16)
            inside(ctx, card) {
                gradient(ctx, [0xFF9ACB, 0xC264E8, 0x6B4BE8], from: .zero, to: CGPoint(x: w * 0.7, y: h))
                let step: CGFloat = 18
                for row in 0..<Int(h / step * 2) + 2 {
                    for column in 0..<Int(w / step) + 2 {
                        let c = CGPoint(x: CGFloat(column) * step + (row.isMultiple(of: 2) ? 0 : step / 2), y: CGFloat(row) * step / 2)
                        let diamond = line([CGPoint(x: c.x, y: c.y - 5), CGPoint(x: c.x + 5, y: c.y), CGPoint(x: c.x, y: c.y + 5), CGPoint(x: c.x - 5, y: c.y)])
                        diamond.close()
                        fill(diamond, 0xFFFFFF, alpha: 0.13)
                    }
                }
                // Çapraz parıltı
                for (from, to) in [(0, 0.5), (0.62, 0.76)] as [(CGFloat, CGFloat)] {
                    let sheen = line([CGPoint(x: w * from, y: 0), CGPoint(x: w * to, y: 0), CGPoint(x: w * (to - 0.95), y: h), CGPoint(x: w * (from - 0.95), y: h)])
                    sheen.close()
                    fill(sheen, 0xFFFFFF, alpha: 0.11)
                }
            }
            outline(UIBezierPath(roundedRect: CGRect(x: 8, y: 8, width: w - 16, height: h - 16), cornerRadius: 11), 0xFFFFFF, 2, alpha: 0.65)
            outline(card, 0x2A1B5E, 2.8)
            let c = CGPoint(x: w / 2, y: h / 2), r = min(w, h) * 0.25
            glow(ctx, at: c, radius: r * 1.8, color: 0xFFFFFF, alpha: 0.5)
            paint(ctx, ellipse(c.x, c.y, r), [0xFFFFFF, 0xEBDDFF], stroke: 0x2A1B5E, width: 2.6)
            star(at: CGPoint(x: c.x, y: c.y + r * 0.04), radius: r * 0.68, color: 0xFFC93B, stroke: 0x9A6206)
            for (x, y) in [(18, 18), (w - 18, 18), (18, h - 18), (w - 18, h - 18)] as [(CGFloat, CGFloat)] {
                star(at: CGPoint(x: x, y: y), radius: 5, color: 0xFFF0A8)
            }
        }
    }
}
