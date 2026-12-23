import UIKit

/// Balık Avı çizimleri: deniz, balıklar, tekne ve deniz dibi.
extension GameArt {
    struct FishStyle {
        let body: [UInt32]
        let fin: [UInt32]
        let dark: UInt32
        /// Etiketin çerçevesi. Yeşil kullanılmaz: yeşil çerçeve "doğru cevap" demektir.
        let ring: UInt32
        let pattern: Pattern

        enum Pattern { case bands, swoosh, dots, stripes }
    }

    static let fishStyles: [FishStyle] = [
        FishStyle(body: [0xFFC46B, 0xFF8A2B, 0xE25A08], fin: [0xFFB04A, 0xF0701A], dark: 0x7A2E05, ring: 0xF07A22, pattern: .bands),
        FishStyle(body: [0x8CC8FF, 0x3B8BEB, 0x1D55B5], fin: [0xFFE27A, 0xF5B82E], dark: 0x14336E, ring: 0x3B7FE0, pattern: .swoosh),
        FishStyle(body: [0xEDB6FF, 0xB765EA, 0x7D32BC], fin: [0xFF9FD0, 0xE45BA5], dark: 0x47186F, ring: 0x9B4FDC, pattern: .dots),
        FishStyle(body: [0x9CF0C6, 0x35BE8C, 0x178062], fin: [0xD8F58A, 0x8CCB3A], dark: 0x0B4A3A, ring: 0x149FB8, pattern: .stripes)
    ]

    /// Sağa bakan balık gövdesi (kuyruk ve yan yüzgeç ayrı parçadır, sahnede sallanır).
    static let fishSize = CGSize(width: 112, height: 80)

    static func fishBody(_ index: Int) -> UIImage {
        let s = fishStyles[index % fishStyles.count]
        return cached("fish-body-\(index)", size: fishSize) { ctx, _ in
            let dorsal = UIBezierPath()
            dorsal.move(to: CGPoint(x: 34, y: 22))
            dorsal.addCurve(to: CGPoint(x: 58, y: 3), controlPoint1: CGPoint(x: 38, y: 12), controlPoint2: CGPoint(x: 46, y: 4))
            dorsal.addCurve(to: CGPoint(x: 86, y: 20), controlPoint1: CGPoint(x: 72, y: 3), controlPoint2: CGPoint(x: 82, y: 10))
            dorsal.close()
            let belly = UIBezierPath()
            belly.move(to: CGPoint(x: 46, y: 66))
            belly.addQuadCurve(to: CGPoint(x: 42, y: 78), controlPoint: CGPoint(x: 40, y: 72))
            belly.addQuadCurve(to: CGPoint(x: 66, y: 68), controlPoint: CGPoint(x: 58, y: 78))
            belly.close()
            for f in [dorsal, belly] { paint(ctx, f, s.fin, stroke: s.dark, width: 2.4) }
            inside(ctx, dorsal) {
                for x in stride(from: CGFloat(42), to: 84, by: 8) {
                    outline(line([CGPoint(x: x, y: 24), CGPoint(x: x + 5, y: 4)]), s.dark, 1.2, alpha: 0.35)
                }
            }

            let body = smooth([CGPoint(x: 12, y: 42), CGPoint(x: 26, y: 26), CGPoint(x: 50, y: 14), CGPoint(x: 78, y: 15), CGPoint(x: 99, y: 28),
                               CGPoint(x: 107, y: 43), CGPoint(x: 98, y: 57), CGPoint(x: 78, y: 68), CGPoint(x: 50, y: 69), CGPoint(x: 26, y: 58)])
            inside(ctx, body) {
                radial(ctx, s.body, center: CGPoint(x: 60, y: 46), radius: 58, focus: CGPoint(x: 66, y: 24))
                switch s.pattern {
                case .bands:
                    for x in [CGFloat(38), 68] {
                        let band = UIBezierPath()
                        band.move(to: CGPoint(x: x - 7, y: 4))
                        band.addQuadCurve(to: CGPoint(x: x - 7, y: 80), controlPoint: CGPoint(x: x + 5, y: 42))
                        band.addLine(to: CGPoint(x: x + 6, y: 80))
                        band.addQuadCurve(to: CGPoint(x: x + 6, y: 4), controlPoint: CGPoint(x: x + 20, y: 42))
                        band.close()
                        fill(band, 0xFFFFFF)
                        outline(band, s.dark, 1.6, alpha: 0.75)
                    }
                case .swoosh:
                    let swoosh = UIBezierPath()
                    swoosh.move(to: CGPoint(x: 8, y: 36))
                    swoosh.addCurve(to: CGPoint(x: 78, y: 22), controlPoint1: CGPoint(x: 30, y: 18), controlPoint2: CGPoint(x: 58, y: 12))
                    swoosh.addCurve(to: CGPoint(x: 34, y: 46), controlPoint1: CGPoint(x: 66, y: 34), controlPoint2: CGPoint(x: 50, y: 34))
                    swoosh.addQuadCurve(to: CGPoint(x: 8, y: 46), controlPoint: CGPoint(x: 20, y: 52))
                    swoosh.close()
                    fill(swoosh, 0x16397E, alpha: 0.75)
                case .dots:
                    for (x, y, r) in [(30, 34, 4), (44, 26, 5), (60, 22, 4), (40, 42, 3.5), (55, 36, 4.5), (28, 48, 3), (70, 32, 3), (50, 52, 3)] as [(CGFloat, CGFloat, CGFloat)] {
                        fill(ellipse(x, y, r), 0xFFFFFF, alpha: 0.5)
                    }
                case .stripes:
                    for (i, x) in [CGFloat(28), 42, 56, 70].enumerated() {
                        let stripe = UIBezierPath()
                        stripe.move(to: CGPoint(x: x, y: 8))
                        stripe.addQuadCurve(to: CGPoint(x: x - 4, y: i.isMultiple(of: 2) ? 50 : 40), controlPoint: CGPoint(x: x + 7, y: 28))
                        outline(stripe, 0x0F6A50, 5, alpha: 0.55)
                    }
                }
                // Karın ve sırt ışığı
                fill(ellipse(62, 70, 40, 13), 0xFFFFFF, alpha: 0.28)
                place(ctx, at: CGPoint(x: 60, y: 24), rotation: -0.06) { fill(ellipse(0, 0, 24, 5), 0xFFFFFF, alpha: 0.5) }
                fill(ellipse(83, 55, 6.5, 4.2), 0xFF6F91, alpha: 0.55)
            }
            outline(body, s.dark, 2.6)
            // Solungaç
            let gill = UIBezierPath()
            gill.move(to: CGPoint(x: 72, y: 30))
            gill.addQuadCurve(to: CGPoint(x: 71, y: 56), controlPoint: CGPoint(x: 64, y: 43))
            outline(gill, s.dark, 1.8, alpha: 0.45)
            eye(at: CGPoint(x: 87, y: 36), radius: 9.5, look: CGPoint(x: 0.5, y: 0.1), ring: s.dark)
            let mouth = UIBezierPath()
            mouth.move(to: CGPoint(x: 93, y: 53))
            mouth.addQuadCurve(to: CGPoint(x: 104, y: 48), controlPoint: CGPoint(x: 101, y: 55))
            outline(mouth, s.dark, 2.4)
        }
    }

    static func fishTail(_ index: Int) -> UIImage {
        let s = fishStyles[index % fishStyles.count]
        return cached("fish-tail-\(index)", size: CGSize(width: 44, height: 62)) { ctx, _ in
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 42, y: 25))
            p.addCurve(to: CGPoint(x: 6, y: 4), controlPoint1: CGPoint(x: 32, y: 16), controlPoint2: CGPoint(x: 18, y: 2))
            p.addQuadCurve(to: CGPoint(x: 16, y: 31), controlPoint: CGPoint(x: 6, y: 20))
            p.addQuadCurve(to: CGPoint(x: 6, y: 58), controlPoint: CGPoint(x: 6, y: 42))
            p.addCurve(to: CGPoint(x: 42, y: 37), controlPoint1: CGPoint(x: 18, y: 60), controlPoint2: CGPoint(x: 32, y: 46))
            p.close()
            paint(ctx, p, s.fin, stroke: s.dark, width: 2.4)
            inside(ctx, p) {
                for (y, end) in [(14, 28), (22, 30), (40, 32), (48, 34)] as [(CGFloat, CGFloat)] {
                    outline(line([CGPoint(x: 8, y: y), CGPoint(x: 38, y: end)]), s.dark, 1.2, alpha: 0.35)
                }
            }
        }
    }

    static func fishFin(_ index: Int) -> UIImage {
        let s = fishStyles[index % fishStyles.count]
        return cached("fish-fin-\(index)", size: CGSize(width: 30, height: 22)) { ctx, _ in
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 27, y: 5))
            p.addCurve(to: CGPoint(x: 3, y: 12), controlPoint1: CGPoint(x: 18, y: 0), controlPoint2: CGPoint(x: 6, y: 3))
            p.addCurve(to: CGPoint(x: 27, y: 14), controlPoint1: CGPoint(x: 8, y: 22), controlPoint2: CGPoint(x: 22, y: 21))
            p.close()
            paint(ctx, p, s.fin, stroke: s.dark, width: 2.2)
        }
    }

    // MARK: Deniz

    /// Gökyüzü, uzak adalar, derinleşen su ve kumlu dip. Mesafeler üstten ölçülür.
    static func seaBackground(size: CGSize, surface: CGFloat, floor: CGFloat) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x6CC1F4, 0xA9E0FA, 0xFDF1CF], from: .zero, to: CGPoint(x: 0, y: surface), locations: [0, 0.6, 1])
            glow(ctx, at: CGPoint(x: w * 0.78, y: surface - 96), radius: w * 0.5, color: 0xFFF3B8, alpha: 0.95)
            fill(ellipse(w * 0.78, surface - 96, 25), 0xFFFBE8)

            // Uzak adalar
            for (x, width, height, color) in [(0.12, 0.42, 34, 0x8CC9B0), (0.9, 0.5, 26, 0x9BD2BC)] as [(CGFloat, CGFloat, CGFloat, UInt32)] {
                let island = UIBezierPath()
                island.move(to: CGPoint(x: w * (x - width / 2), y: surface + 4))
                island.addCurve(to: CGPoint(x: w * (x + width / 2), y: surface + 4), controlPoint1: CGPoint(x: w * (x - width * 0.2), y: surface - height * 1.5),
                                controlPoint2: CGPoint(x: w * (x + width * 0.12), y: surface - height * 1.1))
                fill(island, color)
            }
            palm(ctx, at: CGPoint(x: w * 0.12, y: surface - 24), height: 40, lean: 8)
            palm(ctx, at: CGPoint(x: w * 0.055, y: surface - 16), height: 30, lean: -7)

            // Su
            let water = CGRect(x: 0, y: surface, width: w, height: h - surface)
            gradient(ctx, [0x62D9E4, 0x2FB2D8, 0x1C7FBC, 0x115592], from: CGPoint(x: 0, y: surface), to: CGPoint(x: 0, y: h),
                     locations: [0, 0.22, 0.62, 1], clip: water)
            // Su altındaki uzak kayalıklar
            fill(ridge(width: w, base: floor - 46, amp: 40, waves: 2.6, phase: 0.8, bottom: h), 0x1A6FA8, alpha: 0.55)
            fill(ridge(width: w, base: floor - 14, amp: 26, waves: 3.4, phase: 2.6, bottom: h), 0x175F96, alpha: 0.7)

            // Kum
            let sand = ridge(width: w, base: floor, amp: 9, waves: 2.2, phase: 1.2, bottom: h)
            paint(ctx, sand, [0xF6E2AE, 0xDDBB78, 0xB48D4E])
            inside(ctx, sand) {
                var rng = SeededGenerator(seed: UInt64(w))
                for row in stride(from: floor + 14, to: h, by: 15) {
                    let wave = UIBezierPath()
                    wave.move(to: CGPoint(x: 0, y: row))
                    for x in stride(from: CGFloat(0), through: w, by: 8) { wave.addLine(to: CGPoint(x: x, y: row + sin(x / 22 + row) * 2.6)) }
                    outline(wave, 0xA37C40, 1.4, alpha: 0.3)
                }
                for _ in 0..<Int(w / 9) {
                    let x = CGFloat.random(in: 0...w, using: &rng), y = CGFloat.random(in: (floor + 6)...max(floor + 8, h), using: &rng)
                    fill(ellipse(x, y, CGFloat.random(in: 1.2...3, using: &rng), 1.4), Bool.random(using: &rng) ? 0xFFF4D6 : 0x9C7438, alpha: 0.7)
                }
            }
        }
    }

    static func palm(_ ctx: CGContext, at base: CGPoint, height: CGFloat, lean: CGFloat, trunk: UInt32 = 0x9B7B55, leaf: UInt32 = 0x4F9F78) {
        let top = CGPoint(x: base.x + lean, y: base.y - height)
        let stem = UIBezierPath()
        stem.move(to: base)
        stem.addQuadCurve(to: top, controlPoint: CGPoint(x: base.x + lean * 0.1, y: base.y - height * 0.6))
        outline(stem, trunk, max(2, height * 0.08))
        for a in [-2.9, -2.35, -1.75, -1.2, -0.6, -0.1] as [CGFloat] {
            let reach = height * 0.52
            let tip = CGPoint(x: top.x + cos(a) * reach, y: top.y + sin(a) * reach * 0.6 + reach * 0.3)
            let frond = UIBezierPath()
            frond.move(to: top)
            frond.addQuadCurve(to: tip, controlPoint: CGPoint(x: top.x + cos(a) * reach * 0.6, y: top.y + sin(a) * reach * 0.8 - reach * 0.12))
            frond.addQuadCurve(to: top, controlPoint: CGPoint(x: top.x + cos(a) * reach * 0.5, y: top.y + sin(a) * reach * 0.5 + reach * 0.1))
            frond.close()
            fill(frond, leaf)
        }
    }

    /// Yatayda tekrar eden dalga şeridi; `period` kadar kaydırılınca dikişsiz sürer.
    static func waveStrip(width: CGFloat, period: CGFloat, height: CGFloat, color: UInt32, foam: Bool) -> UIImage {
        let size = CGSize(width: width + period * 2, height: height)
        return cached("wave-\(Int(size.width))-\(Int(height))-\(color)-\(foam)", size: size) { ctx, size in
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 0, y: size.height))
            for x in stride(from: CGFloat(0), through: size.width + 3, by: 3) {
                p.addLine(to: CGPoint(x: x, y: 8 + sin(x / period * .pi * 2) * 5))
            }
            p.addLine(to: CGPoint(x: size.width + 3, y: size.height))
            p.close()
            inside(ctx, p) {
                let c = UIColor(hex: color)
                let colors = [c.withAlphaComponent(0.85).cgColor, c.withAlphaComponent(0).cgColor] as CFArray
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                }
            }
            if foam {
                let crest = UIBezierPath()
                for (i, x) in stride(from: CGFloat(0), through: size.width + 3, by: 3).enumerated() {
                    let point = CGPoint(x: x, y: 8 + sin(x / period * .pi * 2) * 5)
                    i == 0 ? crest.move(to: point) : crest.addLine(to: point)
                }
                outline(crest, 0xFFFFFF, 3, alpha: 0.9)
            }
        }
    }

    /// Yüzeyden dibe süzülen, kenarları yumuşak ışık huzmesi.
    static var lightRay: UIImage {
        cached("light-ray", size: CGSize(width: 140, height: 400), scale: 1) { ctx, size in
            let colors = [UIColor.white.withAlphaComponent(0.09).cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
            // İç içe yamuklar üst üste biner: orta parlak, kenarlar söner.
            for i in 0..<14 {
                let top = 26 - CGFloat(i) * 1.6, bottom = 68 - CGFloat(i) * 4.6
                let p = line([CGPoint(x: 70 - top, y: 0), CGPoint(x: 70 + top, y: 0), CGPoint(x: 70 + bottom, y: size.height), CGPoint(x: 70 - bottom, y: size.height)])
                p.close()
                inside(ctx, p) { ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: []) }
            }
        }
    }

    static var bubble: UIImage {
        cached("bubble", size: CGSize(width: 24, height: 24)) { ctx, _ in
            let p = ellipse(12, 12, 10.5)
            fill(p, 0xFFFFFF, alpha: 0.16)
            outline(p, 0xFFFFFF, 1.6, alpha: 0.75)
            fill(ellipse(8.2, 7.8, 2.8, 2), 0xFFFFFF, alpha: 0.95)
        }
    }

    static func seaweed(_ variant: Int) -> UIImage {
        cached("seaweed-\(variant)", size: CGSize(width: 58, height: 132)) { ctx, size in
            let palettes: [[UInt32]] = [[0x7FE08A, 0x2E9E62], [0x4FCFA6, 0x14806F], [0xF59AC0, 0xB5437F]]
            let colors = palettes[variant % palettes.count]
            for (x, height, bend) in [(16, 88, -9), (42, 74, 10), (29, 126, 7)] as [(CGFloat, CGFloat, CGFloat)] {
                let y = size.height
                let p = UIBezierPath()
                p.move(to: CGPoint(x: x - 6, y: y))
                p.addCurve(to: CGPoint(x: x + bend, y: y - height), controlPoint1: CGPoint(x: x - 14 - bend, y: y - height * 0.35), controlPoint2: CGPoint(x: x + 8 + bend, y: y - height * 0.65))
                p.addCurve(to: CGPoint(x: x + 6, y: y), controlPoint1: CGPoint(x: x + 14 + bend, y: y - height * 0.6), controlPoint2: CGPoint(x: x - 2 - bend, y: y - height * 0.3))
                p.close()
                paint(ctx, p, colors, stroke: colors[1], width: 1.6)
            }
        }
    }

    static func coral(_ variant: Int) -> UIImage {
        cached("coral-\(variant)", size: CGSize(width: 84, height: 70)) { ctx, size in
            let base: [UInt32] = variant.isMultiple(of: 2) ? [0xFF9EB5, 0xE4537D] : [0xFFC27A, 0xEE7B3A]
            let dark: UInt32 = variant.isMultiple(of: 2) ? 0x9C2A50 : 0xA3481A
            let branches = UIBezierPath()
            func branch(_ from: CGPoint, _ angle: CGFloat, _ length: CGFloat, _ depth: Int) {
                let end = CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length)
                branches.move(to: from)
                branches.addLine(to: end)
                guard depth > 0 else { return }
                branch(end, angle - 0.5, length * 0.72, depth - 1)
                branch(end, angle + 0.45, length * 0.78, depth - 1)
            }
            branch(CGPoint(x: 42, y: size.height), -.pi / 2 - 0.35, 22, 2)
            branch(CGPoint(x: 42, y: size.height), -.pi / 2 + 0.4, 21, 2)
            branch(CGPoint(x: 42, y: size.height), -.pi / 2, 25, 1)
            outline(branches, dark, 11)
            outline(branches, base[1], 7.5)
            place(ctx, at: CGPoint(x: -1.2, y: -1.4)) { outline(branches, base[0], 3) }
        }
    }

    // MARK: Tekne

    static let boatSize = CGSize(width: 156, height: 62)

    static var boat: UIImage {
        cached("boat", size: boatSize) { ctx, _ in
            let hull = UIBezierPath()
            hull.move(to: CGPoint(x: 4, y: 8))
            hull.addQuadCurve(to: CGPoint(x: 152, y: 6), controlPoint: CGPoint(x: 78, y: 24))
            hull.addCurve(to: CGPoint(x: 116, y: 59), controlPoint1: CGPoint(x: 148, y: 34), controlPoint2: CGPoint(x: 136, y: 59))
            hull.addLine(to: CGPoint(x: 40, y: 59))
            hull.addCurve(to: CGPoint(x: 4, y: 8), controlPoint1: CGPoint(x: 18, y: 59), controlPoint2: CGPoint(x: 8, y: 34))
            hull.close()
            paint(ctx, hull, [0xE9B077, 0xC07E44, 0x8C5427], shadow: 2)
            inside(ctx, hull) {
                for y in [32, 44] as [CGFloat] {
                    let plank = UIBezierPath()
                    plank.move(to: CGPoint(x: 0, y: y - 6))
                    plank.addQuadCurve(to: CGPoint(x: 156, y: y - 8), controlPoint: CGPoint(x: 78, y: y + 8))
                    outline(plank, 0x6E421D, 1.6, alpha: 0.6)
                }
                let rim = UIBezierPath()
                rim.move(to: CGPoint(x: 0, y: 11))
                rim.addQuadCurve(to: CGPoint(x: 156, y: 9), controlPoint: CGPoint(x: 78, y: 27))
                outline(rim, 0xE5484D, 9)
                place(ctx, at: CGPoint(x: 0, y: 6)) { outline(rim, 0xFFFFFF, 2.6) }
            }
            outline(hull, 0x4E2C10, 2.6)
            // Can simidi
            let ring = ellipse(78, 38, 11)
            outline(ring, 0x4E2C10, 9.5)
            outline(ring, 0xFFFFFF, 6.5)
            for i in 0..<4 {
                let a = CGFloat(i) * .pi / 2 + 0.4
                outline(UIBezierPath(arcCenter: CGPoint(x: 78, y: 38), radius: 11, startAngle: a, endAngle: a + 0.7, clockwise: true), 0xE5484D, 6.5)
            }
        }
    }

    static var strawHat: UIImage {
        cached("straw-hat", size: CGSize(width: 72, height: 34)) { ctx, _ in
            let crown = UIBezierPath()
            crown.move(to: CGPoint(x: 18, y: 24))
            crown.addCurve(to: CGPoint(x: 54, y: 24), controlPoint1: CGPoint(x: 19, y: -4), controlPoint2: CGPoint(x: 53, y: -4))
            crown.close()
            let brim = ellipse(36, 24, 34, 7.5)
            paint(ctx, brim, [0xFFE9A8, 0xE2B658], stroke: 0x7D5518, width: 2.2)
            paint(ctx, crown, [0xFFEFBF, 0xE9C06A], stroke: 0x7D5518, width: 2.2)
            inside(ctx, crown) {
                let band = UIBezierPath()
                band.move(to: CGPoint(x: 16, y: 20))
                band.addQuadCurve(to: CGPoint(x: 56, y: 20), controlPoint: CGPoint(x: 36, y: 26))
                outline(band, 0xE5484D, 6)
            }
        }
    }

    /// Olta kamışı: sapı sol altta, ucu sağ üsttedir (`rodTip`, görüntü koordinatında).
    static let rodSize = CGSize(width: 84, height: 66)
    static let rodTip = CGPoint(x: 80, y: 8)

    static var fishingRod: UIImage {
        cached("fishing-rod", size: rodSize) { ctx, _ in
            let rod = UIBezierPath()
            rod.move(to: CGPoint(x: 5, y: 61))
            rod.addQuadCurve(to: rodTip, controlPoint: CGPoint(x: 40, y: 10))
            outline(rod, 0x3F2410, 4.6)
            outline(rod, 0xB9793B, 2.4)
            let grip = UIBezierPath()
            grip.move(to: CGPoint(x: 5, y: 61))
            grip.addLine(to: CGPoint(x: 18, y: 45))
            outline(grip, 0x3F2410, 8)
            outline(grip, 0xE5484D, 5)
            paint(ctx, ellipse(23, 46, 5), [0xE4E9EF, 0x98A3B0], stroke: 0x3A3F4B, width: 1.8)
        }
    }

    static var fishHook: UIImage {
        cached("fish-hook", size: CGSize(width: 26, height: 40)) { ctx, _ in
            // Şamandıra
            let float = ellipse(13, 9, 7.5)
            inside(ctx, float) {
                fill(UIBezierPath(rect: CGRect(x: 0, y: 0, width: 26, height: 9)), 0xE5484D)
                fill(UIBezierPath(rect: CGRect(x: 0, y: 9, width: 26, height: 10)), 0xFFFFFF)
                fill(ellipse(10, 5.5, 2.4, 1.6), 0xFFFFFF, alpha: 0.8)
            }
            outline(float, 0x3A3F4B, 1.8)
            let hook = UIBezierPath()
            hook.move(to: CGPoint(x: 13, y: 17))
            hook.addLine(to: CGPoint(x: 13, y: 29))
            hook.addArc(withCenter: CGPoint(x: 8, y: 30), radius: 5.5, startAngle: 0, endAngle: .pi, clockwise: true)
            hook.addLine(to: CGPoint(x: 6, y: 26))
            outline(hook, 0x3A3F4B, 4)
            outline(hook, 0xD5DCE4, 2)
        }
    }

    // MARK: Deniz dibi

    static var crab: UIImage {
        cached("crab", size: CGSize(width: 60, height: 42)) { ctx, _ in
            for side in [-1, 1] as [CGFloat] {
                for i in 0..<3 {
                    let y = 27 + CGFloat(i) * 3.5
                    let leg = UIBezierPath()
                    leg.move(to: CGPoint(x: 30 + side * 13, y: y))
                    leg.addQuadCurve(to: CGPoint(x: 30 + side * (23 - CGFloat(i) * 3), y: 39), controlPoint: CGPoint(x: 30 + side * 24, y: y - 2))
                    outline(leg, 0x9C2A1C, 3)
                }
                let arm = UIBezierPath()
                arm.move(to: CGPoint(x: 30 + side * 15, y: 24))
                arm.addQuadCurve(to: CGPoint(x: 30 + side * 22, y: 14), controlPoint: CGPoint(x: 30 + side * 24, y: 24))
                outline(arm, 0x9C2A1C, 5)
                outline(arm, 0xF0644C, 2.6)
                let claw = UIBezierPath()
                claw.move(to: CGPoint(x: 30 + side * 22, y: 15))
                claw.addArc(withCenter: CGPoint(x: 30 + side * 22, y: 8.5), radius: 6.5, startAngle: .pi / 2, endAngle: side > 0 ? -.pi * 0.35 : -.pi * 0.65, clockwise: side < 0)
                claw.addLine(to: CGPoint(x: 30 + side * 21, y: 8))
                claw.addLine(to: CGPoint(x: 30 + side * 19, y: 1.5))
                claw.addQuadCurve(to: CGPoint(x: 30 + side * 22, y: 15), controlPoint: CGPoint(x: 30 + side * 13, y: 11))
                claw.close()
                paint(ctx, claw, [0xFF8A70, 0xE24B33], stroke: 0x8A2214, width: 2)
                outline(line([CGPoint(x: 30 + side * 6, y: 18), CGPoint(x: 30 + side * 7, y: 10)]), 0x8A2214, 2.4)
            }
            paint(ctx, ellipse(30, 27, 17, 11), [0xFF9C80, 0xE8513A, 0xC23822], stroke: 0x8A2214, width: 2.2)
            for side in [-1, 1] as [CGFloat] { eye(at: CGPoint(x: 30 + side * 7, y: 9), radius: 4.4, ring: 0x8A2214) }
            smile(at: CGPoint(x: 30, y: 28), width: 10, depth: 6, color: 0x7A1C10, lineWidth: 2)
        }
    }

    static var treasureChest: UIImage {
        cached("treasure-chest", size: CGSize(width: 74, height: 62)) { ctx, _ in
            glow(ctx, at: CGPoint(x: 37, y: 26), radius: 34, color: 0xFFE27A, alpha: 0.75)
            let lid = UIBezierPath()
            lid.move(to: CGPoint(x: 10, y: 20))
            lid.addCurve(to: CGPoint(x: 64, y: 20), controlPoint1: CGPoint(x: 10, y: -2), controlPoint2: CGPoint(x: 64, y: -2))
            lid.close()
            paint(ctx, lid, [0xB9743A, 0x7E4A20], stroke: 0x4A2A10, width: 2.4)
            for (x, y) in [(18, 27), (27, 24), (37, 22), (47, 24), (56, 27), (22, 30), (33, 28), (44, 28), (52, 31)] as [(CGFloat, CGFloat)] {
                paint(ctx, ellipse(x, y, 5.5, 5), [0xFFF0A6, 0xF5B82E], stroke: 0xA86F0C, width: 1.4)
            }
            let box = UIBezierPath(roundedRect: CGRect(x: 9, y: 31, width: 56, height: 27), cornerRadius: 4)
            paint(ctx, box, [0xCB8648, 0x8A5224], stroke: 0x4A2A10, width: 2.4)
            for x in [17, 51] as [CGFloat] {
                paint(ctx, UIBezierPath(rect: CGRect(x: x, y: 31, width: 6, height: 27)), [0xFFDE73, 0xD99A1E], stroke: 0x7A5208, width: 1.2)
            }
            paint(ctx, UIBezierPath(roundedRect: CGRect(x: 31, y: 34, width: 12, height: 13), cornerRadius: 3), [0xFFE58A, 0xE0A21C], stroke: 0x7A5208, width: 1.6)
            fill(ellipse(37, 40, 2), 0x4A2A10)
        }
    }

    static var starfish: UIImage {
        cached("starfish", size: CGSize(width: 36, height: 34)) { ctx, _ in
            let points = (0..<10).map { i -> CGPoint in
                let a = CGFloat(i) / 10 * .pi * 2 - .pi / 2
                let r: CGFloat = i.isMultiple(of: 2) ? 16 : 7.5
                return CGPoint(x: 18 + cos(a) * r, y: 18 + sin(a) * r)
            }
            paint(ctx, smooth(points), [0xFFC98A, 0xF2824A], stroke: 0xA3481A, width: 2)
            fill(ellipse(14.5, 17, 1.6), 0x5A2408)
            fill(ellipse(21.5, 17, 1.6), 0x5A2408)
            smile(at: CGPoint(x: 18, y: 20), width: 5, depth: 3.5, color: 0x5A2408, lineWidth: 1.4)
        }
    }
}
