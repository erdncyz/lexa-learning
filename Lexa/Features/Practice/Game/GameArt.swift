import UIKit

/// Kelime oyunlarının çizimleri: hepsi Core Graphics ile üretilir (görsel dosyası gerekmez).
/// Dokular bir kez çizilip önbellekte tutulur.
@MainActor
enum GameArt {
    private static var cache: [String: UIImage] = [:]

    static func cached(_ key: String, size: CGSize, scale: CGFloat = 0, draw: (CGContext, CGSize) -> Void) -> UIImage {
        if let image = cache[key] { return image }
        let format = UIGraphicsImageRendererFormat.default()
        if scale > 0 { format.scale = scale }
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            draw(ctx.cgContext, size)
        }
        cache[key] = image
        return image
    }

    static func clearCache() { cache.removeAll() }

    // MARK: Renkler

    struct CreatureStyle {
        let base: UInt32
        let light: UInt32
        let dark: UInt32
        let ring: UInt32
        let feature: Feature

        enum Feature { case horn, antennae, ears, sprout }
    }

    static let creatureStyles: [CreatureStyle] = [
        CreatureStyle(base: 0x4FA3F7, light: 0x9FD0FF, dark: 0x2C74C9, ring: 0x3B7FE0, feature: .horn),
        CreatureStyle(base: 0xA15DE6, light: 0xD3A8FF, dark: 0x7334B5, ring: 0x8B4FD8, feature: .antennae),
        CreatureStyle(base: 0xFF9F3D, light: 0xFFD08F, dark: 0xD9701A, ring: 0xF08A2C, feature: .ears),
        CreatureStyle(base: 0x52C46A, light: 0xA6EBA9, dark: 0x2F9145, ring: 0x3EAF58, feature: .sprout)
    ]

    // MARK: Karakterler

    /// Kutuların üstünde duran sevimli yaratık. `mood`: 0 mutlu, 1 sersem (yanlış vuruş).
    static func creature(_ style: Int, dizzy: Bool = false) -> UIImage {
        let s = creatureStyles[style % creatureStyles.count]
        return cached("creature-\(style)-\(dizzy)", size: CGSize(width: 96, height: 104)) { ctx, size in
            let w = size.width
            let h = size.height
            let bodyRect = CGRect(x: w * 0.17, y: h * 0.28, width: w * 0.66, height: h * 0.66)

            // Kollar (havaya kalkık), gövdenin arkasında.
            for side in [-1.0, 1.0] {
                ctx.saveGState()
                let cx = w / 2 + CGFloat(side) * w * 0.34
                ctx.translateBy(x: cx, y: h * 0.5)
                ctx.rotate(by: CGFloat(side) * (dizzy ? 0.3 : -0.55))
                let arm = UIBezierPath(roundedRect: CGRect(x: -w * 0.07, y: -h * 0.2, width: w * 0.14, height: h * 0.28), cornerRadius: w * 0.07)
                UIColor(hex: s.dark).setStroke()
                UIColor(hex: s.base).setFill()
                arm.lineWidth = 2.5
                arm.fill()
                arm.stroke()
                ctx.restoreGState()
            }

            // Özellik (boynuz, anten, kulak, filiz)
            drawFeature(s, ctx: ctx, bodyRect: bodyRect)

            // Gövde
            let body = blobPath(in: bodyRect)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 4, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            UIColor(hex: s.base).setFill()
            body.fill()
            ctx.restoreGState()

            ctx.saveGState()
            body.addClip()
            let colors = [UIColor(hex: s.light).cgColor, UIColor(hex: s.base).cgColor, UIColor(hex: s.dark).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1]) {
                ctx.drawRadialGradient(gradient,
                                       startCenter: CGPoint(x: bodyRect.minX + bodyRect.width * 0.35, y: bodyRect.minY + bodyRect.height * 0.25),
                                       startRadius: 2,
                                       endCenter: CGPoint(x: bodyRect.midX, y: bodyRect.midY + bodyRect.height * 0.1),
                                       endRadius: bodyRect.width * 0.75,
                                       options: [.drawsAfterEndLocation])
            }
            // Parlama
            UIColor.white.withAlphaComponent(0.35).setFill()
            UIBezierPath(ovalIn: CGRect(x: bodyRect.minX + bodyRect.width * 0.18, y: bodyRect.minY + bodyRect.height * 0.08, width: bodyRect.width * 0.3, height: bodyRect.height * 0.16)).fill()
            ctx.restoreGState()

            UIColor(hex: s.dark).setStroke()
            body.lineWidth = 2.5
            body.stroke()

            // Yanaklar
            UIColor(hex: 0xFF7FA8).withAlphaComponent(0.45).setFill()
            UIBezierPath(ovalIn: CGRect(x: bodyRect.minX + bodyRect.width * 0.1, y: bodyRect.minY + bodyRect.height * 0.55, width: bodyRect.width * 0.18, height: bodyRect.height * 0.1)).fill()
            UIBezierPath(ovalIn: CGRect(x: bodyRect.maxX - bodyRect.width * 0.28, y: bodyRect.minY + bodyRect.height * 0.55, width: bodyRect.width * 0.18, height: bodyRect.height * 0.1)).fill()

            // Gözler
            let eyeY = bodyRect.minY + bodyRect.height * 0.3
            for (i, ex) in [bodyRect.midX - bodyRect.width * 0.17, bodyRect.midX + bodyRect.width * 0.17].enumerated() {
                let eyeRect = CGRect(x: ex - bodyRect.width * 0.11, y: eyeY, width: bodyRect.width * 0.22, height: bodyRect.height * 0.25)
                if dizzy {
                    // Sersem: spiral benzeri X göz
                    UIColor(hex: 0x1D2230).setStroke()
                    let x = UIBezierPath()
                    let inset = eyeRect.insetBy(dx: eyeRect.width * 0.18, dy: eyeRect.height * 0.22)
                    x.move(to: CGPoint(x: inset.minX, y: inset.minY))
                    x.addLine(to: CGPoint(x: inset.maxX, y: inset.maxY))
                    x.move(to: CGPoint(x: inset.maxX, y: inset.minY))
                    x.addLine(to: CGPoint(x: inset.minX, y: inset.maxY))
                    x.lineWidth = 3
                    x.lineCapStyle = .round
                    x.stroke()
                } else {
                    UIColor.white.setFill()
                    UIBezierPath(ovalIn: eyeRect).fill()
                    UIColor(hex: 0x1D2230).setFill()
                    let pupil = CGRect(x: eyeRect.midX - eyeRect.width * 0.28 + (i == 0 ? 1 : -1), y: eyeRect.midY - eyeRect.height * 0.25, width: eyeRect.width * 0.56, height: eyeRect.height * 0.6)
                    UIBezierPath(ovalIn: pupil).fill()
                    UIColor.white.setFill()
                    UIBezierPath(ovalIn: CGRect(x: pupil.minX + pupil.width * 0.15, y: pupil.minY + pupil.height * 0.12, width: pupil.width * 0.38, height: pupil.width * 0.38)).fill()
                }
            }

            // Ağız
            let mouthY = bodyRect.minY + bodyRect.height * 0.62
            if dizzy {
                let wobble = UIBezierPath()
                wobble.move(to: CGPoint(x: bodyRect.midX - 9, y: mouthY + 4))
                wobble.addCurve(to: CGPoint(x: bodyRect.midX + 9, y: mouthY + 4),
                                controlPoint1: CGPoint(x: bodyRect.midX - 3, y: mouthY - 3),
                                controlPoint2: CGPoint(x: bodyRect.midX + 3, y: mouthY + 11))
                UIColor(hex: 0x1D2230).setStroke()
                wobble.lineWidth = 2.5
                wobble.lineCapStyle = .round
                wobble.stroke()
            } else {
                let mouth = UIBezierPath()
                mouth.move(to: CGPoint(x: bodyRect.midX - 11, y: mouthY))
                mouth.addQuadCurve(to: CGPoint(x: bodyRect.midX + 11, y: mouthY), controlPoint: CGPoint(x: bodyRect.midX, y: mouthY + 16))
                mouth.close()
                UIColor(hex: 0x5A1F2B).setFill()
                mouth.fill()
                ctx.saveGState()
                mouth.addClip()
                UIColor(hex: 0xFF6B86).setFill()
                UIBezierPath(ovalIn: CGRect(x: bodyRect.midX - 7, y: mouthY + 5, width: 14, height: 10)).fill()
                ctx.restoreGState()
            }
        }
    }

    private static func blobPath(in r: CGRect) -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: r.minX + r.width * 0.12, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.5),
                   controlPoint1: CGPoint(x: r.minX - r.width * 0.02, y: r.maxY - r.height * 0.05),
                   controlPoint2: CGPoint(x: r.minX - r.width * 0.02, y: r.minY + r.height * 0.72))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   controlPoint1: CGPoint(x: r.minX + r.width * 0.02, y: r.minY + r.height * 0.18),
                   controlPoint2: CGPoint(x: r.minX + r.width * 0.25, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.5),
                   controlPoint1: CGPoint(x: r.maxX - r.width * 0.25, y: r.minY),
                   controlPoint2: CGPoint(x: r.maxX - r.width * 0.02, y: r.minY + r.height * 0.18))
        p.addCurve(to: CGPoint(x: r.maxX - r.width * 0.12, y: r.maxY),
                   controlPoint1: CGPoint(x: r.maxX + r.width * 0.02, y: r.minY + r.height * 0.72),
                   controlPoint2: CGPoint(x: r.maxX + r.width * 0.02, y: r.maxY - r.height * 0.05))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.12, y: r.maxY), controlPoint: CGPoint(x: r.midX, y: r.maxY + r.height * 0.04))
        p.close()
        return p
    }

    private static func drawFeature(_ s: CreatureStyle, ctx: CGContext, bodyRect r: CGRect) {
        let dark = UIColor(hex: s.dark)
        switch s.feature {
        case .horn:
            let horn = UIBezierPath()
            horn.move(to: CGPoint(x: r.midX - 8, y: r.minY + 6))
            horn.addQuadCurve(to: CGPoint(x: r.midX + 2, y: r.minY - 16), controlPoint: CGPoint(x: r.midX - 6, y: r.minY - 8))
            horn.addQuadCurve(to: CGPoint(x: r.midX + 8, y: r.minY + 6), controlPoint: CGPoint(x: r.midX + 6, y: r.minY - 4))
            horn.close()
            UIColor(hex: s.base).setFill()
            horn.fill()
            dark.setStroke()
            horn.lineWidth = 2.5
            horn.stroke()
        case .antennae:
            for side in [-1.0, 1.0] {
                let stem = UIBezierPath()
                let start = CGPoint(x: r.midX + CGFloat(side) * 9, y: r.minY + 4)
                let end = CGPoint(x: r.midX + CGFloat(side) * 17, y: r.minY - 14)
                stem.move(to: start)
                stem.addQuadCurve(to: end, controlPoint: CGPoint(x: r.midX + CGFloat(side) * 8, y: r.minY - 8))
                dark.setStroke()
                stem.lineWidth = 3
                stem.lineCapStyle = .round
                stem.stroke()
                let ball = UIBezierPath(ovalIn: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10))
                UIColor(hex: s.light).setFill()
                ball.fill()
                ball.lineWidth = 2
                ball.stroke()
            }
        case .ears:
            for side in [-1.0, 1.0] {
                let ear = UIBezierPath(ovalIn: CGRect(x: r.midX + CGFloat(side) * r.width * 0.3 - 10, y: r.minY - 6, width: 20, height: 20))
                UIColor(hex: s.base).setFill()
                ear.fill()
                dark.setStroke()
                ear.lineWidth = 2.5
                ear.stroke()
                UIColor(hex: s.light).setFill()
                UIBezierPath(ovalIn: CGRect(x: r.midX + CGFloat(side) * r.width * 0.3 - 5, y: r.minY - 1, width: 10, height: 10)).fill()
            }
        case .sprout:
            let stem = UIBezierPath()
            stem.move(to: CGPoint(x: r.midX, y: r.minY + 3))
            stem.addLine(to: CGPoint(x: r.midX, y: r.minY - 10))
            dark.setStroke()
            stem.lineWidth = 3
            stem.stroke()
            for side in [-1.0, 1.0] {
                ctx.saveGState()
                ctx.translateBy(x: r.midX, y: r.minY - 10)
                ctx.rotate(by: CGFloat(side) * 0.7)
                let leaf = UIBezierPath(ovalIn: CGRect(x: -5, y: -16, width: 10, height: 16))
                UIColor(hex: 0x7EDB6C).setFill()
                leaf.fill()
                dark.setStroke()
                leaf.lineWidth = 2
                leaf.stroke()
                ctx.restoreGState()
            }
        }
    }

    // MARK: Mermi (kirpi)

    static var hedgehog: UIImage {
        cached("hedgehog", size: CGSize(width: 80, height: 80)) { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width * 0.44

            // Dikenli sırt
            let spikes = UIBezierPath()
            let count = 26
            for i in 0...count {
                let a = CGFloat(i) / CGFloat(count) * .pi * 2
                let rr = i.isMultiple(of: 2) ? r : r * 0.8
                let p = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                i == 0 ? spikes.move(to: p) : spikes.addLine(to: p)
            }
            spikes.close()
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 3, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            UIColor(hex: 0x7A4B2A).setFill()
            spikes.fill()
            ctx.restoreGState()
            ctx.saveGState()
            spikes.addClip()
            let colors = [UIColor(hex: 0xB97A45).cgColor, UIColor(hex: 0x7A4B2A).cgColor, UIColor(hex: 0x4E2E18).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.35), startRadius: 1, endCenter: c, endRadius: r, options: .drawsAfterEndLocation)
            }
            // Diken çizgileri
            UIColor(hex: 0x3B2211).withAlphaComponent(0.5).setStroke()
            for i in 0..<18 {
                let a = CGFloat(i) / 18 * .pi * 2
                let l = UIBezierPath()
                l.move(to: CGPoint(x: c.x + cos(a) * r * 0.45, y: c.y + sin(a) * r * 0.45))
                l.addLine(to: CGPoint(x: c.x + cos(a + 0.12) * r * 0.85, y: c.y + sin(a + 0.12) * r * 0.85))
                l.lineWidth = 1.5
                l.stroke()
            }
            ctx.restoreGState()
            UIColor(hex: 0x3B2211).setStroke()
            spikes.lineWidth = 2
            spikes.stroke()

            // Yüz (sağa bakar)
            let face = UIBezierPath(ovalIn: CGRect(x: c.x - r * 0.05, y: c.y - r * 0.45, width: r * 1.05, height: r * 0.95))
            UIColor(hex: 0xF5D7A8).setFill()
            face.fill()
            UIColor(hex: 0x9C6A3A).setStroke()
            face.lineWidth = 2
            face.stroke()
            // Burun
            UIColor(hex: 0x2A1A10).setFill()
            UIBezierPath(ovalIn: CGRect(x: c.x + r * 0.86, y: c.y - r * 0.08, width: r * 0.26, height: r * 0.22)).fill()
            // Gözlük
            let goggle = CGRect(x: c.x + r * 0.18, y: c.y - r * 0.36, width: r * 0.42, height: r * 0.4)
            UIColor(hex: 0x3A3F4B).setStroke()
            let strap = UIBezierPath()
            strap.move(to: CGPoint(x: c.x - r * 0.4, y: c.y - r * 0.3))
            strap.addLine(to: CGPoint(x: goggle.minX, y: goggle.midY))
            strap.lineWidth = 4
            strap.stroke()
            UIColor(hex: 0xBDE7FF).setFill()
            let lens = UIBezierPath(ovalIn: goggle)
            lens.fill()
            lens.lineWidth = 3
            lens.stroke()
            UIColor(hex: 0x1D2230).setFill()
            UIBezierPath(ovalIn: CGRect(x: goggle.midX - 3, y: goggle.midY - 4, width: 8, height: 9)).fill()
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: goggle.midX - 1, y: goggle.midY - 3, width: 3, height: 3)).fill()
            // Gülümseme
            let smile = UIBezierPath()
            smile.move(to: CGPoint(x: c.x + r * 0.5, y: c.y + r * 0.22))
            smile.addQuadCurve(to: CGPoint(x: c.x + r * 0.82, y: c.y + r * 0.18), controlPoint: CGPoint(x: c.x + r * 0.68, y: c.y + r * 0.36))
            UIColor(hex: 0x5A2E12).setStroke()
            smile.lineWidth = 2
            smile.lineCapStyle = .round
            smile.stroke()
        }
    }

    // MARK: Bloklar

    static func crate(_ side: CGFloat) -> UIImage {
        cached("crate-\(Int(side))", size: CGSize(width: side, height: side)) { ctx, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let outer = UIBezierPath(roundedRect: rect, cornerRadius: 3)
            woodFill(ctx, path: outer, rect: rect, base: 0xC8874A, light: 0xE0A867, dark: 0xA0652F, vertical: true)
            UIColor(hex: 0x6E421D).setStroke()
            outer.lineWidth = 2
            outer.stroke()

            let t = side * 0.14
            let inner = rect.insetBy(dx: t, dy: t)
            // Çerçeve iç gölgesi
            UIColor(hex: 0x8A5426).setStroke()
            let innerPath = UIBezierPath(rect: inner)
            innerPath.lineWidth = 1.5
            innerPath.stroke()
            // İç tahtalar
            UIColor(hex: 0x9A5F2C).withAlphaComponent(0.6).setStroke()
            for i in 1..<3 {
                let y = inner.minY + inner.height * CGFloat(i) / 3
                let l = UIBezierPath()
                l.move(to: CGPoint(x: inner.minX, y: y))
                l.addLine(to: CGPoint(x: inner.maxX, y: y))
                l.lineWidth = 1
                l.stroke()
            }
            // Çapraz destek
            let brace = UIBezierPath()
            brace.move(to: CGPoint(x: inner.minX + 2, y: inner.maxY - 4))
            brace.addLine(to: CGPoint(x: inner.minX + 6, y: inner.maxY))
            brace.addLine(to: CGPoint(x: inner.maxX - 2, y: inner.minY + 4))
            brace.addLine(to: CGPoint(x: inner.maxX - 6, y: inner.minY))
            brace.close()
            UIColor(hex: 0xD99A5B).setFill()
            brace.fill()
            UIColor(hex: 0x7A4A22).setStroke()
            brace.lineWidth = 1.5
            brace.stroke()
            // Çiviler
            UIColor(hex: 0x4A3420).setFill()
            for p in [CGPoint(x: rect.minX + t / 2, y: rect.minY + t / 2), CGPoint(x: rect.maxX - t / 2, y: rect.minY + t / 2),
                      CGPoint(x: rect.minX + t / 2, y: rect.maxY - t / 2), CGPoint(x: rect.maxX - t / 2, y: rect.maxY - t / 2)] {
                UIBezierPath(ovalIn: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2)).fill()
            }
        }
    }

    static func stone(_ size: CGSize) -> UIImage {
        cached("stone-\(Int(size.width))x\(Int(size.height))", size: size) { ctx, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 4)
            ctx.saveGState()
            path.addClip()
            let colors = [UIColor(hex: 0xB9C1CA).cgColor, UIColor(hex: 0x8E98A3).cgColor, UIColor(hex: 0x6C7682).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
            }
            // Doku lekeleri
            var rng = SeededGenerator(seed: UInt64(size.width * 31 + size.height))
            for _ in 0..<10 {
                let x = CGFloat.random(in: rect.minX...rect.maxX, using: &rng)
                let y = CGFloat.random(in: rect.minY...rect.maxY, using: &rng)
                let d = CGFloat.random(in: 2...5, using: &rng)
                UIColor(hex: 0x5D6670).withAlphaComponent(0.35).setFill()
                UIBezierPath(ovalIn: CGRect(x: x, y: y, width: d, height: d * 0.8)).fill()
            }
            // Çatlak
            let crack = UIBezierPath()
            crack.move(to: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY))
            crack.addLine(to: CGPoint(x: rect.minX + rect.width * 0.32, y: rect.minY + rect.height * 0.3))
            crack.addLine(to: CGPoint(x: rect.minX + rect.width * 0.26, y: rect.minY + rect.height * 0.5))
            UIColor(hex: 0x4E5660).setStroke()
            crack.lineWidth = 1.2
            crack.stroke()
            // Kabartma
            UIColor.white.withAlphaComponent(0.35).setStroke()
            let hl = UIBezierPath()
            hl.move(to: CGPoint(x: rect.minX + 3, y: rect.maxY - 3))
            hl.addLine(to: CGPoint(x: rect.minX + 3, y: rect.minY + 3))
            hl.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 3))
            hl.lineWidth = 2
            hl.stroke()
            ctx.restoreGState()
            UIColor(hex: 0x4A525C).setStroke()
            path.lineWidth = 2
            path.stroke()
        }
    }

    static func plank(_ size: CGSize) -> UIImage {
        cached("plank-\(Int(size.width))x\(Int(size.height))", size: size) { ctx, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 2.5)
            woodFill(ctx, path: path, rect: rect, base: 0xB97A43, light: 0xD69A5E, dark: 0x8F5726, vertical: false)
            UIColor(hex: 0x7A4A22).withAlphaComponent(0.55).setStroke()
            let grain = UIBezierPath()
            grain.move(to: CGPoint(x: rect.minX + 6, y: rect.midY))
            grain.addCurve(to: CGPoint(x: rect.maxX - 6, y: rect.midY - 1),
                           controlPoint1: CGPoint(x: rect.width * 0.35, y: rect.midY - 3),
                           controlPoint2: CGPoint(x: rect.width * 0.65, y: rect.midY + 3))
            grain.lineWidth = 1
            grain.stroke()
            UIColor(hex: 0x6E421D).setStroke()
            path.lineWidth = 2
            path.stroke()
        }
    }

    private static func woodFill(_ ctx: CGContext, path: UIBezierPath, rect: CGRect, base: UInt32, light: UInt32, dark: UInt32, vertical: Bool) {
        ctx.saveGState()
        path.addClip()
        let colors = [UIColor(hex: light).cgColor, UIColor(hex: base).cgColor, UIColor(hex: dark).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.minY), end: vertical ? CGPoint(x: rect.minX, y: rect.maxY) : CGPoint(x: rect.minX, y: rect.maxY), options: [])
        }
        ctx.restoreGState()
    }

    // MARK: Sapan

    /// Y biçimli dal; tepe noktaları `slingshotTips` ile verilir (görüntü koordinatları, üst sol köken).
    static let slingshotSize = CGSize(width: 84, height: 150)
    static let slingshotTips: (left: CGPoint, right: CGPoint) = (CGPoint(x: 13, y: 16), CGPoint(x: 71, y: 16))

    static var slingshot: UIImage {
        cached("slingshot", size: slingshotSize) { ctx, size in
            let w = size.width
            let h = size.height
            let shape = UIBezierPath()
            // Gövde
            shape.move(to: CGPoint(x: w * 0.4, y: h))
            shape.addLine(to: CGPoint(x: w * 0.42, y: h * 0.5))
            // Sol kol
            shape.addCurve(to: CGPoint(x: 6, y: 18), controlPoint1: CGPoint(x: w * 0.32, y: h * 0.38), controlPoint2: CGPoint(x: 6, y: h * 0.3))
            shape.addQuadCurve(to: CGPoint(x: 21, y: 16), controlPoint: CGPoint(x: 13, y: 6))
            shape.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.44), controlPoint1: CGPoint(x: 22, y: h * 0.28), controlPoint2: CGPoint(x: w * 0.38, y: h * 0.38))
            // Sağ kol
            shape.addCurve(to: CGPoint(x: 63, y: 16), controlPoint1: CGPoint(x: w * 0.62, y: h * 0.38), controlPoint2: CGPoint(x: 62, y: h * 0.28))
            shape.addQuadCurve(to: CGPoint(x: 78, y: 18), controlPoint: CGPoint(x: 71, y: 6))
            shape.addCurve(to: CGPoint(x: w * 0.58, y: h * 0.5), controlPoint1: CGPoint(x: 78, y: h * 0.3), controlPoint2: CGPoint(x: w * 0.68, y: h * 0.38))
            shape.addLine(to: CGPoint(x: w * 0.6, y: h))
            shape.close()

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 2, height: 2), blur: 3, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            UIColor(hex: 0x8B5A2B).setFill()
            shape.fill()
            ctx.restoreGState()
            ctx.saveGState()
            shape.addClip()
            let colors = [UIColor(hex: 0xB07A45).cgColor, UIColor(hex: 0x8B5A2B).cgColor, UIColor(hex: 0x5E3A19).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: w, y: 0), options: [])
            }
            // Kabuk çizgileri
            UIColor(hex: 0x4A2C12).withAlphaComponent(0.5).setStroke()
            for y in stride(from: h * 0.55, to: h - 6, by: 14) {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: w * 0.44, y: y))
                l.addQuadCurve(to: CGPoint(x: w * 0.55, y: y + 4), controlPoint: CGPoint(x: w * 0.5, y: y - 2))
                l.lineWidth = 1.2
                l.stroke()
            }
            ctx.restoreGState()
            UIColor(hex: 0x4A2C12).setStroke()
            shape.lineWidth = 2
            shape.stroke()

            // Lastik sargıları
            for tip in [slingshotTips.left, slingshotTips.right] {
                let wrap = UIBezierPath(roundedRect: CGRect(x: tip.x - 8, y: tip.y + 4, width: 16, height: 9), cornerRadius: 3)
                UIColor(hex: 0x4A2512).setFill()
                wrap.fill()
            }
        }
    }

    // MARK: Arka plan parçaları

    static func cloud(_ variant: Int) -> UIImage {
        cached("cloud-\(variant)", size: CGSize(width: 160, height: 70)) { ctx, size in
            let puffs: [CGRect] = variant.isMultiple(of: 2)
                ? [CGRect(x: 10, y: 30, width: 50, height: 36), CGRect(x: 36, y: 10, width: 60, height: 54), CGRect(x: 80, y: 18, width: 52, height: 46), CGRect(x: 110, y: 34, width: 44, height: 32)]
                : [CGRect(x: 14, y: 26, width: 56, height: 40), CGRect(x: 52, y: 6, width: 64, height: 60), CGRect(x: 100, y: 28, width: 50, height: 38)]
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 6, color: UIColor(hex: 0x8DB7D8).withAlphaComponent(0.5).cgColor)
            UIColor.white.setFill()
            for p in puffs { UIBezierPath(ovalIn: p).fill() }
            UIBezierPath(roundedRect: CGRect(x: 20, y: 44, width: 125, height: 22), cornerRadius: 11).fill()
            ctx.restoreGState()
        }
    }

    static var sparkDot: UIImage {
        cached("spark", size: CGSize(width: 16, height: 16)) { _, size in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).fill()
        }
    }

    /// Gökyüzü, tepeler, ağaçlar, çimen ve toprak. `groundY`: üstten ölçülmüş zemin çizgisi.
    static func background(size: CGSize, groundFromTop groundY: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let ctx = context.cgContext
            let w = size.width
            let h = size.height
            let space = CGColorSpaceCreateDeviceRGB()

            // Gökyüzü
            let sky = [UIColor(hex: 0x6FB8EE).cgColor, UIColor(hex: 0xA9D8F7).cgColor, UIColor(hex: 0xE4F4FC).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: sky, locations: [0, 0.55, 1]) {
                ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: groundY - 40), options: [.drawsAfterEndLocation])
            }
            // Güneş ışıltısı
            let sun = [UIColor(hex: 0xFFFBE6).withAlphaComponent(0.95).cgColor, UIColor(hex: 0xFFF4C4).withAlphaComponent(0.35).cgColor, UIColor(hex: 0xFFF4C4).withAlphaComponent(0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: sun, locations: [0, 0.25, 1]) {
                let c = CGPoint(x: w * 0.72, y: groundY * 0.42)
                ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: w * 0.55, options: [])
            }

            // Uzak tepeler
            func hills(base: CGFloat, amp: CGFloat, waves: CGFloat, phase: CGFloat, top: UInt32, bottom: UInt32) {
                let p = UIBezierPath()
                p.move(to: CGPoint(x: 0, y: h))
                var x: CGFloat = 0
                while x <= w + 4 {
                    let y = base - amp * (0.6 * sin(x / w * .pi * waves + phase) + 0.4 * sin(x / w * .pi * waves * 2.3 + phase * 1.7))
                    p.addLine(to: CGPoint(x: x, y: y))
                    x += 4
                }
                p.addLine(to: CGPoint(x: w, y: h))
                p.close()
                ctx.saveGState()
                p.addClip()
                let colors = [UIColor(hex: top).cgColor, UIColor(hex: bottom).cgColor] as CFArray
                if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: base - amp), end: CGPoint(x: 0, y: groundY), options: [.drawsAfterEndLocation])
                }
                ctx.restoreGState()
            }
            hills(base: groundY - 150, amp: 34, waves: 2.2, phase: 0.6, top: 0xBFE3A6, bottom: 0x9ED088)
            // Ağaçlar (uzak tepede)
            var rng = SeededGenerator(seed: UInt64(w.rounded()))
            func tree(x: CGFloat, baseY: CGFloat, scale: CGFloat) {
                let trunk = UIBezierPath(roundedRect: CGRect(x: x - 5 * scale, y: baseY - 34 * scale, width: 10 * scale, height: 36 * scale), cornerRadius: 3)
                UIColor(hex: 0x8A5A2E).setFill()
                trunk.fill()
                let crowns: [(CGFloat, CGFloat, CGFloat)] = [(-14, -50, 22), (12, -52, 22), (0, -70, 26), (-4, -44, 20)]
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 3, color: UIColor(hex: 0x2F6E2A).withAlphaComponent(0.4).cgColor)
                UIColor(hex: 0x5DAE4B).setFill()
                for (dx, dy, r) in crowns {
                    UIBezierPath(ovalIn: CGRect(x: x + dx * scale - r * scale, y: baseY + dy * scale - r * scale, width: r * 2 * scale, height: r * 2 * scale)).fill()
                }
                ctx.restoreGState()
                UIColor(hex: 0x86CF6B).withAlphaComponent(0.8).setFill()
                UIBezierPath(ovalIn: CGRect(x: x - 14 * scale, y: baseY - 88 * scale, width: 20 * scale, height: 16 * scale)).fill()
            }
            hills(base: groundY - 80, amp: 26, waves: 1.6, phase: 2.1, top: 0xA4D987, bottom: 0x86C66A)
            for fx in [0.08, 0.34, 0.9] {
                tree(x: w * CGFloat(fx) + CGFloat.random(in: -10...10, using: &rng), baseY: groundY - 70, scale: 0.75)
            }
            tree(x: w * 0.62, baseY: groundY - 56, scale: 0.55)

            // Çimen alanı
            let field = UIBezierPath()
            field.move(to: CGPoint(x: 0, y: groundY - 34))
            field.addCurve(to: CGPoint(x: w, y: groundY - 28), controlPoint1: CGPoint(x: w * 0.35, y: groundY - 48), controlPoint2: CGPoint(x: w * 0.7, y: groundY - 20))
            field.addLine(to: CGPoint(x: w, y: groundY))
            field.addLine(to: CGPoint(x: 0, y: groundY))
            field.close()
            ctx.saveGState()
            field.addClip()
            let fieldColors = [UIColor(hex: 0x8FD064).cgColor, UIColor(hex: 0x6CBB45).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: fieldColors, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: groundY - 48), end: CGPoint(x: 0, y: groundY), options: [])
            }
            ctx.restoreGState()
            // Çiçekler
            let flowerColors: [UInt32] = [0xFFFFFF, 0xFF7A7A, 0xFFD45C, 0xFFFFFF]
            for i in 0..<Int(w / 22) {
                let x = CGFloat.random(in: 0...w, using: &rng)
                let y = groundY - CGFloat.random(in: 6...24, using: &rng)
                let color = UIColor(hex: flowerColors[i % flowerColors.count])
                color.setFill()
                for k in 0..<5 {
                    let a = CGFloat(k) / 5 * .pi * 2
                    UIBezierPath(ovalIn: CGRect(x: x + cos(a) * 2.4 - 1.8, y: y + sin(a) * 2.4 - 1.8, width: 3.6, height: 3.6)).fill()
                }
                UIColor(hex: 0xF2B23A).setFill()
                UIBezierPath(ovalIn: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8)).fill()
            }
            // Çimen yaprakları
            UIColor(hex: 0x4E9F35).setStroke()
            for _ in 0..<Int(w / 6) {
                let x = CGFloat.random(in: 0...w, using: &rng)
                let y = groundY - CGFloat.random(in: 0...20, using: &rng)
                let blade = UIBezierPath()
                blade.move(to: CGPoint(x: x, y: y))
                blade.addQuadCurve(to: CGPoint(x: x + CGFloat.random(in: -3...3, using: &rng), y: y - 7), controlPoint: CGPoint(x: x - 1, y: y - 4))
                blade.lineWidth = 1.2
                blade.stroke()
            }

            // Zemin: çimen şeridi + toprak
            let lip = UIBezierPath(rect: CGRect(x: 0, y: groundY - 2, width: w, height: 12))
            UIColor(hex: 0x5AA23B).setFill()
            lip.fill()
            let dirtRect = CGRect(x: 0, y: groundY + 10, width: w, height: h - groundY - 10)
            let dirt = [UIColor(hex: 0xB8834F).cgColor, UIColor(hex: 0x9A6A3C).cgColor, UIColor(hex: 0x7E5430).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: dirt, locations: [0, 0.5, 1]) {
                ctx.saveGState()
                ctx.clip(to: dirtRect)
                ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: dirtRect.minY), end: CGPoint(x: 0, y: h), options: [])
                ctx.restoreGState()
            }
            // Çimen saçakları toprağın üstünde
            UIColor(hex: 0x5AA23B).setFill()
            var x: CGFloat = 0
            while x < w {
                let tuft = UIBezierPath()
                tuft.move(to: CGPoint(x: x, y: groundY + 9))
                tuft.addQuadCurve(to: CGPoint(x: x + 10, y: groundY + 9), controlPoint: CGPoint(x: x + 5, y: groundY + 16))
                tuft.fill()
                x += 10
            }
            // Toprak katmanları ve çakıllar
            UIColor(hex: 0x6E4826).withAlphaComponent(0.35).setStroke()
            for row in stride(from: groundY + 30, to: h, by: 22) {
                let l = UIBezierPath()
                l.move(to: CGPoint(x: 0, y: row))
                var lx: CGFloat = 0
                while lx <= w {
                    l.addLine(to: CGPoint(x: lx, y: row + sin(lx / 30 + row) * 2))
                    lx += 10
                }
                l.lineWidth = 1.5
                l.stroke()
            }
            for _ in 0..<Int(w / 10) {
                let px = CGFloat.random(in: 0...w, using: &rng)
                let py = CGFloat.random(in: (groundY + 18)...max(groundY + 20, h - 4), using: &rng)
                let d = CGFloat.random(in: 2...5, using: &rng)
                UIColor(hex: Bool.random(using: &rng) ? 0xD3A574 : 0x6A4524).withAlphaComponent(0.7).setFill()
                UIBezierPath(ovalIn: CGRect(x: px, y: py, width: d * 1.3, height: d)).fill()
            }
        }
    }
}
