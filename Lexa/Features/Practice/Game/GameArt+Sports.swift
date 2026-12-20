import UIKit

/// Basket, balon, penaltı ve meyve oyunlarının çizimleri (Core Graphics).
extension GameArt {
    /// Doğrusal geçiş; `clip` verilirse yalnız o alanı boyar.
    private static func gradient(_ ctx: CGContext, _ colors: [UInt32], from a: CGPoint, to b: CGPoint, locations: [CGFloat]? = nil, clip: CGRect? = nil) {
        let cg = colors.map { UIColor(hex: $0).cgColor } as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cg, locations: locations) else { return }
        ctx.saveGState()
        if let clip { ctx.clip(to: clip) }
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    private static func radial(_ ctx: CGContext, _ colors: [UInt32], center: CGPoint, radius: CGFloat, focus: CGPoint? = nil) {
        let cg = colors.map { UIColor(hex: $0).cgColor } as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cg, locations: nil) else { return }
        ctx.drawRadialGradient(g, startCenter: focus ?? center, startRadius: 0, endCenter: center, endRadius: radius, options: [.drawsAfterEndLocation])
    }

    private static func gloss(_ ctx: CGContext, in r: CGRect, alpha: CGFloat = 0.55) {
        UIColor.white.withAlphaComponent(alpha).setFill()
        let g = UIBezierPath(ovalIn: CGRect(x: r.minX + r.width * 0.2, y: r.minY + r.height * 0.12, width: r.width * 0.28, height: r.height * 0.2))
        ctx.saveGState()
        ctx.translateBy(x: g.bounds.midX, y: g.bounds.midY)
        ctx.rotate(by: -0.5)
        ctx.translateBy(x: -g.bounds.midX, y: -g.bounds.midY)
        g.fill()
        ctx.restoreGState()
    }

    // MARK: Basket

    static func basketball(_ d: CGFloat) -> UIImage {
        cached("basketball-\(Int(d))", size: CGSize(width: d, height: d)) { ctx, size in
            let r = CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
            let path = UIBezierPath(ovalIn: r)
            ctx.saveGState()
            path.addClip()
            radial(ctx, [0xFFB25E, 0xF07A22, 0xB9520F], center: CGPoint(x: r.midX, y: r.midY), radius: r.width * 0.62, focus: CGPoint(x: r.midX - r.width * 0.18, y: r.midY - r.height * 0.2))
            // Dikişler
            UIColor(hex: 0x3B1D0A).setStroke()
            let lw = max(1.2, d * 0.045)
            let v = UIBezierPath()
            v.move(to: CGPoint(x: r.midX, y: r.minY))
            v.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            v.move(to: CGPoint(x: r.minX, y: r.midY))
            v.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            v.lineWidth = lw
            v.stroke()
            let c1 = UIBezierPath()
            c1.move(to: CGPoint(x: r.minX + r.width * 0.18, y: r.minY))
            c1.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.18, y: r.maxY), controlPoint: CGPoint(x: r.minX + r.width * 0.5, y: r.midY))
            c1.move(to: CGPoint(x: r.maxX - r.width * 0.18, y: r.minY))
            c1.addQuadCurve(to: CGPoint(x: r.maxX - r.width * 0.18, y: r.maxY), controlPoint: CGPoint(x: r.maxX - r.width * 0.5, y: r.midY))
            c1.lineWidth = lw
            c1.stroke()
            gloss(ctx, in: r, alpha: 0.35)
            ctx.restoreGState()
            UIColor(hex: 0x7A3A0C).setStroke()
            path.lineWidth = max(1.5, d * 0.05)
            path.stroke()
        }
    }

    /// Pano: beyaz, gri çerçeveli, ortada kırmızı kare. Alt ortası çemberin bağlandığı yer.
    static func backboard(_ size: CGSize) -> UIImage {
        cached("backboard-\(Int(size.width))x\(Int(size.height))", size: size) { ctx, size in
            let r = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 4, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            UIColor(hex: 0xF7FAFC).setFill()
            UIBezierPath(roundedRect: r, cornerRadius: 6).fill()
            ctx.restoreGState()
            UIColor(hex: 0x5B6574).setStroke()
            let frame = UIBezierPath(roundedRect: r, cornerRadius: 6)
            frame.lineWidth = 3
            frame.stroke()
            let inner = CGRect(x: r.midX - r.width * 0.2, y: r.maxY - r.height * 0.52, width: r.width * 0.4, height: r.height * 0.36)
            UIColor(hex: 0xE5484D).setStroke()
            let sq = UIBezierPath(rect: inner)
            sq.lineWidth = 3
            sq.stroke()
            UIColor.white.withAlphaComponent(0.6).setFill()
            UIBezierPath(rect: CGRect(x: r.minX + 6, y: r.minY + 5, width: r.width * 0.3, height: 3)).fill()
        }
    }

    /// Çember (önden, hafif perspektif) ve file. Üst kısımda çember; altında file.
    static func hoop(width: CGFloat) -> UIImage {
        let netH = width * 0.62
        let size = CGSize(width: width + 6, height: netH + width * 0.22)
        return cached("hoop-\(Int(width))", size: size) { ctx, size in
            let rimH = width * 0.2
            let rim = CGRect(x: 3, y: 2, width: width, height: rimH)
            // File
            UIColor.white.withAlphaComponent(0.95).setStroke()
            let top = rim.midY
            let bottom = top + netH
            let n = 6
            for i in 0...n {
                let t = CGFloat(i) / CGFloat(n)
                let xTop = rim.minX + rim.width * t
                let xBottom = rim.minX + rim.width * 0.22 + rim.width * 0.56 * t
                let line = UIBezierPath()
                line.move(to: CGPoint(x: xTop, y: top))
                line.addQuadCurve(to: CGPoint(x: xBottom, y: bottom), controlPoint: CGPoint(x: (xTop + xBottom) / 2 + (t - 0.5) * 6, y: top + netH * 0.6))
                line.lineWidth = 1.6
                line.stroke()
            }
            for k in 1...4 {
                let f = CGFloat(k) / 4.4
                let y = top + netH * f
                let inset = rim.width * 0.22 * f
                let row = UIBezierPath()
                row.move(to: CGPoint(x: rim.minX + inset, y: y))
                row.addQuadCurve(to: CGPoint(x: rim.maxX - inset, y: y), controlPoint: CGPoint(x: rim.midX, y: y + 5))
                row.lineWidth = 1.4
                row.stroke()
            }
            // Çember
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 2, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            let ring = UIBezierPath(ovalIn: rim)
            ring.lineWidth = max(3.5, width * 0.07)
            UIColor(hex: 0xE8571C).setStroke()
            ring.stroke()
            ctx.restoreGState()
            let hl = UIBezierPath(ovalIn: rim.insetBy(dx: 2, dy: 1))
            hl.lineWidth = 1
            UIColor(hex: 0xFFA36B).setStroke()
            hl.stroke()
            _ = size
        }
    }

    /// Basket sahası: gökyüzü, şehir silüeti, tel örgü ve ahşap parke.
    static func courtBackground(size: CGSize, floorFromTop floorY: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            let ctx = context.cgContext
            let w = size.width, h = size.height
            gradient(ctx, [0x5FA8E8, 0x9ED2F5, 0xFCE9D2], from: .zero, to: CGPoint(x: 0, y: floorY - 60), locations: [0, 0.6, 1])
            var rng = SeededGenerator(seed: 7)
            // Şehir silüeti
            var x: CGFloat = -10
            while x < w {
                let bw = CGFloat.random(in: 34...70, using: &rng)
                let bh = CGFloat.random(in: 60...170, using: &rng)
                let rect = CGRect(x: x, y: floorY - 70 - bh, width: bw, height: bh + 70)
                UIColor(hex: [0x9DB4CE, 0x8AA3C1, 0xA9BFD6].randomElement(using: &rng)!).setFill()
                UIBezierPath(rect: rect).fill()
                UIColor(hex: 0xE6F0FA).withAlphaComponent(0.55).setFill()
                var wy = rect.minY + 10
                while wy < floorY - 80 {
                    var wx = rect.minX + 6
                    while wx < rect.maxX - 8 {
                        if Bool.random(using: &rng) { UIBezierPath(rect: CGRect(x: wx, y: wy, width: 5, height: 7)).fill() }
                        wx += 11
                    }
                    wy += 14
                }
                x += bw + CGFloat.random(in: 2...8, using: &rng)
            }
            // Duvar
            let wall = CGRect(x: 0, y: floorY - 70, width: w, height: 70)
            gradient(ctx, [0xC96F4A, 0xA9563A], from: CGPoint(x: 0, y: wall.minY), to: CGPoint(x: 0, y: wall.maxY), clip: wall)
            UIColor(hex: 0x8C4630).withAlphaComponent(0.5).setStroke()
            for row in stride(from: wall.minY + 10, to: wall.maxY, by: 10) {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: 0, y: row)); l.addLine(to: CGPoint(x: w, y: row))
                l.lineWidth = 1; l.stroke()
                var bx: CGFloat = Int(row / 10).isMultiple(of: 2) ? 0 : 12
                while bx < w {
                    let v = UIBezierPath()
                    v.move(to: CGPoint(x: bx, y: row - 10)); v.addLine(to: CGPoint(x: bx, y: row))
                    v.lineWidth = 1; v.stroke()
                    bx += 24
                }
            }
            // Tel örgü
            UIColor(hex: 0x6F7C8C).withAlphaComponent(0.45).setStroke()
            let fenceTop = floorY - 150
            var fx: CGFloat = -150
            while fx < w + 150 {
                let a = UIBezierPath()
                a.move(to: CGPoint(x: fx, y: fenceTop)); a.addLine(to: CGPoint(x: fx + 80, y: wall.minY))
                a.move(to: CGPoint(x: fx + 80, y: fenceTop)); a.addLine(to: CGPoint(x: fx, y: wall.minY))
                a.lineWidth = 1; a.stroke()
                fx += 14
            }
            UIColor(hex: 0x56616F).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: fenceTop - 3, width: w, height: 4)).fill()
            // Parke
            let floor = CGRect(x: 0, y: floorY, width: w, height: h - floorY)
            gradient(ctx, [0xE2A765, 0xC98845], from: CGPoint(x: 0, y: floor.minY), to: CGPoint(x: 0, y: h), clip: floor)
            UIColor(hex: 0xA86C30).withAlphaComponent(0.35).setStroke()
            for row in stride(from: floor.minY + 12, to: h, by: 12) {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: 0, y: row)); l.addLine(to: CGPoint(x: w, y: row))
                l.lineWidth = 1; l.stroke()
            }
            UIColor.white.withAlphaComponent(0.85).setStroke()
            let key = UIBezierPath(ovalIn: CGRect(x: w / 2 - w * 0.3, y: floorY + 30, width: w * 0.6, height: 90))
            key.lineWidth = 3; key.stroke()
            let line = UIBezierPath()
            line.move(to: CGPoint(x: 0, y: floorY + 8)); line.addLine(to: CGPoint(x: w, y: floorY + 8))
            line.lineWidth = 3; line.stroke()
        }
    }

    // MARK: Balon

    static let balloonColors: [UInt32] = [0xF0435A, 0x3B8BEB, 0xF5B82E, 0x38B26B, 0xA15DE6]

    static func balloon(_ color: UInt32, width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: width * 1.3)
        return cached("balloon-\(color)-\(Int(width))", size: size) { ctx, size in
            let w = size.width
            let body = CGRect(x: 2, y: 2, width: w - 4, height: w * 1.16)
            let p = UIBezierPath()
            p.move(to: CGPoint(x: body.midX, y: body.maxY))
            p.addCurve(to: CGPoint(x: body.minX, y: body.minY + body.height * 0.42),
                       controlPoint1: CGPoint(x: body.midX - body.width * 0.36, y: body.maxY - body.height * 0.08),
                       controlPoint2: CGPoint(x: body.minX, y: body.minY + body.height * 0.72))
            p.addCurve(to: CGPoint(x: body.midX, y: body.minY),
                       controlPoint1: CGPoint(x: body.minX, y: body.minY + body.height * 0.15),
                       controlPoint2: CGPoint(x: body.midX - body.width * 0.3, y: body.minY))
            p.addCurve(to: CGPoint(x: body.maxX, y: body.minY + body.height * 0.42),
                       controlPoint1: CGPoint(x: body.midX + body.width * 0.3, y: body.minY),
                       controlPoint2: CGPoint(x: body.maxX, y: body.minY + body.height * 0.15))
            p.addCurve(to: CGPoint(x: body.midX, y: body.maxY),
                       controlPoint1: CGPoint(x: body.maxX, y: body.minY + body.height * 0.72),
                       controlPoint2: CGPoint(x: body.midX + body.width * 0.36, y: body.maxY - body.height * 0.08))
            p.close()
            let base = UIColor(hex: color)
            var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
            base.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
            let light = UIColor(hue: hue, saturation: sat * 0.55, brightness: min(1, bri * 1.15), alpha: 1)
            let dark = UIColor(hue: hue, saturation: min(1, sat * 1.1), brightness: bri * 0.7, alpha: 1)
            ctx.saveGState()
            p.addClip()
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [light.cgColor, base.cgColor, dark.cgColor] as CFArray, locations: [0, 0.45, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: body.midX - w * 0.15, y: body.minY + body.height * 0.3), startRadius: 0,
                                       endCenter: CGPoint(x: body.midX, y: body.midY), endRadius: w * 0.7, options: [.drawsAfterEndLocation])
            }
            UIColor.white.withAlphaComponent(0.7).setFill()
            UIBezierPath(ovalIn: CGRect(x: body.minX + w * 0.2, y: body.minY + body.height * 0.12, width: w * 0.16, height: body.height * 0.22)).fill()
            UIColor.white.withAlphaComponent(0.5).setFill()
            UIBezierPath(ovalIn: CGRect(x: body.minX + w * 0.2, y: body.minY + body.height * 0.4, width: w * 0.07, height: w * 0.07)).fill()
            ctx.restoreGState()
            // Düğüm
            dark.setFill()
            let knot = UIBezierPath()
            knot.move(to: CGPoint(x: body.midX, y: body.maxY - 2))
            knot.addLine(to: CGPoint(x: body.midX - w * 0.07, y: body.maxY + w * 0.09))
            knot.addLine(to: CGPoint(x: body.midX + w * 0.07, y: body.maxY + w * 0.09))
            knot.close()
            knot.fill()
        }
    }

    /// Dart: uç yukarı bakar.
    static var dart: UIImage {
        cached("dart", size: CGSize(width: 18, height: 54)) { ctx, size in
            let cx = size.width / 2
            // Uç
            UIColor(hex: 0xB8C2CC).setFill()
            let tip = UIBezierPath()
            tip.move(to: CGPoint(x: cx, y: 0))
            tip.addLine(to: CGPoint(x: cx - 2, y: 12))
            tip.addLine(to: CGPoint(x: cx + 2, y: 12))
            tip.close()
            tip.fill()
            // Gövde
            UIColor(hex: 0x2B3340).setFill()
            UIBezierPath(roundedRect: CGRect(x: cx - 3.5, y: 11, width: 7, height: 24), cornerRadius: 3).fill()
            UIColor(hex: 0xF5B82E).setFill()
            UIBezierPath(rect: CGRect(x: cx - 3.5, y: 17, width: 7, height: 3)).fill()
            // Kanatlar
            UIColor(hex: 0xF0435A).setFill()
            let f = UIBezierPath()
            f.move(to: CGPoint(x: cx, y: 32))
            f.addLine(to: CGPoint(x: 0, y: 52))
            f.addLine(to: CGPoint(x: cx, y: 46))
            f.addLine(to: CGPoint(x: size.width, y: 52))
            f.close()
            f.fill()
            _ = ctx
        }
    }

    // MARK: Futbol

    static func soccerBall(_ d: CGFloat) -> UIImage {
        cached("soccer-\(Int(d))", size: CGSize(width: d, height: d)) { ctx, size in
            let r = CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
            let path = UIBezierPath(ovalIn: r)
            ctx.saveGState()
            path.addClip()
            radial(ctx, [0xFFFFFF, 0xEDEFF2, 0xB9C0C8], center: CGPoint(x: r.midX, y: r.midY), radius: r.width * 0.62, focus: CGPoint(x: r.midX - r.width * 0.15, y: r.midY - r.height * 0.2))
            func pentagon(_ c: CGPoint, _ rad: CGFloat, _ rot: CGFloat) {
                let p = UIBezierPath()
                for i in 0..<5 {
                    let a = rot + CGFloat(i) / 5 * .pi * 2 - .pi / 2
                    let pt = CGPoint(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad)
                    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                }
                p.close()
                UIColor(hex: 0x1D2230).setFill()
                p.fill()
            }
            let c = CGPoint(x: r.midX, y: r.midY)
            pentagon(c, r.width * 0.19, 0)
            for i in 0..<5 {
                let a = CGFloat(i) / 5 * .pi * 2 - .pi / 2
                pentagon(CGPoint(x: c.x + cos(a) * r.width * 0.5, y: c.y + sin(a) * r.width * 0.5), r.width * 0.17, .pi)
                UIColor(hex: 0x1D2230).setStroke()
                let l = UIBezierPath()
                l.move(to: CGPoint(x: c.x + cos(a) * r.width * 0.19, y: c.y + sin(a) * r.width * 0.19))
                l.addLine(to: CGPoint(x: c.x + cos(a) * r.width * 0.36, y: c.y + sin(a) * r.width * 0.36))
                l.lineWidth = max(1, d * 0.03)
                l.stroke()
            }
            gloss(ctx, in: r, alpha: 0.5)
            ctx.restoreGState()
            UIColor(hex: 0x5B6574).setStroke()
            path.lineWidth = max(1, d * 0.035)
            path.stroke()
        }
    }

    /// Kale: direkler, üst direk ve file. `size` kalenin dış ölçüsü.
    static func goal(_ size: CGSize) -> UIImage {
        cached("goal-\(Int(size.width))x\(Int(size.height))", size: size) { ctx, size in
            let post: CGFloat = max(6, size.width * 0.022)
            let inner = CGRect(x: post, y: post, width: size.width - post * 2, height: size.height - post)
            // File (arka)
            UIColor.white.withAlphaComponent(0.18).setFill()
            UIBezierPath(rect: inner).fill()
            UIColor.white.withAlphaComponent(0.55).setStroke()
            let mesh: CGFloat = 12
            var x = inner.minX
            while x <= inner.maxX {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: x, y: inner.minY)); l.addLine(to: CGPoint(x: x + (x - inner.midX) * 0.06, y: inner.maxY))
                l.lineWidth = 1; l.stroke()
                x += mesh
            }
            var y = inner.minY
            while y <= inner.maxY {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: inner.minX, y: y)); l.addLine(to: CGPoint(x: inner.maxX, y: y))
                l.lineWidth = 1; l.stroke()
                y += mesh
            }
            // Direkler
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 2, height: 3), blur: 3, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: size.width, height: post), cornerRadius: post / 2).fill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: post, height: size.height), cornerRadius: post / 2).fill()
            UIBezierPath(roundedRect: CGRect(x: size.width - post, y: 0, width: post, height: size.height), cornerRadius: post / 2).fill()
            ctx.restoreGState()
            UIColor(hex: 0xD5DCE4).setFill()
            UIBezierPath(rect: CGRect(x: post * 0.6, y: post, width: post * 0.4, height: size.height - post)).fill()
            UIBezierPath(rect: CGRect(x: size.width - post * 0.4, y: post, width: post * 0.4, height: size.height - post)).fill()
        }
    }

    /// Stadyum: tribün ve seyirciler, reklam panoları, çizgili çim ve ceza sahası çizgileri.
    static func pitchBackground(size: CGSize, goalLineFromTop lineY: CGFloat, goalWidth: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            let ctx = context.cgContext
            let w = size.width, h = size.height
            let standBottom = lineY - 80
            gradient(ctx, [0x4E8FD6, 0x8EC6F0], from: .zero, to: CGPoint(x: 0, y: standBottom - 120))
            // Tribün
            let stand = CGRect(x: 0, y: standBottom - 150, width: w, height: 150)
            gradient(ctx, [0x3A4556, 0x2A3240], from: CGPoint(x: 0, y: stand.minY), to: CGPoint(x: 0, y: stand.maxY), clip: stand)
            var rng = SeededGenerator(seed: 11)
            let crowd: [UInt32] = [0xF0435A, 0xFFFFFF, 0xF5B82E, 0x3B8BEB, 0xFF9F3D, 0xE6E9EE, 0x38B26B]
            var row = stand.minY + 10
            while row < stand.maxY - 6 {
                var cx: CGFloat = CGFloat.random(in: 0...6, using: &rng)
                while cx < w {
                    UIColor(hex: crowd.randomElement(using: &rng)!).withAlphaComponent(0.5).setFill()
                    UIBezierPath(ovalIn: CGRect(x: cx, y: row + CGFloat.random(in: -1...1, using: &rng), width: 6, height: 6)).fill()
                    UIColor(hex: 0xE8C4A0).withAlphaComponent(0.45).setFill()
                    UIBezierPath(ovalIn: CGRect(x: cx + 1, y: row - 4, width: 4, height: 4)).fill()
                    cx += CGFloat.random(in: 7...10, using: &rng)
                }
                row += 12
            }
            UIColor(hex: 0x1D2230).withAlphaComponent(0.4).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: stand.minY - 6, width: w, height: 6)).fill()
            // Reklam panoları
            let boards = CGRect(x: 0, y: standBottom, width: w, height: 22)
            let boardColors: [UInt32] = [0x2E7DE1, 0xF0435A, 0xF5B82E, 0x38B26B]
            var bx: CGFloat = 0
            var i = 0
            while bx < w {
                UIColor(hex: boardColors[i % boardColors.count]).setFill()
                UIBezierPath(rect: CGRect(x: bx, y: boards.minY, width: 90, height: boards.height)).fill()
                UIColor.white.withAlphaComponent(0.85).setFill()
                UIBezierPath(roundedRect: CGRect(x: bx + 18, y: boards.minY + 8, width: 54, height: 6), cornerRadius: 3).fill()
                bx += 90; i += 1
            }
            // Çim
            let grass = CGRect(x: 0, y: boards.maxY, width: w, height: h - boards.maxY)
            gradient(ctx, [0x5DB847, 0x3F9A33], from: CGPoint(x: 0, y: grass.minY), to: CGPoint(x: 0, y: h), clip: grass)
            // Çim şeritleri (perspektif)
            UIColor.white.withAlphaComponent(0.07).setFill()
            var sy = grass.minY
            var band: CGFloat = 14
            var on = true
            while sy < h {
                if on { UIBezierPath(rect: CGRect(x: 0, y: sy, width: w, height: band)).fill() }
                sy += band; band *= 1.18; on.toggle()
            }
            // Çizgiler
            UIColor.white.withAlphaComponent(0.9).setStroke()
            let goalLine = UIBezierPath()
            goalLine.move(to: CGPoint(x: 0, y: lineY)); goalLine.addLine(to: CGPoint(x: w, y: lineY))
            goalLine.lineWidth = 3; goalLine.stroke()
            let boxW = min(w - 20, goalWidth * 1.7)
            let box = UIBezierPath()
            box.move(to: CGPoint(x: w / 2 - boxW / 2, y: lineY))
            box.addLine(to: CGPoint(x: w / 2 - boxW / 2 - 18, y: lineY + 120))
            box.addLine(to: CGPoint(x: w / 2 + boxW / 2 + 18, y: lineY + 120))
            box.addLine(to: CGPoint(x: w / 2 + boxW / 2, y: lineY))
            box.lineWidth = 3; box.stroke()
            let arc = UIBezierPath(arcCenter: CGPoint(x: w / 2, y: lineY + 120), radius: 60, startAngle: 0.35, endAngle: .pi - 0.35, clockwise: true)
            arc.lineWidth = 3; arc.stroke()
        }
    }

    /// Kaleci eldiveni.
    static var glove: UIImage {
        cached("glove", size: CGSize(width: 22, height: 24)) { ctx, size in
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 1.5, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            UIColor(hex: 0xFFE14D).setFill()
            UIBezierPath(roundedRect: CGRect(x: 2, y: 2, width: size.width - 4, height: size.height - 6), cornerRadius: 8).fill()
            ctx.restoreGState()
            UIColor(hex: 0x1D2230).setFill()
            UIBezierPath(roundedRect: CGRect(x: 3, y: size.height - 9, width: size.width - 6, height: 6), cornerRadius: 2).fill()
            UIColor(hex: 0xD9B11E).setStroke()
            for k in 0..<3 {
                let x = 7 + CGFloat(k) * 4
                let l = UIBezierPath()
                l.move(to: CGPoint(x: x, y: 4)); l.addLine(to: CGPoint(x: x, y: 10))
                l.lineWidth = 1; l.stroke()
            }
        }
    }

    // MARK: Meyve

    enum Fruit: Int, CaseIterable { case apple, orange, pear, plum, peach }

    static func fruit(_ kind: Fruit, width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: width * 1.12)
        return cached("fruit-\(kind.rawValue)-\(Int(width))", size: size) { ctx, size in
            let w = size.width
            let body: UIBezierPath
            let colors: [UInt32]
            switch kind {
            case .apple:
                body = UIBezierPath()
                let r = CGRect(x: 2, y: w * 0.2, width: w - 4, height: w * 0.88)
                body.move(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.1))
                body.addCurve(to: CGPoint(x: r.midX, y: r.maxY - 2), controlPoint1: CGPoint(x: r.minX - r.width * 0.1, y: r.minY - r.height * 0.15), controlPoint2: CGPoint(x: r.minX, y: r.maxY + r.height * 0.05))
                body.addCurve(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.1), controlPoint1: CGPoint(x: r.maxX, y: r.maxY + r.height * 0.05), controlPoint2: CGPoint(x: r.maxX + r.width * 0.1, y: r.minY - r.height * 0.15))
                colors = [0xFF8A7A, 0xE5303F, 0x9E1426]
            case .orange:
                body = UIBezierPath(ovalIn: CGRect(x: 2, y: w * 0.18, width: w - 4, height: w * 0.9))
                colors = [0xFFCB6B, 0xFF9A1F, 0xD46A00]
            case .pear:
                body = UIBezierPath()
                let r = CGRect(x: 3, y: w * 0.12, width: w - 6, height: w * 0.98)
                body.move(to: CGPoint(x: r.midX, y: r.minY))
                body.addCurve(to: CGPoint(x: r.midX, y: r.maxY), controlPoint1: CGPoint(x: r.midX - r.width * 0.3, y: r.minY), controlPoint2: CGPoint(x: r.minX - r.width * 0.12, y: r.maxY))
                body.addCurve(to: CGPoint(x: r.midX, y: r.minY), controlPoint1: CGPoint(x: r.maxX + r.width * 0.12, y: r.maxY), controlPoint2: CGPoint(x: r.midX + r.width * 0.3, y: r.minY))
                colors = [0xE8F58A, 0xB9D93A, 0x7FA51E]
            case .plum:
                body = UIBezierPath(ovalIn: CGRect(x: 5, y: w * 0.16, width: w - 10, height: w * 0.92))
                colors = [0xC98BEB, 0x8A3FC4, 0x55207E]
            case .peach:
                body = UIBezierPath(ovalIn: CGRect(x: 2, y: w * 0.18, width: w - 4, height: w * 0.9))
                colors = [0xFFE0B0, 0xFFA77A, 0xE8615A]
            }
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 3, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            UIColor(hex: colors[1]).setFill()
            body.fill()
            ctx.restoreGState()
            ctx.saveGState()
            body.addClip()
            let bb = body.bounds
            radial(ctx, colors, center: CGPoint(x: bb.midX, y: bb.midY), radius: bb.width * 0.7, focus: CGPoint(x: bb.midX - bb.width * 0.2, y: bb.midY - bb.height * 0.2))
            if kind == .orange {
                UIColor(hex: 0xD46A00).withAlphaComponent(0.25).setFill()
                var rng = SeededGenerator(seed: 3)
                for _ in 0..<30 {
                    UIBezierPath(ovalIn: CGRect(x: CGFloat.random(in: bb.minX...bb.maxX, using: &rng), y: CGFloat.random(in: bb.minY...bb.maxY, using: &rng), width: 1.6, height: 1.6)).fill()
                }
            }
            if kind == .peach {
                UIColor(hex: 0xD9524C).withAlphaComponent(0.35).setStroke()
                let crease = UIBezierPath()
                crease.move(to: CGPoint(x: bb.midX + 2, y: bb.minY + 3))
                crease.addQuadCurve(to: CGPoint(x: bb.midX + 4, y: bb.maxY - 6), controlPoint: CGPoint(x: bb.midX - bb.width * 0.15, y: bb.midY))
                crease.lineWidth = 2; crease.stroke()
            }
            gloss(ctx, in: bb, alpha: 0.5)
            ctx.restoreGState()
            // Sap ve yaprak
            UIColor(hex: 0x6B4423).setStroke()
            let stem = UIBezierPath()
            stem.move(to: CGPoint(x: w / 2, y: w * 0.3))
            stem.addQuadCurve(to: CGPoint(x: w / 2 + 3, y: 2), controlPoint: CGPoint(x: w / 2 - 2, y: w * 0.12))
            stem.lineWidth = max(2, w * 0.05)
            stem.lineCapStyle = .round
            stem.stroke()
            if kind != .plum {
                UIColor(hex: 0x4FB548).setFill()
                let leaf = UIBezierPath()
                leaf.move(to: CGPoint(x: w / 2 + 2, y: w * 0.12))
                leaf.addQuadCurve(to: CGPoint(x: w / 2 + w * 0.34, y: w * 0.02), controlPoint: CGPoint(x: w / 2 + w * 0.12, y: -w * 0.06))
                leaf.addQuadCurve(to: CGPoint(x: w / 2 + 2, y: w * 0.12), controlPoint: CGPoint(x: w / 2 + w * 0.22, y: w * 0.2))
                leaf.fill()
            }
        }
    }

    /// Hasır sepet; üst kenarı (ağız) görselin üst %30'unda.
    static func basket(width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: width * 0.62)
        return cached("basket-\(Int(width))", size: size) { ctx, size in
            let w = size.width, h = size.height
            let body = UIBezierPath()
            body.move(to: CGPoint(x: 4, y: h * 0.22))
            body.addLine(to: CGPoint(x: w - 4, y: h * 0.22))
            body.addLine(to: CGPoint(x: w - w * 0.12, y: h - 3))
            body.addLine(to: CGPoint(x: w * 0.12, y: h - 3))
            body.close()
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 4, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            UIColor(hex: 0xC98A48).setFill()
            body.fill()
            ctx.restoreGState()
            ctx.saveGState()
            body.addClip()
            gradient(ctx, [0xDDA35E, 0xB0733A], from: CGPoint(x: 0, y: h * 0.22), to: CGPoint(x: 0, y: h))
            // Örgü
            UIColor(hex: 0x8C5726).withAlphaComponent(0.55).setStroke()
            var y = h * 0.22 + 8
            while y < h {
                let l = UIBezierPath()
                var x: CGFloat = 0
                l.move(to: CGPoint(x: 0, y: y))
                while x <= w { l.addLine(to: CGPoint(x: x, y: y + (Int(x / 8).isMultiple(of: 2) ? 2 : -2))); x += 8 }
                l.lineWidth = 2; l.stroke()
                y += 9
            }
            var x: CGFloat = 10
            while x < w {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: x, y: h * 0.22)); l.addLine(to: CGPoint(x: w / 2 + (x - w / 2) * 0.78, y: h))
                l.lineWidth = 1.5; l.stroke()
                x += 14
            }
            ctx.restoreGState()
            // Ağız kenarı
            UIColor(hex: 0x9A5F2B).setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: h * 0.14, width: w, height: h * 0.16), cornerRadius: h * 0.08).fill()
            UIColor(hex: 0xE6B276).setFill()
            UIBezierPath(roundedRect: CGRect(x: 3, y: h * 0.15, width: w - 6, height: h * 0.05), cornerRadius: 2).fill()
        }
    }
}
