import UIKit

/// Köstebek Vurma çizimleri: bahçe, yuvalar, köstebekler ve tokmak.
extension GameArt {
    static let signColors: [UInt32] = [0xE4558F, 0x3B8BEB, 0xF09A1A]

    /// Bahçe: gökyüzü, çitler, ayçiçekleri ve biçilmiş çim. `lawn`: çimin başladığı yerin üstten mesafesi.
    static func gardenBackground(size: CGSize, lawn: CGFloat) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x6CC4F5, 0xB5E6FB, 0xF3FBE9], from: .zero, to: CGPoint(x: 0, y: lawn), locations: [0, 0.6, 1])
            glow(ctx, at: CGPoint(x: w * 0.16, y: lawn - 190), radius: w * 0.5, color: 0xFFF6C4, alpha: 0.9)
            fill(ellipse(w * 0.16, lawn - 190, 24), 0xFFFCEB)
            paint(ctx, ridge(width: w, base: lawn - 74, amp: 22, waves: 3, phase: 1, bottom: lawn + 20), [0xB9E39A, 0x8DCB72])
            var rng = SeededGenerator(seed: 23)
            // Çalılar
            for i in 0..<Int(w / 46) + 2 {
                let x = CGFloat(i) * 46 + .random(in: -8...8, using: &rng)
                let bush = lumpy(in: CGRect(x: x - 40, y: lawn - 74 + .random(in: -8...8, using: &rng), width: 84, height: 78), bumps: 10, depth: 0.2, rng: &rng)
                paint(ctx, bush, [0x6FC25A, 0x3E9440])
            }
            // Beyaz çit
            for y in [lawn - 40, lawn - 19] { paint(ctx, UIBezierPath(rect: CGRect(x: -4, y: y, width: w + 8, height: 8)), [0xFFFFFF, 0xD9E3EA], stroke: 0x8FA4B2, width: 1.6) }
            var x: CGFloat = 6
            while x < w {
                let picket = line([CGPoint(x: x, y: lawn + 4), CGPoint(x: x, y: lawn - 48), CGPoint(x: x + 9, y: lawn - 58), CGPoint(x: x + 18, y: lawn - 48), CGPoint(x: x + 18, y: lawn + 4)])
                picket.close()
                paint(ctx, picket, [0xFFFFFF, 0xE3EBF0], stroke: 0x8FA4B2, width: 1.8)
                x += 29
            }
            // Çim: uzaklaştıkça daralan biçme şeritleri
            let grass = CGRect(x: 0, y: lawn, width: w, height: h - lawn)
            gradient(ctx, [0x9BDB62, 0x74C348, 0x55A836], from: CGPoint(x: 0, y: lawn), to: CGPoint(x: 0, y: h), clip: grass)
            var y = lawn, band: CGFloat = 24, dark = false
            while y < h {
                if dark { fill(UIBezierPath(rect: CGRect(x: 0, y: y, width: w, height: band)), 0x3F9A2C, alpha: 0.16) }
                y += band
                band *= 1.22
                dark.toggle()
            }
            for _ in 0..<Int(w * (h - lawn) / 1500) {
                let gx = CGFloat.random(in: 0...w, using: &rng), gy = CGFloat.random(in: lawn + 6...h, using: &rng)
                let s = 0.6 + (gy - lawn) / (h - lawn) * 0.8
                outline(line([CGPoint(x: gx - 3 * s, y: gy - 6 * s), CGPoint(x: gx, y: gy), CGPoint(x: gx + 3 * s, y: gy - 7 * s)]), 0x3B8F2C, 1.5 * s, alpha: 0.55)
            }
            for i in 0..<Int(w / 26) {
                let fx = CGFloat.random(in: 6...w - 6, using: &rng), fy = CGFloat.random(in: lawn + 12...h - 8, using: &rng)
                daisy(at: CGPoint(x: fx, y: fy), radius: 4 + (fy - lawn) / (h - lawn) * 2.5, color: [0xFFFFFF, 0xFFD0E4, 0xFFF3A6][i % 3])
            }
        }
    }

    private static func daisy(at c: CGPoint, radius r: CGFloat, color: UInt32) {
        for k in 0..<6 {
            let a = CGFloat(k) / 6 * .pi * 2
            fill(ellipse(c.x + cos(a) * r * 0.75, c.y + sin(a) * r * 0.6, r * 0.52, r * 0.44), color)
        }
        fill(ellipse(c.x, c.y, r * 0.42, r * 0.36), 0xF2A63A)
    }

    static var sunflower: UIImage {
        cached("sunflower", size: CGSize(width: 70, height: 130)) { ctx, _ in
            let stem = UIBezierPath()
            stem.move(to: CGPoint(x: 35, y: 128))
            stem.addQuadCurve(to: CGPoint(x: 35, y: 40), controlPoint: CGPoint(x: 28, y: 84))
            outline(stem, 0x2B6B2A, 6.5)
            outline(stem, 0x62B84B, 3.6)
            for (side, y) in [(-1, 96), (1, 80)] as [(CGFloat, CGFloat)] {
                let leaf = UIBezierPath()
                leaf.move(to: CGPoint(x: 33, y: y))
                leaf.addQuadCurve(to: CGPoint(x: 33 + side * 27, y: y - 16), controlPoint: CGPoint(x: 33 + side * 10, y: y - 22))
                leaf.addQuadCurve(to: CGPoint(x: 33, y: y), controlPoint: CGPoint(x: 33 + side * 22, y: y + 6))
                paint(ctx, leaf, [0x8FD863, 0x43973A], stroke: 0x2B6B2A, width: 1.8)
            }
            for ring in [0.2, 0] as [CGFloat] {
                for i in 0..<14 {
                    place(ctx, at: CGPoint(x: 35, y: 33), rotation: CGFloat(i) / 14 * .pi * 2 + ring) {
                        paint(ctx, ellipse(0, -22, 5.2, 11), ring > 0 ? [0xF5A21C, 0xE08600] : [0xFFE36B, 0xFFC021], stroke: 0xA86208, width: 1.3)
                    }
                }
            }
            paint(ctx, ellipse(35, 33, 14.5), [0x9A5B2C, 0x5F3214], stroke: 0x3C1E0A, width: 2)
            eye(at: CGPoint(x: 30, y: 31), radius: 3.4)
            eye(at: CGPoint(x: 40, y: 31), radius: 3.4)
            smile(at: CGPoint(x: 35, y: 37), width: 9, depth: 5, color: 0xFFE9C4, lineWidth: 1.8)
        }
    }

    // MARK: Yuva ve köstebek

    static let holeSize = CGSize(width: 132, height: 62)

    static var moleHole: UIImage {
        cached("mole-hole", size: holeSize) { ctx, _ in
            fill(ellipse(66, 38, 63, 22), 0x2F7A22, alpha: 0.4)
            var rng = SeededGenerator(seed: 9)
            let mound = lumpy(in: CGRect(x: 5, y: 6, width: 122, height: 48), bumps: 15, depth: 0.1, rng: &rng)
            paint(ctx, mound, [0xC68A52, 0x8A5527], stroke: 0x4E2C10, width: 2.6)
            for (x, y, r) in [(20, 26, 4), (108, 24, 5), (32, 46, 4), (96, 47, 3.5), (66, 50, 3), (14, 34, 2.6), (118, 36, 3)] as [(CGFloat, CGFloat, CGFloat)] {
                fill(ellipse(x, y, r, r * 0.75), 0xE0AC74, alpha: 0.9)
            }
            let hole = ellipse(66, 28, 46, 15)
            paint(ctx, hole, [0x1F1108, 0x46280F])
            outline(hole, 0x3A1F0B, 2.6)
        }
    }

    static let moleSize = CGSize(width: 96, height: 112)

    /// Köstebek; `hat`: 0 madenci kaskı, 1 hasır şapka, 2 çiçek tacı. `dazed`: tokmak yemiş hâli.
    static func mole(_ hat: Int, dazed: Bool) -> UIImage {
        cached("mole-\(hat)-\(dazed)", size: moleSize) { ctx, _ in
            let dark: UInt32 = 0x3A2416, fur: [UInt32] = [0xB98A66, 0x8A5E40, 0x65412A]
            let body = UIBezierPath()
            body.move(to: CGPoint(x: 16, y: 112))
            body.addCurve(to: CGPoint(x: 48, y: 20), controlPoint1: CGPoint(x: 12, y: 52), controlPoint2: CGPoint(x: 18, y: 20))
            body.addCurve(to: CGPoint(x: 80, y: 112), controlPoint1: CGPoint(x: 78, y: 20), controlPoint2: CGPoint(x: 84, y: 52))
            body.close()
            inside(ctx, body) {
                radial(ctx, fur, center: CGPoint(x: 48, y: 66), radius: 56, focus: CGPoint(x: 40, y: 40))
                paint(ctx, ellipse(48, 100, 21, 26), [0xF7DDBE, 0xE2B98E])
            }
            outline(body, dark, 2.8)
            for x in [31, 65] as [CGFloat] { fill(ellipse(x, 65, 6.5, 4.2), 0xFF7F9C, alpha: 0.55) }
            for x in [35, 61] as [CGFloat] {
                if dazed {
                    for d in [-1, 1] as [CGFloat] { outline(line([CGPoint(x: x - 5, y: 50 - 5 * d), CGPoint(x: x + 5, y: 50 + 5 * d)]), dark, 3) }
                } else {
                    eye(at: CGPoint(x: x, y: 50), radius: 8.2, look: CGPoint(x: 0, y: 0.1), ring: dark)
                }
            }
            // Burun, bıyık, dişler
            for side in [-1, 1] as [CGFloat] {
                for dy in [-3, 3] as [CGFloat] { outline(line([CGPoint(x: 48 + side * 12, y: 65 + dy * 0.4), CGPoint(x: 48 + side * 26, y: 64 + dy)]), dark, 1.4, alpha: 0.6) }
            }
            let teeth = UIBezierPath(roundedRect: CGRect(x: 42, y: 73, width: 12, height: 10), cornerRadius: 2.5)
            if !dazed {
                paint(ctx, teeth, [0xFFFFFF, 0xE9EEF5], stroke: dark, width: 1.6)
                outline(line([CGPoint(x: 48, y: 73), CGPoint(x: 48, y: 83)]), dark, 1.3)
            }
            let mouth = UIBezierPath()
            mouth.move(to: CGPoint(x: 37, y: dazed ? 78 : 71))
            mouth.addQuadCurve(to: CGPoint(x: 59, y: dazed ? 78 : 71), controlPoint: CGPoint(x: 48, y: dazed ? 70 : 79))
            outline(mouth, dark, 2.2)
            paint(ctx, ellipse(48, 62.5, 9.5, 7.5), [0xFF9FB2, 0xE8577C], stroke: 0x7A1F3C, width: 2)
            fill(ellipse(45, 60, 3, 1.8), 0xFFFFFF, alpha: 0.8)

            switch hat {
            case 0:
                let shell = UIBezierPath()
                shell.move(to: CGPoint(x: 19, y: 38))
                shell.addCurve(to: CGPoint(x: 77, y: 38), controlPoint1: CGPoint(x: 20, y: 0), controlPoint2: CGPoint(x: 76, y: 0))
                shell.close()
                paint(ctx, shell, [0xFFE36B, 0xF2A81C], stroke: 0x7A4A05, width: 2.6)
                paint(ctx, UIBezierPath(roundedRect: CGRect(x: 14, y: 35, width: 68, height: 7), cornerRadius: 3.5), [0xFFD54A, 0xE08E10], stroke: 0x7A4A05, width: 2.2)
                glow(ctx, at: CGPoint(x: 48, y: 22), radius: 16, color: 0xFFFFE0, alpha: 0.9)
                paint(ctx, ellipse(48, 22, 7.5), [0xFFFFFF, 0xFFF2A0], stroke: 0x4A4F5C, width: 2.6)
            case 1:
                place(ctx, at: CGPoint(x: 2, y: 4), scale: 1.28) { strawHat.draw(at: .zero) }
            default:
                for (i, x) in [20, 32, 48, 64, 76].enumerated() {
                    let y: CGFloat = [36, 25, 20, 25, 36][i]
                    fill(ellipse(CGFloat(x), y + 3, 11, 6), 0x3E9440)
                    daisyLarge(ctx, at: CGPoint(x: CGFloat(x), y: y), color: [0xFF9CC2, 0xFFFFFF, 0xFFD85C, 0xFFFFFF, 0xFF9CC2][i])
                }
            }
        }
    }

    private static func daisyLarge(_ ctx: CGContext, at c: CGPoint, color: UInt32) {
        for k in 0..<6 {
            let a = CGFloat(k) / 6 * .pi * 2
            let petal = ellipse(c.x + cos(a) * 5.6, c.y + sin(a) * 5.6, 4.4)
            fill(petal, color)
            outline(petal, 0x7A3A55, 1, alpha: 0.6)
        }
        paint(ctx, ellipse(c.x, c.y, 3.8), [0xFFE07A, 0xF2A63A], stroke: 0x7A4A05, width: 1)
    }

    /// Köstebeğin görünen kısmını yuva ağzında kesen maske.
    static func moleMask(width: CGFloat, height: CGFloat, lip: CGFloat) -> UIImage {
        cached("mole-mask-\(Int(width))-\(Int(height))", size: CGSize(width: width, height: height), scale: 1) { _, _ in
            fill(UIBezierPath(rect: CGRect(x: 0, y: 0, width: width, height: height - lip)), 0xFFFFFF)
            fill(ellipse(width / 2, height - lip, width / 2, lip), 0xFFFFFF)
        }
    }

    static var mallet: UIImage {
        cached("mallet", size: CGSize(width: 120, height: 120)) { ctx, _ in
            let handle = UIBezierPath(roundedRect: CGRect(x: 53, y: 44, width: 14, height: 74), cornerRadius: 6)
            paint(ctx, handle, [0xF2C083, 0xB5793D], horizontal: true, stroke: 0x4E2C10, width: 2.8)
            for y in [96, 104] as [CGFloat] { outline(line([CGPoint(x: 55, y: y), CGPoint(x: 65, y: y)]), 0x4E2C10, 2, alpha: 0.5) }
            let head = UIBezierPath(roundedRect: CGRect(x: 16, y: 10, width: 88, height: 46), cornerRadius: 13)
            paint(ctx, head, [0xFF8C7C, 0xEC4652, 0xB9283E], stroke: 0x5A0F20, width: 3, shadow: 3)
            inside(ctx, head) {
                for x in [16, 88] as [CGFloat] { paint(ctx, UIBezierPath(rect: CGRect(x: x, y: 8, width: 16, height: 50)), [0xFFE9A0, 0xF5B32B]) }
                fill(UIBezierPath(roundedRect: CGRect(x: 30, y: 16, width: 58, height: 7), cornerRadius: 3.5), 0xFFFFFF, alpha: 0.45)
            }
            outline(head, 0x5A0F20, 3)
        }
    }

    static func butterfly(_ index: Int) -> UIImage {
        let color: [UInt32] = [[0xFFB6E0, 0xF0567E], [0xBDE3FF, 0x3B8BEB], [0xFFF0A0, 0xF5A623]][index % 3]
        return cached("butterfly-\(index)", size: CGSize(width: 44, height: 36)) { ctx, _ in
            for side in [-1, 1] as [CGFloat] {
                place(ctx, at: CGPoint(x: 22, y: 17), rotation: side * 0.35) { paint(ctx, ellipse(side * 11, -5, 10, 8.5), color, stroke: 0x3A2440, width: 1.6) }
                place(ctx, at: CGPoint(x: 22, y: 19), rotation: side * -0.4) { paint(ctx, ellipse(side * 8.5, 7, 7.5, 6.5), color, stroke: 0x3A2440, width: 1.6) }
                outline(line([CGPoint(x: 22, y: 9), CGPoint(x: 22 + side * 5, y: 2)]), 0x3A2440, 1.4)
            }
            fill(ellipse(22, 18, 2.4, 9), 0x3A2440)
        }
    }

    static var carrot: UIImage {
        cached("carrot", size: CGSize(width: 44, height: 48)) { ctx, _ in
            for (a, l) in [(-0.6, 20), (0, 24), (0.6, 20)] as [(CGFloat, CGFloat)] {
                place(ctx, at: CGPoint(x: 22, y: 30), rotation: a) { paint(ctx, ellipse(0, -l * 0.55, 4.4, l * 0.55), [0x9BE06B, 0x43973A], stroke: 0x2B6B2A, width: 1.6) }
            }
            let top = UIBezierPath()
            top.move(to: CGPoint(x: 10, y: 46))
            top.addCurve(to: CGPoint(x: 34, y: 46), controlPoint1: CGPoint(x: 9, y: 24), controlPoint2: CGPoint(x: 35, y: 24))
            top.close()
            paint(ctx, top, [0xFFB066, 0xF07A22], stroke: 0x8A3A08, width: 2)
            fill(ellipse(22, 46, 19, 3.5), 0x7A4A22)
        }
    }
}
