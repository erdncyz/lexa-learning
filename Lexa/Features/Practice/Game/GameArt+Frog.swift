import SpriteKit
import UIKit

/// Kurbağa Göleti çizimleri: su, nilüferler, kurbağa ve göl canlıları (hepsi yukarıdan görünür).
extension GameArt {
    struct LilyStyle {
        let petals: [UInt32]
        let edge: UInt32
        let ring: UInt32
    }

    static let lilyStyles: [LilyStyle] = [
        LilyStyle(petals: [0xFFE3F0, 0xF77FB2], edge: 0xB23A73, ring: 0xE4558F),
        LilyStyle(petals: [0xFFF6C9, 0xFFC93B], edge: 0xB27808, ring: 0xEBA312),
        LilyStyle(petals: [0xEFE9FF, 0xA98BF5], edge: 0x5B3FB0, ring: 0x8564E0)
    ]

    /// Işık ağı gezinen göl yüzeyi. `u_scroll` kurbağa ilerledikçe artar, su da onunla kayar.
    static let pondShader = """
    void main() {
        vec2 p = v_tex_coord * u_area / 74.0;
        p.y += u_scroll / 74.0;
        float t = u_time * 0.55;
        vec2 q = p + 0.34 * vec2(sin(p.y * 1.7 + t), cos(p.x * 1.5 - t * 0.9));
        q += 0.20 * vec2(sin(q.y * 3.1 - t * 1.3), cos(q.x * 2.9 + t * 1.1));
        float a = abs(sin(q.x * 1.9 + 0.6 * sin(q.y * 1.2 + t * 0.7)));
        float b = abs(sin(q.y * 2.1 + 0.6 * cos(q.x * 1.1 - t * 0.6)));
        float web = pow(1.0 - min(a, b), 5.0);
        float blotch = 0.5 + 0.5 * sin(p.x * 0.8 + t * 0.2) * cos(p.y * 0.7);
        vec3 deep = vec3(0.05, 0.42, 0.47);
        vec3 shallow = vec3(0.16, 0.66, 0.62);
        vec3 color = mix(deep, shallow, 0.35 + 0.35 * blotch + 0.2 * v_tex_coord.y);
        color += web * vec3(0.10, 0.17, 0.15);
        gl_FragColor = vec4(color, 1.0);
    }
    """

    // MARK: Nilüfer yaprağı

    static func lilyPad(_ d: CGFloat, notch: CGFloat = 0.9) -> UIImage {
        cached("lily-pad-\(Int(d))-\(Int(notch * 10))", size: CGSize(width: d + 8, height: d + 12)) { ctx, _ in
            let c = CGPoint(x: d / 2 + 4, y: d / 2 + 3), r = d / 2 - 1
            func leaf(_ radius: CGFloat, dy: CGFloat = 0) -> UIBezierPath {
                let p = UIBezierPath()
                p.move(to: CGPoint(x: c.x + cos(notch) * r * 0.12, y: c.y + sin(notch) * r * 0.12 + dy))
                p.addArc(withCenter: CGPoint(x: c.x, y: c.y + dy), radius: radius, startAngle: notch + 0.22, endAngle: notch - 0.22 + .pi * 2, clockwise: true)
                p.close()
                return p
            }
            fill(leaf(r, dy: 6), 0x05373C, alpha: 0.35)
            let pad = leaf(r)
            inside(ctx, pad) {
                radial(ctx, [0xB6EC86, 0x6CCB62, 0x36A058], center: c, radius: r * 1.08, focus: CGPoint(x: c.x - r * 0.25, y: c.y - r * 0.3))
                for i in 0..<11 {
                    let a = notch + 0.5 + CGFloat(i) / 11 * (.pi * 2 - 0.7)
                    let vein = UIBezierPath()
                    vein.move(to: c)
                    vein.addQuadCurve(to: CGPoint(x: c.x + cos(a) * r * 0.9, y: c.y + sin(a) * r * 0.9), controlPoint: CGPoint(x: c.x + cos(a + 0.12) * r * 0.5, y: c.y + sin(a + 0.12) * r * 0.5))
                    outline(vein, 0x2B8A49, max(1, d * 0.016), alpha: 0.55)
                }
                outline(UIBezierPath(arcCenter: c, radius: r * 0.9, startAngle: .pi * 1.05, endAngle: .pi * 1.62, clockwise: true), 0xFFFFFF, d * 0.035, alpha: 0.4)
            }
            outline(pad, 0x1C6B3C, max(2, d * 0.03))
        }
    }

    static func lotus(_ index: Int, width: CGFloat) -> UIImage {
        let s = lilyStyles[index % lilyStyles.count]
        return cached("lotus-\(index)-\(Int(width))", size: CGSize(width: width, height: width)) { ctx, _ in
            let c = CGPoint(x: width / 2, y: width / 2)
            for (count, length, breadth, turn) in [(8, 0.47, 0.17, 0), (8, 0.36, 0.15, 0.39), (6, 0.23, 0.12, 0.2)] as [(Int, CGFloat, CGFloat, CGFloat)] {
                for i in 0..<count {
                    place(ctx, at: c, rotation: CGFloat(i) / CGFloat(count) * .pi * 2 + turn) {
                        let petal = UIBezierPath()
                        petal.move(to: .zero)
                        petal.addQuadCurve(to: CGPoint(x: 0, y: -width * length), controlPoint: CGPoint(x: -width * breadth, y: -width * length * 0.6))
                        petal.addQuadCurve(to: .zero, controlPoint: CGPoint(x: width * breadth, y: -width * length * 0.6))
                        paint(ctx, petal, s.petals.reversed(), stroke: s.edge, width: max(1, width * 0.025))
                    }
                }
            }
            paint(ctx, ellipse(c.x, c.y, width * 0.1), [0xFFF3A8, 0xF5A623], stroke: 0xA86F0C, width: max(1, width * 0.025))
        }
    }

    // MARK: Kurbağa

    static let frogSize = CGSize(width: 92, height: 104)

    /// Yukarı bakan kurbağa. `leaping`: bacaklar uzatılmış zıplama pozu.
    static func frog(leaping: Bool) -> UIImage {
        cached("frog-\(leaping)", size: frogSize) { ctx, _ in
            let dark: UInt32 = 0x1E5A22, skin: [UInt32] = [0xB4EC6A, 0x63C044, 0x3A9434]
            @MainActor func limb(_ points: [CGPoint], width: CGFloat, foot: CGPoint, toes: CGFloat) {
                for a in [-0.55, 0, 0.55] as [CGFloat] {
                    let tip = CGPoint(x: foot.x + cos(toes + a) * 9, y: foot.y + sin(toes + a) * 9)
                    outline(line([foot, tip]), dark, 6.5)
                    outline(line([foot, tip]), skin[1], 3.4)
                    fill(ellipse(tip.x, tip.y, 2.6), 0xFFD76B)
                }
                let path = smooth(points, closed: false)
                outline(path, dark, width + 4)
                outline(path, skin[1], width)
            }
            for side in [-1, 1] as [CGFloat] {
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 46 + side * x, y: y) }
                if leaping {
                    limb([p(15, 66), p(27, 76), p(20, 92)], width: 9, foot: p(21, 93), toes: .pi / 2)
                    limb([p(16, 40), p(28, 28), p(30, 16)], width: 7, foot: p(30, 15), toes: -.pi / 2)
                } else {
                    limb([p(16, 76), p(35, 66), p(36, 82), p(30, 90)], width: 9, foot: p(31, 90), toes: side > 0 ? 0.9 : .pi - 0.9)
                    limb([p(18, 48), p(32, 45), p(33, 34)], width: 7, foot: p(33, 33), toes: -.pi / 2 + side * 0.2)
                    // Kıvrılmış uyluk
                    place(ctx, at: p(24, 74), rotation: side * 0.5) { paint(ctx, ellipse(0, 0, 11, 16), skin, stroke: dark, width: 2.4) }
                }
            }
            let body = smooth([CGPoint(x: 46, y: 20), CGPoint(x: 66, y: 30), CGPoint(x: 70, y: 54), CGPoint(x: 62, y: 80), CGPoint(x: 46, y: 88),
                               CGPoint(x: 30, y: 80), CGPoint(x: 22, y: 54), CGPoint(x: 26, y: 30)])
            inside(ctx, body) {
                radial(ctx, skin, center: CGPoint(x: 46, y: 56), radius: 40, focus: CGPoint(x: 40, y: 42))
                for (x, y, r) in [(46, 66, 5), (35, 58, 3.5), (57, 58, 3.5), (39, 74, 3), (54, 75, 3)] as [(CGFloat, CGFloat, CGFloat)] {
                    fill(ellipse(x, y, r, r * 1.2), 0x2F8030, alpha: 0.5)
                }
                fill(ellipse(38, 47, 4.5, 12), 0xFFFFFF, alpha: 0.3)
                fill(ellipse(30, 38, 5, 3.5), 0xFF8FA0, alpha: 0.6)
                fill(ellipse(62, 38, 5, 3.5), 0xFF8FA0, alpha: 0.6)
            }
            outline(body, dark, 2.6)
            for side in [-1, 1] as [CGFloat] {
                let x = 46 + side * 14
                paint(ctx, ellipse(x, 24, 10.5), skin, stroke: dark, width: 2.4)
                eye(at: CGPoint(x: x, y: 21.5), radius: 7, look: CGPoint(x: 0, y: -0.7))
            }
            // Küçük taç
            let crown = line([CGPoint(x: 36, y: 40), CGPoint(x: 34, y: 27), CGPoint(x: 41, y: 33), CGPoint(x: 46, y: 24), CGPoint(x: 51, y: 33), CGPoint(x: 58, y: 27), CGPoint(x: 56, y: 40)])
            crown.close()
            paint(ctx, crown, [0xFFF0A0, 0xF5B021], stroke: 0x8F5D06, width: 2)
            fill(ellipse(46, 36, 2.2), 0xE5484D)
        }
    }

    static var frogTarget: UIImage {
        cached("frog-target", size: CGSize(width: 64, height: 64)) { ctx, _ in
            glow(ctx, at: CGPoint(x: 32, y: 32), radius: 31, color: 0xFFF2A0, alpha: 0.65)
            for (r, w) in [(24, 3.5), (12, 3)] as [(CGFloat, CGFloat)] {
                outline(ellipse(32, 32, r), 0x1D2230, w + 2.4, alpha: 0.55)
                outline(ellipse(32, 32, r), 0xFFFFFF, w)
            }
            fill(ellipse(32, 32, 4.5), 0xFF5C6A)
        }
    }

    // MARK: Göl

    static func reeds(_ variant: Int) -> UIImage {
        cached("reeds-\(variant)", size: CGSize(width: 92, height: 150)) { ctx, size in
            let base = CGPoint(x: 46, y: size.height)
            for (dx, height, lean) in [(-22, 96, -22), (-8, 118, -10), (8, 104, 14), (22, 84, 24), (0, 72, 4)] as [(CGFloat, CGFloat, CGFloat)] {
                let blade = UIBezierPath()
                let tip = CGPoint(x: base.x + dx + lean, y: base.y - height)
                blade.move(to: CGPoint(x: base.x + dx * 0.5 - 4, y: base.y))
                blade.addQuadCurve(to: tip, controlPoint: CGPoint(x: base.x + dx * 0.6, y: base.y - height * 0.6))
                blade.addQuadCurve(to: CGPoint(x: base.x + dx * 0.5 + 5, y: base.y), controlPoint: CGPoint(x: base.x + dx * 0.8 + 8, y: base.y - height * 0.5))
                blade.close()
                paint(ctx, blade, [0xA9E26B, 0x2F9150], stroke: 0x1B5E36, width: 1.8)
            }
            for (dx, height) in (variant.isMultiple(of: 2) ? [(-14, 128), (12, 112)] : [(4, 132), (-20, 104)]) as [(CGFloat, CGFloat)] {
                let top = CGPoint(x: base.x + dx * 1.4, y: base.y - height)
                outline(line([CGPoint(x: base.x + dx * 0.4, y: base.y), top]), 0x1B5E36, 4)
                outline(line([CGPoint(x: base.x + dx * 0.4, y: base.y), top]), 0x8CCB5A, 2)
                let head = UIBezierPath(roundedRect: CGRect(x: top.x - 5.5, y: top.y - 4, width: 11, height: 30), cornerRadius: 5.5)
                paint(ctx, head, [0xB5764A, 0x74421F], stroke: 0x40220D, width: 2)
                outline(line([CGPoint(x: top.x, y: top.y - 4), CGPoint(x: top.x, y: top.y - 13)]), 0x40220D, 2.4)
            }
        }
    }

    /// Su altında süzülen koi (sağa bakar).
    static func koi(_ variant: Int) -> UIImage {
        cached("koi-\(variant)", size: CGSize(width: 104, height: 46)) { ctx, _ in
            let base: UInt32 = variant.isMultiple(of: 2) ? 0xFFF3E6 : 0xFF9A4B, patch: UInt32 = variant.isMultiple(of: 2) ? 0xFF7A3B : 0xFFF3E6
            let tail = smooth([CGPoint(x: 28, y: 23), CGPoint(x: 6, y: 8), CGPoint(x: 12, y: 23), CGPoint(x: 6, y: 38)])
            fill(tail, patch, alpha: 0.9)
            for side in [-1, 1] as [CGFloat] {
                fill(smooth([CGPoint(x: 70, y: 23 + side * 9), CGPoint(x: 58, y: 23 + side * 21), CGPoint(x: 54, y: 23 + side * 12)]), base, alpha: 0.85)
            }
            let body = smooth([CGPoint(x: 22, y: 23), CGPoint(x: 46, y: 12), CGPoint(x: 78, y: 11), CGPoint(x: 98, y: 23), CGPoint(x: 78, y: 35), CGPoint(x: 46, y: 34)])
            fill(body, base)
            inside(ctx, body) {
                for (x, y, rx, ry) in [(44, 17, 12, 9), (70, 27, 13, 8), (88, 18, 7, 6)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] { fill(ellipse(x, y, rx, ry), patch) }
            }
            for side in [-1, 1] as [CGFloat] { fill(ellipse(88, 23 + side * 6.5, 1.9), 0x1D2230) }
        }
    }

    static let dragonflySize = CGSize(width: 58, height: 58)

    static var dragonflyBody: UIImage {
        cached("dragonfly-body", size: dragonflySize) { ctx, _ in
            for i in 0..<6 {
                paint(ctx, ellipse(29, 28 + CGFloat(i) * 4.6, 3.1 - CGFloat(i) * 0.25, 3), [0x6FE3F5, 0x2A8FD8], stroke: 0x124A7E, width: 1.2)
            }
            paint(ctx, ellipse(29, 20, 5, 7), [0x7FF0DA, 0x1FA3B8], stroke: 0x124A7E, width: 1.6)
            for x in [25.5, 32.5] as [CGFloat] { paint(ctx, ellipse(x, 11.5, 3.6), [0xFF9AA8, 0xE5484D], stroke: 0x7A1C22, width: 1.2) }
        }
    }

    static var dragonflyWings: UIImage {
        cached("dragonfly-wings", size: dragonflySize) { ctx, _ in
            for (side, angle) in [(-1, 0.25), (1, 0.25), (-1, -0.35), (1, -0.35)] as [(CGFloat, CGFloat)] {
                place(ctx, at: CGPoint(x: 29 + side * 4, y: 20), rotation: side * -angle) {
                    let wing = ellipse(side * 13, 0, 13, 4.6)
                    fill(wing, 0xFFFFFF, alpha: 0.6)
                    outline(wing, 0x3E8FBF, 1.2, alpha: 0.8)
                }
            }
        }
    }
}
