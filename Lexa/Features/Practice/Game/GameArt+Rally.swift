import UIKit

/// Kelime Rallisi çizimleri: gün batımı, yol, araba, kapılar ve yol kenarı.
extension GameArt {
    /// Şerit renkleri: kapı ile üstteki cevap tabelası aynı renktedir.
    static let laneColors: [UInt32] = [0x3B8BEB, 0xF5A623, 0xE4558F]

    /// Ufka uzanan yol. `v_tex_coord.y` 0 altta, 1 ufuktadır; derinlik z = 1 / (1 − y).
    /// `u_dist` yol alındıkça artar, `u_bend` virajın ufuktaki kaymasıdır (nokta).
    static let roadShader = """
    void main() {
        float d = max(1.0 - v_tex_coord.y, 0.004);
        float z = 1.0 / d;
        float bend = u_bend * (1.0 - d) * (1.0 - d);
        float px = (v_tex_coord.x - 0.5) * u_area.x - bend;
        float x = px * z / u_half;
        float aa = 1.6 * z / u_half;
        float ax = abs(x);
        float detail = smoothstep(0.03, 0.2, d);
        float wave = fract(z * 0.9 + u_dist * 0.9);
        float soft = clamp(0.03 * z, 0.01, 0.4);
        float band = mix(0.5, smoothstep(0.5 - soft, 0.5 + soft, abs(wave - 0.5) * 2.0), detail);

        vec3 grass = mix(vec3(0.12, 0.45, 0.46), vec3(0.16, 0.53, 0.50), band);
        vec3 sand = mix(vec3(0.93, 0.68, 0.52), vec3(0.98, 0.76, 0.58), band);
        vec3 curb = mix(vec3(0.96, 0.33, 0.38), vec3(1.0, 0.97, 0.93), band);
        vec3 asphalt = mix(vec3(0.33, 0.29, 0.43), vec3(0.36, 0.32, 0.47), band);
        asphalt += 0.05 * (1.0 - smoothstep(0.0, 1.0, ax));

        vec3 color = mix(sand, grass, smoothstep(1.32 - aa, 1.36 + aa, ax));
        color = mix(curb, color, smoothstep(1.09 - aa, 1.09 + aa, ax));
        color = mix(asphalt, color, smoothstep(1.0 - aa, 1.0 + aa, ax));
        float dash = (1.0 - smoothstep(0.016, 0.016 + aa, abs(ax - 0.3333))) * smoothstep(0.45, 0.55, band) * detail;
        float edge = (1.0 - smoothstep(0.014, 0.014 + aa, abs(ax - 0.93))) * detail;
        color = mix(color, vec3(1.0, 0.95, 0.86), max(dash, edge * 0.75));
        color = mix(vec3(0.99, 0.66, 0.50), color, smoothstep(0.0, 0.22, d));
        gl_FragColor = vec4(color, 1.0);
    }
    """

    /// Gün batımı gökyüzü ve dağlar. `horizon`: ufkun üstten mesafesi.
    static func sunsetBackground(size: CGSize, horizon: CGFloat) -> UIImage {
        canvas(size) { ctx, w, h in
            gradient(ctx, [0x2E2668, 0x6B3F98, 0xD0608F, 0xFF9A6E, 0xFFD58A], from: .zero, to: CGPoint(x: 0, y: horizon), locations: [0, 0.38, 0.68, 0.86, 1])
            var rng = SeededGenerator(seed: 11)
            for _ in 0..<40 {
                fill(ellipse(.random(in: 0...w, using: &rng), .random(in: 0...horizon * 0.45, using: &rng), .random(in: 0.5...1.4, using: &rng)), 0xFFFFFF, alpha: .random(in: 0.3...0.8, using: &rng))
            }
            let sun = CGPoint(x: w * 0.5, y: horizon - 34)
            glow(ctx, at: sun, radius: w * 0.62, color: 0xFFE9A8, alpha: 0.85)
            paint(ctx, ellipse(sun.x, sun.y, 58), [0xFFFBE0, 0xFFE07A, 0xFF9F62])
            for (y, t) in [(12, 3), (22, 4), (33, 5)] as [(CGFloat, CGFloat)] {
                inside(ctx, ellipse(sun.x, sun.y, 58)) { fill(UIBezierPath(rect: CGRect(x: 0, y: sun.y + y, width: w, height: t)), 0xF98A72, alpha: 0.8) }
            }
            // İnce bulut şeritleri
            for (x, y, rx, ry, a) in [(0.2, 0.7, 88, 7, 0.5), (0.34, 0.735, 60, 5, 0.4), (0.82, 0.62, 96, 8, 0.45), (0.7, 0.655, 56, 5, 0.35), (0.12, 0.5, 60, 5, 0.25)] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] {
                fill(ellipse(w * x, horizon * y, rx, ry), 0xFFC9B0, alpha: a)
            }
            let far = ridge(width: w, base: horizon - 38, amp: 26, waves: 5.2, phase: 0.4, bottom: horizon + 2)
            paint(ctx, far, [0xB46AA8, 0xE58A8E])
            let near = ridge(width: w, base: horizon - 15, amp: 13, waves: 7.4, phase: 2.2, bottom: horizon + 2)
            paint(ctx, near, [0x74509A, 0xA8628F])
            fill(UIBezierPath(rect: CGRect(x: 0, y: horizon, width: w, height: h - horizon)), 0x2B7F80)
        }
    }

    static let carSize = CGSize(width: 116, height: 96)

    /// Arkadan görünen üstü açık araba; direksiyonda kasklı yaratık.
    static var rallyCar: UIImage {
        cached("rally-car", size: carSize) { ctx, _ in
            fill(ellipse(58, 88, 52, 7), 0x120A26, alpha: 0.4)
            for x in [13, 83] as [CGFloat] {
                paint(ctx, UIBezierPath(roundedRect: CGRect(x: x, y: 58, width: 20, height: 31), cornerRadius: 6), [0x4A4A5E, 0x1B1B28], stroke: 0x0D0D16, width: 2.4)
                for i in 0..<3 { outline(line([CGPoint(x: x + 4, y: 67 + CGFloat(i) * 7), CGPoint(x: x + 16, y: 67 + CGFloat(i) * 7)]), 0x6A6A80, 1.6) }
            }
            // Sürücü
            for side in [-1, 1] as [CGFloat] { paint(ctx, ellipse(58 + side * 15, 16, 7), [0xFFC27A, 0xF08A2C], stroke: 0x7A3A0C, width: 2.2) }
            let head = UIBezierPath(roundedRect: CGRect(x: 38, y: 8, width: 40, height: 40), cornerRadius: 19)
            paint(ctx, head, [0x7FE0D0, 0x2AA08F], stroke: 0x0F4A44, width: 2.6)
            inside(ctx, head) {
                fill(UIBezierPath(rect: CGRect(x: 53, y: 4, width: 10, height: 48)), 0xFFFFFF, alpha: 0.92)
                fill(ellipse(48, 17, 4, 6), 0xFFFFFF, alpha: 0.6)
            }
            outline(head, 0x0F4A44, 2.6)
            // Ön cam çerçevesi
            let glass = line([CGPoint(x: 24, y: 45), CGPoint(x: 31, y: 24), CGPoint(x: 36, y: 24)])
            let glass2 = line([CGPoint(x: 92, y: 45), CGPoint(x: 85, y: 24), CGPoint(x: 80, y: 24)])
            for g in [glass, glass2] { outline(g, 0x2A2140, 5); outline(g, 0xD9E6FF, 2.4) }
            // Gövde
            let body = UIBezierPath()
            body.move(to: CGPoint(x: 18, y: 44))
            body.addQuadCurve(to: CGPoint(x: 98, y: 44), controlPoint: CGPoint(x: 58, y: 36))
            body.addCurve(to: CGPoint(x: 110, y: 74), controlPoint1: CGPoint(x: 108, y: 47), controlPoint2: CGPoint(x: 112, y: 60))
            body.addQuadCurve(to: CGPoint(x: 6, y: 74), controlPoint: CGPoint(x: 58, y: 82))
            body.addCurve(to: CGPoint(x: 18, y: 44), controlPoint1: CGPoint(x: 4, y: 60), controlPoint2: CGPoint(x: 8, y: 47))
            body.close()
            paint(ctx, body, [0xFF8A7A, 0xF0435A, 0xB3213C], stroke: 0x5A0F20, width: 2.8)
            inside(ctx, body) {
                fill(ellipse(58, 45, 42, 5), 0xFFFFFF, alpha: 0.35)
                fill(UIBezierPath(rect: CGRect(x: 53, y: 36, width: 10, height: 24)), 0xFFFFFF, alpha: 0.9)
            }
            // Stoplar
            for x in [12, 88] as [CGFloat] {
                glow(ctx, at: CGPoint(x: x + 8, y: 58), radius: 15, color: 0xFF5A4A, alpha: 0.7)
                paint(ctx, UIBezierPath(roundedRect: CGRect(x: x, y: 53, width: 16, height: 10), cornerRadius: 4.5), [0xFFE07A, 0xFF5B3A], stroke: 0x5A0F20, width: 2)
            }
            let plate = UIBezierPath(roundedRect: CGRect(x: 40, y: 58, width: 36, height: 14), cornerRadius: 3)
            paint(ctx, plate, [0xFFFFFF, 0xE9EDF5], stroke: 0x2A2140, width: 1.8)
            let text = NSAttributedString(string: "LEXA", attributes: [.font: WordGameScene.roundedFont(size: 10, weight: .black), .foregroundColor: UIColor(hex: 0x2A2140)])
            text.draw(at: CGPoint(x: 58 - text.size().width / 2, y: 65 - text.size().height / 2))
            let bumper = UIBezierPath(roundedRect: CGRect(x: 10, y: 74, width: 96, height: 9), cornerRadius: 4.5)
            paint(ctx, bumper, [0xF1F4FA, 0x98A2B8], stroke: 0x2A2140, width: 2.2)
            for x in [30, 78] as [CGFloat] { paint(ctx, ellipse(x + 4, 84, 4.4, 3.6), [0x6A7288, 0x2A3044], stroke: 0x12141E, width: 1.6) }
        }
    }

    /// Şeridin üstündeki şişme kapı.
    static func gateArch(_ lane: Int) -> UIImage {
        let color = laneColors[lane % laneColors.count]
        return cached("gate-\(lane)", size: CGSize(width: 180, height: 176)) { ctx, _ in
            let arch = UIBezierPath()
            arch.move(to: CGPoint(x: 8, y: 172))
            arch.addLine(to: CGPoint(x: 8, y: 66))
            arch.addCurve(to: CGPoint(x: 172, y: 66), controlPoint1: CGPoint(x: 8, y: -16), controlPoint2: CGPoint(x: 172, y: -16))
            arch.addLine(to: CGPoint(x: 172, y: 172))
            arch.addLine(to: CGPoint(x: 144, y: 172))
            arch.addLine(to: CGPoint(x: 144, y: 72))
            arch.addCurve(to: CGPoint(x: 36, y: 72), controlPoint1: CGPoint(x: 144, y: 22), controlPoint2: CGPoint(x: 36, y: 22))
            arch.addLine(to: CGPoint(x: 36, y: 172))
            arch.close()
            fill(arch, color)
            inside(ctx, arch) {
                for i in 0..<9 where i.isMultiple(of: 2) {
                    let y = CGFloat(i) * 22 - 6
                    fill(UIBezierPath(rect: CGRect(x: 0, y: y, width: 180, height: 22)), 0xFFFFFF, alpha: 0.28)
                }
                fill(UIBezierPath(rect: CGRect(x: 12, y: 40, width: 6, height: 140)), 0xFFFFFF, alpha: 0.45)
                fill(UIBezierPath(rect: CGRect(x: 148, y: 60, width: 5, height: 120)), 0xFFFFFF, alpha: 0.4)
                fill(UIBezierPath(rect: CGRect(x: 166, y: 40, width: 8, height: 140)), 0x000000, alpha: 0.15)
            }
            outline(arch, 0x2A1E4A, 5)
            let badge = ellipse(90, 26, 20)
            paint(ctx, badge, [0xFFFFFF, 0xF1ECFA], stroke: 0x2A1E4A, width: 4)
            let star = (0..<10).map { i -> CGPoint in
                let a = CGFloat(i) / 10 * .pi * 2 - .pi / 2, r: CGFloat = i.isMultiple(of: 2) ? 13 : 5.8
                return CGPoint(x: 90 + cos(a) * r, y: 27 + sin(a) * r)
            }
            let path = line(star)
            path.close()
            fill(path, color)
        }
    }

    enum Roadside: CaseIterable { case palm, bush, lamp, sign }

    static func roadside(_ kind: Roadside) -> UIImage {
        switch kind {
        case .palm:
            cached("road-palm", size: CGSize(width: 190, height: 260)) { ctx, _ in
                fill(ellipse(95, 252, 44, 7), 0x0B2B3A, alpha: 0.35)
                let trunk = UIBezierPath()
                trunk.move(to: CGPoint(x: 86, y: 254))
                trunk.addCurve(to: CGPoint(x: 103, y: 92), controlPoint1: CGPoint(x: 84, y: 200), controlPoint2: CGPoint(x: 92, y: 140))
                trunk.addLine(to: CGPoint(x: 114, y: 94))
                trunk.addCurve(to: CGPoint(x: 108, y: 254), controlPoint1: CGPoint(x: 106, y: 140), controlPoint2: CGPoint(x: 102, y: 200))
                trunk.close()
                paint(ctx, trunk, [0xC98E62, 0x7A4A3A], stroke: 0x3B2130, width: 3)
                for i in 0..<8 { outline(line([CGPoint(x: 90 + CGFloat(i) * 1.6, y: 238 - CGFloat(i) * 18), CGPoint(x: 106 + CGFloat(i) * 0.6, y: 234 - CGFloat(i) * 18)]), 0x3B2130, 2, alpha: 0.5) }
                for (a, reach) in [(-3.0, 88), (-0.15, 88), (-2.5, 86), (-0.65, 86), (-2.0, 74), (-1.15, 74), (2.75, 66), (0.4, 66)] as [(CGFloat, CGFloat)] {
                    let c = CGPoint(x: 108, y: 92)
                    let tip = CGPoint(x: c.x + cos(a) * reach, y: c.y + sin(a) * reach * 0.75 + 26)
                    let bend = CGPoint(x: c.x + cos(a) * reach * 0.6, y: c.y + sin(a) * reach * 0.9 - 18)
                    let leaf = UIBezierPath()
                    leaf.move(to: c)
                    leaf.addQuadCurve(to: tip, controlPoint: CGPoint(x: bend.x, y: bend.y - 8))
                    leaf.addQuadCurve(to: c, controlPoint: CGPoint(x: bend.x, y: bend.y + 22))
                    leaf.close()
                    paint(ctx, leaf, [0x5FD39A, 0x1C7A68], stroke: 0x0E4038, width: 2.6)
                }
                for (x, y) in [(101, 100), (113, 102)] as [(CGFloat, CGFloat)] { paint(ctx, ellipse(x, y, 7), [0xC98048, 0x7A4420], stroke: 0x3B2130, width: 2) }
            }
        case .bush:
            cached("road-bush", size: CGSize(width: 130, height: 74)) { ctx, _ in
                fill(ellipse(65, 68, 56, 6), 0x0B2B3A, alpha: 0.35)
                let bush = smooth([CGPoint(x: 8, y: 66), CGPoint(x: 14, y: 40), CGPoint(x: 38, y: 32), CGPoint(x: 60, y: 12), CGPoint(x: 86, y: 26), CGPoint(x: 112, y: 36), CGPoint(x: 122, y: 66)])
                paint(ctx, bush, [0x62D08E, 0x1E7A63], stroke: 0x0E4038, width: 3)
                for (x, y) in [(36, 46), (62, 32), (88, 46), (54, 56), (104, 56)] as [(CGFloat, CGFloat)] {
                    paint(ctx, ellipse(x, y, 5), [0xFFB3C8, 0xF0567E], stroke: 0x7A1F3C, width: 1.4)
                }
            }
        case .lamp:
            cached("road-lamp", size: CGSize(width: 90, height: 230)) { ctx, _ in
                glow(ctx, at: CGPoint(x: 62, y: 40), radius: 40, color: 0xFFE9A0, alpha: 0.9)
                let pole = UIBezierPath()
                pole.move(to: CGPoint(x: 24, y: 226))
                pole.addLine(to: CGPoint(x: 24, y: 40))
                pole.addQuadCurve(to: CGPoint(x: 62, y: 24), controlPoint: CGPoint(x: 26, y: 18))
                outline(pole, 0x2A1E4A, 9)
                outline(pole, 0x7D6FA8, 4.5)
                paint(ctx, UIBezierPath(roundedRect: CGRect(x: 48, y: 22, width: 30, height: 14), cornerRadius: 6), [0xFFF6D0, 0xFFD15C], stroke: 0x2A1E4A, width: 3)
            }
        case .sign:
            cached("road-sign", size: CGSize(width: 110, height: 130)) { ctx, _ in
                outline(line([CGPoint(x: 55, y: 126), CGPoint(x: 55, y: 60)]), 0x2A1E4A, 9)
                outline(line([CGPoint(x: 55, y: 126), CGPoint(x: 55, y: 60)]), 0xC9CEDD, 4.5)
                let board = UIBezierPath(roundedRect: CGRect(x: 8, y: 14, width: 94, height: 50), cornerRadius: 8)
                paint(ctx, board, [0xFFE27A, 0xF5B021], stroke: 0x2A1E4A, width: 4)
                for x in [28, 50, 72] as [CGFloat] {
                    let arrow = line([CGPoint(x: x, y: 27), CGPoint(x: x + 13, y: 39), CGPoint(x: x, y: 51)])
                    outline(arrow, 0x2A1E4A, 7)
                }
            }
        }
    }
}
