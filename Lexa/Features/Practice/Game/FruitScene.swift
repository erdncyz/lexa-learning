import SpriteKit
import UIKit

/// Meyve yakalama: cevap kartlı meyveler sırayla düşer, oyuncu sepeti sağa sola kaydırır.
/// Doğru meyveyi yakalamak puan; yanlışı yakalamak ya da doğruyu yere düşürmek bir can.
final class FruitScene: WordGameScene {
    private struct Fruit {
        let index: Int
        let node: SKNode
        let sprite: SKSpriteNode
        let label: SKNode
        let background: SKShapeNode
        let laneX: CGFloat
        /// Düşerken kaydığı yer: sepet yerinde durursa hep aynı meyveyi yakalamasın.
        /// Düşmeye başlarken seçilir (bkz. `chooseEnd`).
        var endX: CGFloat?
        let startY: CGFloat
        let phase: CGFloat
        let color: UInt32
        var delay: CGFloat
        var alive = true
    }

    private var fruits: [Fruit] = []
    private var fallSpeed: CGFloat = 100
    private var elapsed: CGFloat = 0
    private var groundY: CGFloat = 0
    private var fruitWidth: CGFloat = 50

    private var basket: SKSpriteNode?
    private var basketX: CGFloat = 0
    private var targetX: CGFloat = 0
    private var basketWidth: CGFloat = 116
    private var rimY: CGFloat = 0
    private var dragOffset: CGFloat?

    private static let juice: [GameArt.Fruit: UInt32] = [.apple: 0xE5303F, .orange: 0xFF9A1F, .pear: 0xB9D93A, .plum: 0x8A3FC4, .peach: 0xFFA77A]

    override func buildScene() {
        fruits = []
        groundY = max(72, bottomInset + 58)
        addSky(groundY: groundY, cloudCount: 4)
        basketWidth = min(124, size.width * 0.3)
        let image = GameArt.basket(width: basketWidth)
        let basket = SKSpriteNode(texture: SKTexture(image: image), size: image.size)
        basket.anchorPoint = CGPoint(x: 0.5, y: 0)
        basketX = size.width / 2
        targetX = basketX
        basket.position = CGPoint(x: basketX, y: groundY - 6)
        basket.zPosition = 20
        addChild(basket)
        self.basket = basket
        rimY = basket.position.y + image.size.height * 0.78
        buildFruits()
    }

    override func roundChanged() {
        for f in fruits where f.alive {
            f.node.run(.sequence([.group([.fadeOut(withDuration: 0.25), .scale(to: 0.6, duration: 0.25)]), .removeFromParent()]))
        }
        fruits = []
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.buildFruits() }]))
    }

    private func buildFruits() {
        guard let model, let q = model.current else { return }
        let count = q.options.count
        let lane = size.width / CGFloat(count)
        fruitWidth = min(52, lane * 0.42)
        let level = CGFloat(model.index) / CGFloat(max(1, model.total - 1))
        fallSpeed = 92 + level * 60
        elapsed = 0
        let kinds = GameArt.Fruit.allCases.shuffled()
        let lanes = Array(0..<count).shuffled()
        // Meyveler sırayla düşer; doğru cevap bazen ilk, bazen son gelir.
        let order = Array(0..<count).shuffled()
        let gap = max(0.75, 1.15 - level * 0.4)

        for i in 0..<count {
            let kind = kinds[i % kinds.count]
            let image = GameArt.fruit(kind, width: fruitWidth)
            let sprite = SKSpriteNode(texture: SKTexture(image: image), size: image.size)
            let color = Self.juice[kind] ?? 0xE5303F
            let (label, background) = makeLabel(q.options[i], ring: UIColor(hex: color), maxWidth: lane - 8)
            let labelH = labelSize(label).height
            let node = SKNode()
            sprite.position = .zero
            sprite.zPosition = 1
            label.position = CGPoint(x: 0, y: image.size.height / 2 + labelH / 2 + 4)
            label.zPosition = 2
            node.addChild(sprite)
            node.addChild(label)
            let laneX = lane * (CGFloat(lanes[i]) + 0.5)
            let startY = playTop - labelH - image.size.height / 2 - 8
            node.position = CGPoint(x: laneX, y: startY)
            node.zPosition = 10
            node.alpha = 0
            node.setScale(0.4)
            let delay = CGFloat(order.firstIndex(of: i) ?? 0) * gap + 0.3
            addChild(node)
            // Dalda sallanıp kopar.
            node.run(.sequence([
                .group([.fadeIn(withDuration: 0.25), .scale(to: 1, duration: 0.3).withTiming(.easeOut)]),
                .repeat(.sequence([.rotate(toAngle: 0.08, duration: 0.12), .rotate(toAngle: -0.08, duration: 0.12)]), count: 2),
                .rotate(toAngle: 0, duration: 0.08)
            ]))
            fruits.append(Fruit(index: i, node: node, sprite: sprite, label: label, background: background, laneX: laneX,
                                endX: nil, startY: startY, phase: CGFloat.random(in: 0...(.pi * 2)), color: color, delay: delay))
        }
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop else { return }
        // Parmak sepetin neresine dokunduysa sepet o mesafeyi koruyarak izler.
        dragOffset = abs(p.x - basketX) < basketWidth ? basketX - p.x : 0
        targetX = p.x + (dragOffset ?? 0)
        model?.markStarted()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let offset = dragOffset, let p = touches.first?.location(in: self) else { return }
        targetX = p.x + offset
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { dragOffset = nil }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { dragOffset = nil }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        let half = basketWidth / 2
        targetX = min(max(targetX, half + 4), size.width - half - 4)
        let previousX = basketX
        basketX += (targetX - basketX) * min(1, dt * 18)
        basket?.position.x = basketX
        basket?.zRotation = max(-0.12, min(0.12, -(basketX - previousX) * 0.01))

        elapsed += dt
        for i in fruits.indices where fruits[i].alive {
            guard elapsed > fruits[i].delay + 0.55 else { continue }
            let f = fruits[i]
            let t = elapsed - f.delay - 0.55
            f.node.position.y -= fallSpeed * min(1, 0.4 + t * 1.2) * dt
            let endX = f.endX ?? chooseEnd(for: i)
            let progress = max(0, min(1, (f.startY - f.node.position.y) / max(1, f.startY - rimY)))
            let eased = progress * progress * (3 - 2 * progress)
            f.node.position.x = f.laneX + (endX - f.laneX) * eased + sin(t * 2 + f.phase) * 6
            f.sprite.zRotation = sin(t * 3 + f.phase) * 0.15

            let bottom = f.node.position.y - f.sprite.size.height / 2
            if bottom < rimY, bottom > rimY - 24, abs(f.node.position.x - basketX) < half - 6 {
                caught(i)
            } else if bottom < groundY + 2 {
                dropped(i)
            }
        }
    }

    /// Meyve, düşmeye başladığı anda sepetin durduğu yerden uzağa iner:
    /// sepet yerinde bekleyerek hiçbir meyveyi kendiliğinden yakalayamaz.
    private func chooseEnd(for i: Int) -> CGFloat {
        let margin = basketWidth / 2 + 10
        let candidates = stride(from: margin, through: size.width - margin, by: 8)
            .filter { abs($0 - basketX) > basketWidth * 0.9 && abs($0 - fruits[i].laneX) < size.width * 0.55 }
        let x = candidates.randomElement() ?? (basketX < size.width / 2 ? size.width - margin : margin)
        fruits[i].endX = x
        return x
    }

    // MARK: Sonuç

    private func caught(_ i: Int) {
        fruits[i].alive = false
        let f = fruits[i]
        f.node.zPosition = 15
        f.node.run(.sequence([.group([.moveBy(x: basketX - f.node.position.x, y: -22, duration: 0.18), .scale(to: 0.85, duration: 0.18)]), .wait(forDuration: 0.8), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        basket?.run(.sequence([.scaleY(to: 0.9, duration: 0.07), .scaleY(to: 1, duration: 0.15)]))
        impact(.medium, intensity: 0.8)
        guard let model, model.phase == .aiming, let q = model.current else { return }
        model.markStarted()
        model.hit(target: f.index)
        let point = CGPoint(x: basketX, y: rimY + 10)
        if f.index == q.answerIndex {
            markCorrect(f.label, background: f.background)
            showPointsIfCorrect(at: CGPoint(x: point.x, y: point.y + 60))
            confetti(at: point)
            for k in fruits.indices where fruits[k].alive {
                fruits[k].alive = false
                fruits[k].node.run(.sequence([.group([.fadeOut(withDuration: 0.3), .scale(to: 0.5, duration: 0.3)]), .removeFromParent()]))
            }
        } else {
            markWrong(f.label, background: f.background)
            revealAnswer()
        }
    }

    private func dropped(_ i: Int) {
        fruits[i].alive = false
        let f = fruits[i]
        let point = CGPoint(x: f.node.position.x, y: groundY + 4)
        splinters(at: point, color: UIColor(hex: f.color), count: 8, spread: 40)
        f.sprite.run(.group([.scaleX(to: 1.3, duration: 0.1), .scaleY(to: 0.6, duration: 0.1)]))
        f.node.run(.sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.4), .removeFromParent()]))
        guard let model, model.phase == .aiming, f.index == model.current?.answerIndex else { return }
        model.timedOut()
        markCorrect(f.label, background: f.background, pulses: 3)
    }

    private func revealAnswer() {
        guard let q = model?.current, let f = fruits.first(where: { $0.index == q.answerIndex }) else { return }
        markCorrect(f.label, background: f.background, pulses: 3)
    }
}
