import UIKit

/// Kule Yap çizimleri: şehir, vinç ve kat kat yükselen apartman.
extension GameArt {
    struct FloorStyle {
        let wall: [UInt32]
        let trim: UInt32
        let edge: UInt32
        /// Etiketin çerçevesi. Yeşil kullanılmaz: yeşil çerçeve "doğru cevap" demektir.
        let ring: UInt32
    }

    static let floorStyles: [FloorStyle] = [
        FloorStyle(wall: [0xFFB9C9, 0xF0688C], trim: 0xFFE6EC, edge: 0x7F2442, ring: 0xE4558F),
        FloorStyle(wall: [0xA5D8FF, 0x4397EE], trim: 0xE4F3FF, edge: 0x1C4680, ring: 0x3B8BEB),
        FloorStyle(wall: [0xFFE595, 0xF6AC2C], trim: 0xFFF7DB, edge: 0x825004, ring: 0xEBA312),
        FloorStyle(wall: [0xAEEFCB, 0x3FB787], trim: 0xE8FCF1, edge: 0x13563D, ring: 0x149FB8),
        FloorStyle(wall: [0xD9CAFF, 0x916EEB], trim: 0xF3EEFF, edge: 0x412888, ring: 0x8564E0)
    ]

    /// Kat bloğunun çizildiği taban ölçü; `size` buna göre büyütülür.
    static let floorBase = CGSize(width: 132, height: 76)

    /// Bir apartman katı: üstte üç pencere, altta tabela yeri.
    static func towerFloor(_ index: Int, size: CGSize) -> UIImage {
        let s = floorStyles[index % floorStyles.count]
        return cached("floor-\(index)-\(Int(size.width))", size: size) { ctx, _ in
            ctx.scaleBy(x: size.width / floorBase.width, y: size.height / floorBase.height)
            let wall = UIBezierPath(roundedRect: CGRect(x: 4, y: 5, width: 124, height: 68), cornerRadius: 5)
            paint(ctx, wall, s.wall)
            inside(ctx, wall) {
                for (x, y) in [(8, 48), (22, 62), (112, 50), (102, 63), (60, 47), (44, 58), (84, 57), (12, 30), (116, 24)] as [(CGFloat, CGFloat)] {
                    fill(UIBezierPath(roundedRect: CGRect(x: x, y: y, width: 13, height: 5), cornerRadius: 1.5), 0xFFFFFF, alpha: 0.28)
                }
                fill(UIBezierPath(rect: CGRect(x: 4, y: 5, width: 7, height: 70)), 0xFFFFFF, alpha: 0.22)
                fill(UIBezierPath(rect: CGRect(x: 120, y: 5, width: 9, height: 70)), 0x000000, alpha: 0.1)
            }
            outline(wall, s.edge, 2.6)
            for slot in 0..<3 { window(ctx, at: CGPoint(x: 16 + CGFloat(slot) * 38, y: 13), style: s, content: (index * 2 + slot) % 5, face: index + slot) }
            // Üst ve alt silmeler
            for y in [0.8, 69.2] as [CGFloat] {
                paint(ctx, UIBezierPath(roundedRect: CGRect(x: 1.3, y: y, width: 129.4, height: 6.4), cornerRadius: 3), [s.trim, s.wall[0]], stroke: s.edge, width: 2)
            }
        }
    }

    private static func window(_ ctx: CGContext, at p: CGPoint, style s: FloorStyle, content: Int, face: Int) {
        let frame = UIBezierPath(roundedRect: CGRect(x: p.x, y: p.y, width: 24, height: 27), cornerRadius: 6)
        paint(ctx, frame, [0xFFFFFF, s.trim], stroke: s.edge, width: 2)
        let glass = UIBezierPath(roundedRect: CGRect(x: p.x + 3, y: p.y + 3, width: 18, height: 21), cornerRadius: 4)
        paint(ctx, glass, content == 2 ? [0xFFF3B8, 0xFFD15C] : [0x8FD3F7, 0x4A9BDB])
        inside(ctx, glass) {
            switch content {
            case 0, 3: creature(face % 3).draw(in: CGRect(x: p.x - 1, y: p.y + 5, width: 26, height: 28))
            case 1:
                for side in [0, 1] as [CGFloat] {
                    let curtain = UIBezierPath()
                    let x = p.x + 3 + side * 18
                    curtain.move(to: CGPoint(x: x, y: p.y + 2))
                    curtain.addLine(to: CGPoint(x: p.x + 12, y: p.y + 2))
                    curtain.addQuadCurve(to: CGPoint(x: x, y: p.y + 19), controlPoint: CGPoint(x: x + (side == 0 ? 6 : -6), y: p.y + 12))
                    curtain.close()
                    paint(ctx, curtain, [0xFFFFFF, s.wall[0]])
                }
            default: break
            }
            let shine = line([CGPoint(x: p.x + 5, y: p.y + 14), CGPoint(x: p.x + 13, y: p.y + 4)])
            outline(shine, 0xFFFFFF, 2.4, alpha: 0.6)
        }
        outline(glass, s.edge, 1.4)
        if content == 4 {
            // Çiçekli pencere önü
            for (i, x) in [5, 12, 19].enumerated() {
                fill(ellipse(p.x + CGFloat(x), p.y + 23, 4.4, 3.4), 0x4FB35A)
                fill(ellipse(p.x + CGFloat(x), p.y + 20.5, 2.6), [0xFF7FA8, 0xFFFFFF, 0xFFD23F][i])
            }
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: p.x - 1, y: p.y + 24, width: 26, height: 6), cornerRadius: 2), [0xD98A55, 0xA85F30], stroke: s.edge, width: 1.4)
        }
    }

    /// Kulenin giriş katı.
    static func towerLobby(size: CGSize) -> UIImage {
        cached("tower-lobby-\(Int(size.width))", size: size) { ctx, _ in
            ctx.scaleBy(x: size.width / 170, y: size.height / 72)
            let wall = UIBezierPath(roundedRect: CGRect(x: 10, y: 8, width: 150, height: 66), cornerRadius: 5)
            paint(ctx, wall, [0xF6EFE2, 0xD9C7A8], stroke: 0x54402A, width: 2.6)
            for x in [20, 128] as [CGFloat] {
                let glass = UIBezierPath(roundedRect: CGRect(x: x, y: 30, width: 22, height: 28), cornerRadius: 5)
                paint(ctx, glass, [0xFFF0B0, 0xFFCF5E], stroke: 0x54402A, width: 2.2)
                outline(line([CGPoint(x: x + 5, y: 46), CGPoint(x: x + 14, y: 34)]), 0xFFFFFF, 2.6, alpha: 0.7)
            }
            let door = UIBezierPath(roundedRect: CGRect(x: 62, y: 28, width: 46, height: 46), cornerRadius: 6)
            paint(ctx, door, [0x7FD0F0, 0x3E88C4], stroke: 0x54402A, width: 2.6)
            outline(line([CGPoint(x: 85, y: 28), CGPoint(x: 85, y: 72)]), 0x54402A, 2.4)
            for x in [80, 90] as [CGFloat] { outline(line([CGPoint(x: x, y: 48), CGPoint(x: x, y: 56)]), 0xFFE07A, 2.6) }
            // Çizgili tente
            let awning = UIBezierPath()
            awning.move(to: CGPoint(x: 56, y: 14))
            awning.addLine(to: CGPoint(x: 114, y: 14))
            awning.addLine(to: CGPoint(x: 120, y: 30))
            for i in 0..<6 { awning.addQuadCurve(to: CGPoint(x: 120 - CGFloat(i + 1) * 70 / 6, y: 30), controlPoint: CGPoint(x: 120 - (CGFloat(i) + 0.5) * 70 / 6, y: 39)) }
            awning.close()
            inside(ctx, awning) {
                for i in 0..<7 { fill(UIBezierPath(rect: CGRect(x: 50 + CGFloat(i) * 70 / 6, y: 10, width: 70 / 6, height: 32)), i.isMultiple(of: 2) ? 0xF0435A : 0xFFFFFF) }
            }
            outline(awning, 0x54402A, 2.4)
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 4, y: 2, width: 162, height: 9), cornerRadius: 4), [0xFFFFFF, 0xE4D6BC], stroke: 0x54402A, width: 2.4)
            for x in [10, 150] as [CGFloat] {
                var rng = SeededGenerator(seed: 5)
                paint(ctx, lumpy(in: CGRect(x: x - 9, y: 50, width: 30, height: 26), bumps: 9, depth: 0.16, rng: &rng), [0x8FD863, 0x3E9440], stroke: 0x225A24, width: 2)
            }
        }
    }

    static var rooftop: UIImage {
        cached("rooftop", size: CGSize(width: 96, height: 84)) { ctx, _ in
            outline(line([CGPoint(x: 48, y: 82), CGPoint(x: 48, y: 8)]), 0x33405C, 6)
            outline(line([CGPoint(x: 48, y: 82), CGPoint(x: 48, y: 8)]), 0xDCE5F2, 2.8)
            let flag = UIBezierPath()
            flag.move(to: CGPoint(x: 50, y: 10))
            flag.addCurve(to: CGPoint(x: 92, y: 16), controlPoint1: CGPoint(x: 64, y: 2), controlPoint2: CGPoint(x: 78, y: 24))
            flag.addLine(to: CGPoint(x: 92, y: 42))
            flag.addCurve(to: CGPoint(x: 50, y: 36), controlPoint1: CGPoint(x: 78, y: 50), controlPoint2: CGPoint(x: 64, y: 28))
            flag.close()
            paint(ctx, flag, [0xFF7A8A, 0xE0304A], stroke: 0x6E1226, width: 2.4)
            star(at: CGPoint(x: 71, y: 26), radius: 9, color: 0xFFE27A)
            paint(ctx, ellipse(48, 7, 5), [0xFFF0A0, 0xF5B021], stroke: 0x825004, width: 1.8)
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 34, y: 74, width: 28, height: 10), cornerRadius: 3), [0xE9EEF6, 0x9AA8C0], stroke: 0x33405C, width: 2)
        }
    }

    static func star(at c: CGPoint, radius: CGFloat, color: UInt32, stroke: UInt32? = nil) {
        let path = line((0..<10).map { i in
            let a = CGFloat(i) / 10 * .pi * 2 - .pi / 2, r = i.isMultiple(of: 2) ? radius : radius * 0.46
            return CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
        })
        path.close()
        fill(path, color)
        if let stroke { outline(path, stroke, 1.6) }
    }

    // MARK: Vinç

    static func craneBeam(width: CGFloat) -> UIImage {
        cached("crane-beam-\(Int(width))", size: CGSize(width: width, height: 26)) { ctx, _ in
            var x: CGFloat = -10
            let web = UIBezierPath()
            while x < width + 20 {
                web.move(to: CGPoint(x: x, y: 21))
                web.addLine(to: CGPoint(x: x + 13, y: 5))
                web.addLine(to: CGPoint(x: x + 26, y: 21))
                x += 26
            }
            outline(web, 0x6E4705, 5.5)
            outline(web, 0xF7B733, 2.8)
            for y in [1.5, 18] as [CGFloat] {
                paint(ctx, UIBezierPath(rect: CGRect(x: -4, y: y, width: width + 8, height: 6)), [0xFFE07A, 0xF2A21C], stroke: 0x6E4705, width: 2)
            }
        }
    }

    /// Makara ve bloğun iki köşesine inen halatlar. Üst kenar kirişin altına gelir.
    static func craneSling(width: CGFloat, rope: CGFloat) -> UIImage {
        cached("crane-sling-\(Int(width))-\(Int(rope))", size: CGSize(width: width, height: rope + 16)) { ctx, _ in
            let c = width / 2
            for x in [c - width * 0.36, c + width * 0.36] {
                let cable = line([CGPoint(x: c, y: 14), CGPoint(x: x, y: rope + 15)])
                outline(cable, 0x2B3348, 3.6)
                outline(cable, 0xAEB9CE, 1.6)
            }
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: c - 19, y: 3, width: 38, height: 12), cornerRadius: 5), [0xF2F5FA, 0x96A3BC], stroke: 0x2B3348, width: 2.2)
            for x in [c - 11, c + 11] { paint(ctx, ellipse(x, 5, 4.6), [0x5E6A84, 0x2B3348], stroke: 0x161B28, width: 1.6) }
            paint(ctx, ellipse(c, 15, 4), [0xFFE07A, 0xF2A21C], stroke: 0x6E4705, width: 1.8)
        }
    }

    // MARK: Şehir

    /// Aşağıdan yukarı: gündüz, ikindi, akşam ve uzay. Dar çizilip ekrana gerilir.
    static var towerSky: UIImage {
        cached("tower-sky", size: CGSize(width: 8, height: 1000), scale: 1) { ctx, size in
            gradient(ctx, [0x0F1036, 0x2A2270, 0x6A48B4, 0xE07FB0, 0xFFC08A, 0x9AD6F5, 0x5FB8F2, 0xA9DFF9, 0xFFF3DA],
                     from: .zero, to: CGPoint(x: 0, y: size.height), locations: [0, 0.16, 0.32, 0.45, 0.54, 0.64, 0.76, 0.9, 1])
        }
    }

    /// Şehir silueti. `depth` 0 uzak ve soluk, 1 yakın ve pencerelidir.
    static func skyline(width: CGFloat, height: CGFloat, depth: Int) -> UIImage {
        canvas(CGSize(width: width, height: height)) { ctx, w, h in
            var rng = SeededGenerator(seed: depth == 0 ? 6 : 21)
            let wall: [UInt32] = depth == 0 ? [0xB9DDF4, 0xDDEBF4] : [0x7FB2E2, 0xB9D8EE]
            var x: CGFloat = -14
            while x < w {
                let bw = CGFloat.random(in: 36...62, using: &rng), bh = h * CGFloat.random(in: 0.38...0.92, using: &rng)
                let top = h - bh
                let shape = Int.random(in: 0..<4, using: &rng)
                let body = UIBezierPath(rect: CGRect(x: x, y: top, width: bw, height: bh))
                switch shape {
                case 0: body.append(line([CGPoint(x: x, y: top + 0.5), CGPoint(x: x + bw / 2, y: top - bw * 0.42), CGPoint(x: x + bw, y: top + 0.5)]))
                case 1: body.append(ellipse(x + bw / 2, top, bw * 0.36, bw * 0.3))
                case 2:
                    body.append(UIBezierPath(rect: CGRect(x: x + bw * 0.2, y: top - 12, width: bw * 0.6, height: 13)))
                    body.append(UIBezierPath(rect: CGRect(x: x + bw / 2 - 1.5, y: top - 34, width: 3, height: 24)))
                default: body.append(UIBezierPath(rect: CGRect(x: x + bw * 0.55, y: top - 9, width: bw * 0.3, height: 10)))
                }
                paint(ctx, body, wall)
                let columns = max(2, Int(bw / 13)), step = bw / CGFloat(columns)
                var y = top + 12
                while y < h - 8 {
                    for c in 0..<columns where Double.random(in: 0...1, using: &rng) < 0.72 {
                        let lit = Double.random(in: 0...1, using: &rng) < 0.3
                        fill(UIBezierPath(roundedRect: CGRect(x: x + CGFloat(c) * step + step * 0.25, y: y, width: step * 0.5, height: 7), cornerRadius: 1.5), lit ? 0xFFF1B5 : 0xFFFFFF, alpha: depth == 0 ? 0.4 : (lit ? 0.95 : 0.38))
                    }
                    y += 15
                }
                x += bw + .random(in: -6...7, using: &rng)
            }
        }
    }

    /// Kaldırım, çim ve yol.
    static func street(width: CGFloat, height: CGFloat) -> UIImage {
        canvas(CGSize(width: width, height: height)) { ctx, w, h in
            paint(ctx, ridge(width: w, base: 9, amp: 2.4, waves: w / 34, phase: 0, bottom: 30), [0x9BE06B, 0x4FA845], stroke: 0x2B6B2A, width: 2)
            gradient(ctx, [0xF2E8D8, 0xD9C8AE], from: CGPoint(x: 0, y: 20), to: CGPoint(x: 0, y: 44), clip: CGRect(x: 0, y: 20, width: w, height: 24))
            for x in stride(from: CGFloat(0), through: w, by: 30) { outline(line([CGPoint(x: x + 6, y: 21), CGPoint(x: x, y: 43)]), 0xB39F80, 1.6, alpha: 0.7) }
            fill(UIBezierPath(rect: CGRect(x: 0, y: 43, width: w, height: 5)), 0xFFFFFF)
            gradient(ctx, [0x5B6683, 0x3F4763], from: CGPoint(x: 0, y: 48), to: CGPoint(x: 0, y: h), clip: CGRect(x: 0, y: 48, width: w, height: h - 48))
            for x in stride(from: CGFloat(12), through: w, by: 58) { fill(UIBezierPath(roundedRect: CGRect(x: x, y: 62, width: 30, height: 4.5), cornerRadius: 2), 0xFFE9A0) }
        }
    }

    static var cityTree: UIImage {
        cached("city-tree", size: CGSize(width: 74, height: 104)) { ctx, _ in
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 33, y: 60, width: 9, height: 42), cornerRadius: 3), [0xB98355, 0x7A4E2B], horizontal: true, stroke: 0x4A2C14, width: 2.2)
            var rng = SeededGenerator(seed: 31)
            let crown = lumpy(in: CGRect(x: 5, y: 4, width: 64, height: 66), bumps: 11, depth: 0.12, rng: &rng)
            paint(ctx, crown, [0xB2EC7C, 0x4BAA4C], stroke: 0x225A24, width: 2.4)
            inside(ctx, crown) {
                fill(ellipse(25, 24, 12, 8), 0xFFFFFF, alpha: 0.3)
                for (x, y) in [(46, 30), (30, 48), (54, 50), (40, 14)] as [(CGFloat, CGFloat)] { fill(ellipse(x, y, 3.6), 0xFF7A6B) }
            }
        }
    }

    /// Arkasında "LEXA" pankartı çeken pervaneli uçak (sağa uçar).
    static var bannerPlane: UIImage {
        cached("banner-plane", size: CGSize(width: 168, height: 58)) { ctx, _ in
            outline(line([CGPoint(x: 82, y: 32), CGPoint(x: 104, y: 32)]), 0x33405C, 1.6)
            let cloth = UIBezierPath()
            cloth.move(to: CGPoint(x: 4, y: 20))
            cloth.addCurve(to: CGPoint(x: 82, y: 20), controlPoint1: CGPoint(x: 30, y: 12), controlPoint2: CGPoint(x: 56, y: 28))
            cloth.addLine(to: CGPoint(x: 82, y: 44))
            cloth.addCurve(to: CGPoint(x: 4, y: 44), controlPoint1: CGPoint(x: 56, y: 52), controlPoint2: CGPoint(x: 30, y: 36))
            cloth.addLine(to: CGPoint(x: 12, y: 32))
            cloth.close()
            paint(ctx, cloth, [0xFFFFFF, 0xFFE9B8], stroke: 0x33405C, width: 2)
            let text = NSAttributedString(string: "LEXA", attributes: [.font: WordGameScene.roundedFont(size: 15, weight: .black), .foregroundColor: UIColor(hex: 0xE0304A), .kern: 2.5])
            text.draw(at: CGPoint(x: 48 - text.size().width / 2, y: 32 - text.size().height / 2))
            let tail = line([CGPoint(x: 106, y: 30), CGPoint(x: 100, y: 12), CGPoint(x: 112, y: 14), CGPoint(x: 120, y: 27)])
            tail.close()
            paint(ctx, tail, [0xFFD15C, 0xF2A21C], stroke: 0x33405C, width: 2)
            let body = smooth([CGPoint(x: 102, y: 31), CGPoint(x: 122, y: 22), CGPoint(x: 146, y: 22), CGPoint(x: 156, y: 32), CGPoint(x: 146, y: 42), CGPoint(x: 120, y: 38)])
            paint(ctx, body, [0xFF8C7C, 0xE0304A], stroke: 0x33405C, width: 2.2)
            paint(ctx, UIBezierPath(ovalIn: CGRect(x: 129, y: 16, width: 16, height: 13)), [0xDDF3FF, 0x7FC4EE], stroke: 0x33405C, width: 2)
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 119, y: 34, width: 26, height: 7), cornerRadius: 3.5), [0xFFD15C, 0xF2A21C], stroke: 0x33405C, width: 2)
            fill(ellipse(158, 32, 2.4, 15), 0xFFFFFF, alpha: 0.55)
            paint(ctx, ellipse(157, 32, 3.4), [0xFFE07A, 0xF2A21C], stroke: 0x33405C, width: 1.6)
        }
    }
}
