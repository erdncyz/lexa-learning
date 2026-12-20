import SpriteKit
import UIKit

/// Balon patlatma: cevap kartları asılı balonlar rüzgârda sallanarak yükselir.
/// Ekrana dokununca dart o noktaya doğru fırlar ve yolundaki ilk balonu patlatır.
/// Doğru balon HUD'a varıp kaçarsa can gider; yanlışlar kaçabilir.
final class BalloonScene: WordGameScene {
    private struct Balloon {
        let index: Int
        let node: SKNode
        let balloon: SKSpriteNode
        let label: SKNode
        let background: SKShapeNode
        let string: SKShapeNode
        let laneX: CGFloat
        let phase: CGFloat
        let color: UInt32
        var alive = true
    }

    private var balloons: [Balloon] = []
    private var riseSpeed: CGFloat = 70
    private var balloonWidth: CGFloat = 66
    private var elapsed: CGFloat = 0
    private var groundY: CGFloat = 0

    private var dart: SKSpriteNode?
    private var dartVelocity: CGVector = .zero
    private var dartFlying = false
    private var launcher: CGPoint = .zero

    override func buildScene() {
        balloons = []
        dart = nil
        dartFlying = false
        groundY = max(72, bottomInset + 58)
        launcher = CGPoint(x: size.width / 2, y: groundY + 36)
        addSky(groundY: groundY, cloudCount: 5)
        buildBalloons()
        loadDart(delay: 0.2)
    }

    override func roundChanged() {
        removeDart()
        for b in balloons where b.alive {
            b.node.run(.sequence([.group([.moveBy(x: 0, y: 260, duration: 0.6).withTiming(.easeIn), .fadeOut(withDuration: 0.6)]), .removeFromParent()]))
        }
        balloons = []
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.3), .run { [weak self] in
            self?.buildBalloons()
            self?.loadDart(delay: 0.1)
        }]))
    }

    private func buildBalloons() {
        guard let model, let q = model.current else { return }
        let w = size.width
        let count = q.options.count
        let lane = w / CGFloat(count)
        balloonWidth = min(72, lane * 0.56)
        let level = CGFloat(model.index) / CGFloat(max(1, model.total - 1))
        riseSpeed = 62 + level * 38
        elapsed = 0
        let colors = GameArt.balloonColors.shuffled()
        // Farklı yüksekliklerden başlar: biri hemen görünür, diğerleri ardından gelir.
        let delays = [0, 1, 2].shuffled().map { CGFloat($0) * 95 }

        for i in 0..<count {
            let node = SKNode()
            let laneX = lane * (CGFloat(i) + 0.5)
            let image = GameArt.balloon(colors[i % colors.count], width: balloonWidth)
            let balloon = SKSpriteNode(texture: SKTexture(image: image), size: image.size)
            let (label, background) = makeLabel(q.options[i], ring: UIColor(hex: colors[i % colors.count]), maxWidth: lane - 10)
            let labelH = labelSize(label).height
            let stringLength: CGFloat = 26
            label.position = .zero
            label.zPosition = 2
            balloon.position = CGPoint(x: 0, y: labelH / 2 + stringLength + image.size.height / 2)
            balloon.zPosition = 3
            let string = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: labelH / 2))
            path.addCurve(to: CGPoint(x: 0, y: labelH / 2 + stringLength + 2),
                          control1: CGPoint(x: 6, y: labelH / 2 + stringLength * 0.35),
                          control2: CGPoint(x: -6, y: labelH / 2 + stringLength * 0.7))
            string.path = path
            string.strokeColor = UIColor(hex: 0x5B6574)
            string.lineWidth = 1.5
            string.zPosition = 1
            node.addChild(string)
            node.addChild(balloon)
            node.addChild(label)
            node.position = CGPoint(x: laneX, y: -labelH / 2 - 20 - delays[i])
            node.zPosition = 10 + CGFloat(i)
            addChild(node)
            balloons.append(Balloon(index: i, node: node, balloon: balloon, label: label, background: background, string: string,
                                    laneX: laneX, phase: CGFloat.random(in: 0...(.pi * 2)), color: colors[i % colors.count]))
        }
    }

    // MARK: Dart

    private func loadDart(delay: TimeInterval) {
        removeDart()
        guard model?.phase == .aiming else { return }
        let dart = SKSpriteNode(texture: SKTexture(image: GameArt.dart))
        dart.position = launcher
        dart.zPosition = 30
        dart.alpha = 0
        addChild(dart)
        dart.run(.sequence([.wait(forDuration: delay), .group([.fadeIn(withDuration: 0.15), .moveBy(x: 0, y: 6, duration: 0.15)])]))
        dart.position.y -= 6
        self.dart = dart
        dartFlying = false
    }

    private func removeDart() {
        dart?.removeFromParent()
        dart = nil
        dartFlying = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop, p.y > launcher.y + 20,
              let dart, !dartFlying, let model, model.phase == .aiming else { return }
        let dx = p.x - launcher.x, dy = p.y - launcher.y
        let d = max(1, hypot(dx, dy))
        let speed: CGFloat = 1500
        dartVelocity = CGVector(dx: dx / d * speed, dy: dy / d * speed)
        dart.removeAllActions()
        dart.alpha = 1
        dart.position = launcher
        dart.zRotation = atan2(dy, dx) - .pi / 2
        dartFlying = true
        model.shotFired()
        impact(.light, intensity: 0.6)
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        elapsed += dt
        moveBalloons(dt)
        guard dartFlying, let dart else { return }
        let from = dart.position
        let to = CGPoint(x: from.x + dartVelocity.dx * dt, y: from.y + dartVelocity.dy * dt)
        dart.position = to
        // Dartın ucu.
        let tipOffset = CGPoint(x: dartVelocity.dx / 1500 * 26, y: dartVelocity.dy / 1500 * 26)
        if let hit = balloons.firstIndex(where: { $0.alive && hits($0, from: from + tipOffset, to: to + tipOffset) }) {
            pop(hit)
            return
        }
        if to.y > size.height + 40 || to.x < -40 || to.x > size.width + 40 {
            dartFlying = false
            dart.removeFromParent()
            self.dart = nil
            guard let model, model.phase == .aiming else { return }
            if model.missed() { loadDart(delay: 0.25) } else { revealAnswer() }
        }
    }

    private func moveBalloons(_ dt: CGFloat) {
        for i in balloons.indices where balloons[i].alive {
            let b = balloons[i]
            b.node.position.y += riseSpeed * dt
            let sway = sin(elapsed * 1.3 + b.phase)
            b.node.position.x = b.laneX + sway * 10
            b.balloon.zRotation = sway * 0.06
            // Kartın üstü HUD'a vardı: balon kaçar.
            let top = b.node.position.y + b.balloon.position.y + b.balloon.size.height / 2
            if top > playTop + b.balloon.size.height * 0.6 {
                balloons[i].alive = false
                b.node.run(.sequence([.group([.moveBy(x: 0, y: 200, duration: 0.6).withTiming(.easeIn), .fadeOut(withDuration: 0.6)]), .removeFromParent()]))
                if let model, model.phase == .aiming, b.index == model.current?.answerIndex {
                    model.timedOut()
                    removeDart()
                }
            }
        }
    }

    /// Dartın bu karedeki yolu balonu ya da kartını kesiyor mu?
    private func hits(_ b: Balloon, from: CGPoint, to: CGPoint) -> Bool {
        let center = CGPoint(x: b.node.position.x + b.balloon.position.x, y: b.node.position.y + b.balloon.position.y + b.balloon.size.height * 0.06)
        let r = b.balloon.size.width / 2 + 4
        if segmentDistance(center, from, to) < r { return true }
        let size = labelSize(b.label)
        let rect = CGRect(x: b.node.position.x - size.width / 2 - 3, y: b.node.position.y - size.height / 2 - 3, width: size.width + 6, height: size.height + 6)
        for k in 0...4 {
            let t = CGFloat(k) / 4
            if rect.contains(CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)) { return true }
        }
        return false
    }

    private func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let ab = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        let len2 = ab.dx * ab.dx + ab.dy * ab.dy
        guard len2 > 0 else { return p.distance(to: a) }
        let t = max(0, min(1, ((p.x - a.x) * ab.dx + (p.y - a.y) * ab.dy) / len2))
        return p.distance(to: CGPoint(x: a.x + ab.dx * t, y: a.y + ab.dy * t))
    }

    // MARK: Sonuç

    private func pop(_ i: Int) {
        dartFlying = false
        if let dart {
            dart.run(.sequence([.group([.moveBy(x: dartVelocity.dx * 0.02, y: dartVelocity.dy * 0.02, duration: 0.1), .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        }
        dart = nil
        balloons[i].alive = false
        let b = balloons[i]
        let center = CGPoint(x: b.node.position.x + b.balloon.position.x, y: b.node.position.y + b.balloon.position.y)
        b.balloon.removeFromParent()
        b.string.removeFromParent()
        splinters(at: center, color: UIColor(hex: b.color), count: 10, spread: 80)
        poof(at: center, color: UIColor(hex: b.color), count: 6, spread: 24)
        impact(.rigid, intensity: 0.9)
        // Kart düşer.
        b.node.run(.sequence([.wait(forDuration: 0.5), .group([.moveBy(x: 0, y: -180, duration: 0.7).withTiming(.easeIn), .rotate(byAngle: 0.4, duration: 0.7), .fadeOut(withDuration: 0.7)]), .removeFromParent()]))

        guard let model, model.phase == .aiming, let q = model.current else { return }
        model.hit(target: b.index)
        if b.index == q.answerIndex {
            markCorrect(b.label, background: b.background)
            showPointsIfCorrect(at: CGPoint(x: center.x, y: center.y + 20))
            confetti(at: center)
            // Diğer balonlar uçup gider.
            for k in balloons.indices where balloons[k].alive {
                balloons[k].alive = false
                balloons[k].node.run(.sequence([.wait(forDuration: 0.3), .group([.moveBy(x: 0, y: 300, duration: 0.8).withTiming(.easeIn), .fadeOut(withDuration: 0.8)]), .removeFromParent()]))
            }
        } else {
            markWrong(b.label, background: b.background)
            revealAnswer()
        }
    }

    private func revealAnswer() {
        guard let q = model?.current, let b = balloons.first(where: { $0.index == q.answerIndex }) else { return }
        markCorrect(b.label, background: b.background, pulses: 3)
    }
}
