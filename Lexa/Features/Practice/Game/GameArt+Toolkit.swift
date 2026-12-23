import UIKit

/// Oyun çizimlerinin ortak araçları: geçişli ve konturlu şekiller, ışık lekeleri, yumuşak eğriler, gözler.
extension GameArt {
    /// Önbelleğe girmeyen tam ekran çizim (arka planlar ekran boyutuna göre bir kez çizilir).
    static func canvas(_ size: CGSize, draw: (CGContext, CGFloat, CGFloat) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { draw($0.cgContext, size.width, size.height) }
    }

    /// Çizgi film nesnesi: yukarıdan aşağı geçişli dolgu, isteğe bağlı kontur ve yumuşak gölge.
    static func paint(_ ctx: CGContext, _ path: UIBezierPath, _ colors: [UInt32], horizontal: Bool = false,
                      stroke: UInt32? = nil, width: CGFloat = 2.5, shadow: CGFloat = 0) {
        let box = path.bounds
        if shadow > 0 {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: shadow), blur: shadow * 1.5, color: UIColor.black.withAlphaComponent(0.28).cgColor)
            UIColor(hex: colors[0]).setFill()
            path.fill()
            ctx.restoreGState()
        }
        if colors.count == 1 {
            UIColor(hex: colors[0]).setFill()
            path.fill()
        } else {
            inside(ctx, path) {
                gradient(ctx, colors, from: CGPoint(x: box.minX, y: box.minY),
                         to: horizontal ? CGPoint(x: box.maxX, y: box.minY) : CGPoint(x: box.minX, y: box.maxY))
            }
        }
        if let stroke { outline(path, stroke, width) }
    }

    static func outline(_ path: UIBezierPath, _ color: UInt32, _ width: CGFloat = 2.5, alpha: CGFloat = 1) {
        UIColor(hex: color).withAlphaComponent(alpha).setStroke()
        path.lineWidth = width
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        path.stroke()
    }

    static func fill(_ path: UIBezierPath, _ color: UInt32, alpha: CGFloat = 1) {
        UIColor(hex: color).withAlphaComponent(alpha).setFill()
        path.fill()
    }

    /// `draw` yalnız şeklin içini boyar (desen, parlama, gölge).
    static func inside(_ ctx: CGContext, _ path: UIBezierPath, draw: () -> Void) {
        ctx.saveGState()
        path.addClip()
        draw()
        ctx.restoreGState()
    }

    /// Kökeni taşıyıp döndürerek çizer.
    static func place(_ ctx: CGContext, at p: CGPoint, rotation: CGFloat = 0, scale: CGFloat = 1, flip: Bool = false, draw: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: rotation)
        ctx.scaleBy(x: flip ? -scale : scale, y: scale)
        draw()
        ctx.restoreGState()
    }

    /// Kenarlara doğru sönen ışık (ya da gölge) lekesi.
    static func glow(_ ctx: CGContext, at c: CGPoint, radius: CGFloat, color: UInt32, alpha: CGFloat = 1, core: CGFloat = 0) {
        let base = UIColor(hex: color)
        let colors = [base.withAlphaComponent(alpha).cgColor, base.withAlphaComponent(alpha * 0.45).cgColor, base.withAlphaComponent(0).cgColor] as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [core, core + (1 - core) * 0.4, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
    }

    static func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat? = nil) -> UIBezierPath {
        let ry = ry ?? rx
        return UIBezierPath(ovalIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }

    static func line(_ points: [CGPoint]) -> UIBezierPath {
        let p = UIBezierPath()
        for (i, point) in points.enumerated() { i == 0 ? p.move(to: point) : p.addLine(to: point) }
        return p
    }

    /// Noktalardan geçen yumuşak eğri (Catmull–Rom).
    static func smooth(_ points: [CGPoint], closed: Bool = true) -> UIBezierPath {
        let p = UIBezierPath()
        let n = points.count
        guard n > 2 else { return line(points) }
        func at(_ i: Int) -> CGPoint { closed ? points[(i + n) % n] : points[min(max(i, 0), n - 1)] }
        p.move(to: points[0])
        for i in 0..<(closed ? n : n - 1) {
            let a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2)
            p.addCurve(to: c, controlPoint1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6),
                       controlPoint2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        if closed { p.close() }
        return p
    }

    /// Düzensiz yuvarlak: kaya, göktaşı, çalı. `depth`: girinti oranı.
    static func lumpy(in r: CGRect, bumps: Int, depth: CGFloat, rng: inout SeededGenerator) -> UIBezierPath {
        smooth((0..<bumps).map { i in
            let a = CGFloat(i) / CGFloat(bumps) * .pi * 2
            let k = 1 - CGFloat.random(in: 0...depth, using: &rng)
            return CGPoint(x: r.midX + cos(a) * r.width / 2 * k, y: r.midY + sin(a) * r.height / 2 * k)
        })
    }

    /// Dalga dalga üst kenarı olan zemin (tepe, su yüzeyi, kum). Alt kenar `bottom` çizgisinde düzdür.
    static func ridge(width: CGFloat, base: CGFloat, amp: CGFloat, waves: CGFloat, phase: CGFloat, bottom: CGFloat) -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0, y: bottom))
        for x in stride(from: CGFloat(0), through: width + 4, by: 4) {
            let t = x / width * .pi * waves
            p.addLine(to: CGPoint(x: x, y: base - amp * (0.65 * sin(t + phase) + 0.35 * sin(t * 2.3 + phase * 1.7))))
        }
        p.addLine(to: CGPoint(x: width + 4, y: bottom))
        p.close()
        return p
    }

    /// Parlak çizgi film gözü; `look` bakış yönüdür (−1…1).
    static func eye(at c: CGPoint, radius r: CGFloat, look: CGPoint = .zero, white: UInt32 = 0xFFFFFF, ring: UInt32? = nil) {
        let ball = ellipse(c.x, c.y, r, r * 1.08)
        fill(ball, white)
        if let ring { outline(ball, ring, max(1.2, r * 0.18)) }
        let p = CGPoint(x: c.x + look.x * r * 0.34, y: c.y + look.y * r * 0.34)
        fill(ellipse(p.x, p.y, r * 0.6, r * 0.66), 0x1D2230)
        fill(ellipse(p.x - r * 0.2, p.y - r * 0.24, r * 0.22), 0xFFFFFF)
        fill(ellipse(p.x + r * 0.2, p.y + r * 0.22, r * 0.1), 0xFFFFFF, alpha: 0.8)
    }

    /// Yana doğru esneyen gülümseme.
    static func smile(at c: CGPoint, width w: CGFloat, depth: CGFloat, color: UInt32 = 0x1D2230, lineWidth: CGFloat = 2.2) {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: c.x - w / 2, y: c.y))
        p.addQuadCurve(to: CGPoint(x: c.x + w / 2, y: c.y), controlPoint: CGPoint(x: c.x, y: c.y + depth))
        outline(p, color, lineWidth)
    }

    /// Yumuşak ışık noktası: parıltı, ateş böceği, kabarcık ışığı için eklemeli karışımda kullanılır.
    static var softDot: UIImage {
        cached("soft-dot", size: CGSize(width: 64, height: 64), scale: 2) { ctx, size in
            glow(ctx, at: CGPoint(x: 32, y: 32), radius: 32, color: 0xFFFFFF)
        }
    }

    /// Dört köşeli yıldız parıltısı.
    static var sparkle: UIImage {
        cached("sparkle", size: CGSize(width: 48, height: 48)) { ctx, _ in
            glow(ctx, at: CGPoint(x: 24, y: 24), radius: 22, color: 0xFFFFFF, alpha: 0.5)
            let p = UIBezierPath()
            let tips = [CGPoint(x: 24, y: 1), CGPoint(x: 47, y: 24), CGPoint(x: 24, y: 47), CGPoint(x: 1, y: 24)]
            p.move(to: tips[0])
            for i in 1...4 { p.addQuadCurve(to: tips[i % 4], controlPoint: CGPoint(x: 24, y: 24)) }
            fill(p, 0xFFFFFF)
        }
    }

    /// Beyaz halka: su dalgası, patlama ve kalkan efektlerinde renklendirilir.
    static var shockRing: UIImage {
        cached("shock-ring", size: CGSize(width: 128, height: 128), scale: 2) { ctx, _ in
            let colors = [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.withAlphaComponent(0.15).cgColor,
                          UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.55, 0.8, 0.92, 1]) else { return }
            let c = CGPoint(x: 64, y: 64)
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: 64, options: [])
        }
    }
}
