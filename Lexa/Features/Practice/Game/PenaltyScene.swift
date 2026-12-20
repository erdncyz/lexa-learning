import SpriteKit
import UIKit

/// Penaltı: kalenin içinde üç cevap kartı asılı, önünde kaleci sağa sola gidip zıplıyor.
/// Topu kaleye doğru kaydırınca top o yöne gider; kaydırma ne kadar uzunsa o kadar yükseğe.
/// Kaydırma yolunun eğriliği topa falso verir. Top kaleciye çarparsa kurtarış (ıska) sayılır.
final class PenaltyScene: WordGameScene {
    private struct Card {
        let index: Int
        let label: SKNode
        let background: SKShapeNode
        var rect: CGRect
    }

    private var cards: [Card] = []
    private var goalRect: CGRect = .zero
    private var goalNode: SKSpriteNode?
    private var spot: CGPoint = .zero
    private var lineY: CGFloat = 0

    private var keeper: SKSpriteNode?
    private var keeperX: CGFloat = 0
    private var keeperDir: CGFloat = 1
    private var keeperSpeed: CGFloat = 70
    private var keeperHop: CGFloat = 0
    private var keeperHopVelocity: CGFloat = 0
    private var nextHop: CGFloat = 1.5
    private var keeperReachX: CGFloat?
    private var keeperSize = CGSize(width: 66, height: 72)
    private var keeperStyle = 0

    private var ball: SKSpriteNode?
    private var ballShadow: SKSpriteNode?
    private var flying = false
    private let ballSize: CGFloat = 38
    private var path: [CGPoint] = []

    override func buildScene() {
        cards = []
        // Sahne yeniden kurulurken (ör. alttaki reklam şeridi açılınca) tüm düğümler silinir;
        // kaleci de yeniden eklenmeli.
        keeper = nil
        ball = nil
        flying = false
        let w = size.width
        let goalW = min(w - 20, 380)
        let available = playTop - (bottomInset + 150)
        let goalH = min(goalW * 0.52, available * 0.5)
        goalRect = CGRect(x: (w - goalW) / 2, y: playTop - 12 - goalH, width: goalW, height: goalH)
        lineY = goalRect.minY
        spot = CGPoint(x: w / 2, y: max(bottomInset + 96, lineY - available * 0.62))

        let bg = GameArt.pitchBackground(size: size, goalLineFromTop: size.height - lineY, goalWidth: goalW)
        addSky(groundY: lineY, image: bg, cloudCount: 2)

        let goal = SKSpriteNode(texture: SKTexture(image: GameArt.goal(goalRect.size)), size: goalRect.size)
        goal.anchorPoint = .zero
        goal.position = goalRect.origin
        goal.zPosition = 2
        addChild(goal)
        goalNode = goal

        // Penaltı noktası
        let mark = SKShapeNode(ellipseOf: CGSize(width: 14, height: 6))
        mark.fillColor = .white
        mark.strokeColor = .clear
        mark.position = CGPoint(x: spot.x, y: spot.y - ballSize / 2 + 2)
        mark.zPosition = 1
        addChild(mark)

        buildRound(animated: false)
        loadBall(delay: 0.2)
    }

    override func roundChanged() {
        removeBall()
        for card in cards {
            card.label.run(.sequence([.group([.fadeOut(withDuration: 0.2), .scale(to: 0.6, duration: 0.2)]), .removeFromParent()]))
        }
        cards = []
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.28), .run { [weak self] in
            self?.buildRound(animated: true)
            self?.loadBall(delay: 0.2)
        }]))
    }

    private func buildRound(animated: Bool) {
        guard let model, let q = model.current else { return }
        let count = q.options.count
        let colW = goalRect.width / CGFloat(count)
        // Köşe yükseklikleri her soruda değişir (0 = kale ağzı, 1 = üst direk).
        let heights: [CGFloat] = [[0.3, 0.72, 0.42], [0.7, 0.32, 0.66], [0.45, 0.7, 0.28], [0.68, 0.4, 0.7]].randomElement()!
        for i in 0..<count {
            let ring = UIColor(hex: GameArt.creatureStyles[i % GameArt.creatureStyles.count].ring)
            let (label, background) = makeLabel(q.options[i], ring: ring, maxWidth: colW - 8)
            let s = labelSize(label)
            let x = goalRect.minX + colW * (CGFloat(i) + 0.5)
            let minY = goalRect.minY + s.height / 2 + 6
            let maxY = goalRect.maxY - 10 - s.height / 2
            let y = minY + (maxY - minY) * heights[i % heights.count]
            label.position = CGPoint(x: x, y: y)
            label.zPosition = 4
            addChild(label)
            if animated {
                label.setScale(0.3)
                label.alpha = 0
                label.run(.sequence([.wait(forDuration: 0.08 * Double(i)), .group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.22).withTiming(.easeOut)])]))
            }
            cards.append(Card(index: i, label: label, background: background,
                              rect: CGRect(x: x - s.width / 2, y: y - s.height / 2, width: s.width, height: s.height)))
        }

        // Kaleci: sorular ilerledikçe hızlanır.
        let level = CGFloat(model.index) / CGFloat(max(1, model.total - 1))
        keeperSpeed = 60 + level * 70
        if keeper == nil {
            keeperStyle = Int.random(in: 0..<GameArt.creatureStyles.count)
            keeperSize = CGSize(width: min(70, goalRect.width * 0.19), height: min(70, goalRect.width * 0.19) * 104 / 96)
            let k = SKSpriteNode(texture: SKTexture(image: GameArt.creature(keeperStyle)), size: keeperSize)
            k.zPosition = 6
            for side in [-1.0, 1.0] as [CGFloat] {
                let glove = SKSpriteNode(texture: SKTexture(image: GameArt.glove))
                glove.position = CGPoint(x: side * keeperSize.width * 0.55, y: keeperSize.height * 0.12)
                glove.zRotation = -side * 0.35
                glove.zPosition = 1
                k.addChild(glove)
            }
            keeperX = goalRect.midX
            addChild(k)
            keeper = k
        } else {
            keeper?.texture = SKTexture(image: GameArt.creature(keeperStyle))
            keeper?.children.filter { $0.name == "dizzy" }.forEach { $0.removeFromParent() }
        }
        keeperReachX = nil
        placeKeeper()
    }

    private var keeperRect: CGRect {
        guard let keeper else { return .zero }
        let w = keeperSize.width * 1.45
        let h = keeperSize.height * 0.92
        return CGRect(x: keeper.position.x - w / 2, y: keeper.position.y - keeperSize.height / 2, width: w, height: h)
    }

    private func placeKeeper() {
        keeper?.position = CGPoint(x: keeperX, y: lineY + keeperSize.height / 2 + 2 + keeperHop)
    }

    // MARK: Top

    private func loadBall(delay: TimeInterval) {
        removeBall()
        guard model?.phase == .aiming else { return }
        let ball = SKSpriteNode(texture: SKTexture(image: GameArt.soccerBall(ballSize)), size: CGSize(width: ballSize, height: ballSize))
        ball.position = spot
        ball.zPosition = 20
        ball.alpha = 0
        addChild(ball)
        ball.run(.sequence([.wait(forDuration: delay), .fadeIn(withDuration: 0.2)]))
        let shadow = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.25
        shadow.size = CGSize(width: ballSize * 0.9, height: 9)
        shadow.position = CGPoint(x: spot.x, y: spot.y - ballSize / 2)
        shadow.zPosition = 19
        addChild(shadow)
        self.ball = ball
        self.ballShadow = shadow
        flying = false
    }

    private func removeBall() {
        ball?.removeFromParent()
        ballShadow?.removeFromParent()
        ball = nil
        ballShadow = nil
        flying = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < lineY - 10, !flying, ball != nil,
              model?.phase == .aiming else { return }
        path = [p]
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !path.isEmpty, let p = touches.first?.location(in: self) else { return }
        path.append(p)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { path = [] }
        guard let first = path.first, let p = touches.first?.location(in: self) else { return }
        path.append(p)
        let v = CGVector(dx: p.x - first.x, dy: p.y - first.y)
        guard v.dy > 40 else { return }
        shoot(swipe: v, curve: curvature(from: first, to: p))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { path = [] }

    /// Kaydırma yolunun düz çizgiden en büyük sapması (işaretli).
    private func curvature(from a: CGPoint, to b: CGPoint) -> CGFloat {
        let d = max(1, a.distance(to: b))
        var best: CGFloat = 0
        for p in path {
            let cross = ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / d
            if abs(cross) > abs(best) { best = cross }
        }
        return best
    }

    private func shoot(swipe v: CGVector, curve: CGFloat) {
        guard let ball, let model, model.phase == .aiming else { return }
        model.shotFired()
        flying = true
        // Uzunluk yüksekliği belirler: kısa kaydırma yerden, uzun kaydırma üst köşeye.
        let length = min(hypot(v.dx, v.dy), 360)
        let t = max(0, min(1.15, (length - 50) / 250))
        let aimY = goalRect.minY + 8 + goalRect.height * t
        let aimX = spot.x + v.dx / v.dy * (aimY - spot.y)
        let end = CGPoint(x: aimX, y: aimY)
        // Falso: top yolda kavis çizer ve hedefe biraz kayarak varır.
        let bend = max(-80, min(80, -curve * 1.3))
        let dir = CGVector(dx: end.x - spot.x, dy: end.y - spot.y)
        let len = max(1, hypot(dir.dx, dir.dy))
        let perp = CGVector(dx: -dir.dy / len, dy: dir.dx / len)
        let finalEnd = CGPoint(x: end.x - perp.dx * bend * 0.25, y: end.y)
        let control = CGPoint(x: (spot.x + finalEnd.x) / 2 + perp.dx * bend, y: (spot.y + finalEnd.y) / 2 + perp.dy * bend)
        let duration: CGFloat = 0.55
        // Kaleci topa doğru atlar (sınırlı tepki).
        keeperReachX = finalEnd.x
        if aimY > lineY + keeperSize.height * 0.9, keeperHop == 0 { keeperHopVelocity = 330 }

        let start = spot
        ball.run(.sequence([
            .customAction(withDuration: duration) { node, elapsed in
                let s = elapsed / duration
                let e = 1 - (1 - s) * (1 - s) * 0.6 - 0.4 * (1 - s)  // önce hızlı, sona doğru yavaşlar
                let u = 1 - e
                node.position = CGPoint(x: u * u * start.x + 2 * u * e * control.x + e * e * finalEnd.x,
                                        y: u * u * start.y + 2 * u * e * control.y + e * e * finalEnd.y)
                node.setScale(1 - 0.48 * e)
                node.zRotation = -e * 9
            },
            .run { [weak self] in self?.arrive(at: finalEnd) }
        ]))
        ballShadow?.run(.group([.move(to: CGPoint(x: finalEnd.x, y: lineY + 2), duration: duration), .scale(to: 0.5, duration: duration), .fadeAlpha(to: 0.1, duration: duration)]))
        impact(.heavy, intensity: 0.7)
    }

    private func arrive(at point: CGPoint) {
        guard let ball, let model, model.phase == .aiming, let q = model.current else { return }
        let r = ballSize * 0.26
        let hitRect = point
        if keeperRect.insetBy(dx: -r * 0.5, dy: -r * 0.5).contains(hitRect) {
            saved(ball)
            return
        }
        if let card = cards.first(where: { $0.rect.insetBy(dx: -r, dy: -r).contains(point) }) {
            flying = false
            model.hit(target: card.index)
            goalNode?.run(.sequence([.scaleY(to: 1.02, duration: 0.06), .scaleY(to: 1, duration: 0.15)]))
            ball.run(.sequence([.moveBy(x: 0, y: -8, duration: 0.15), .wait(forDuration: 0.6), .fadeOut(withDuration: 0.3)]))
            if card.index == q.answerIndex {
                markCorrect(card.label, background: card.background)
                showPointsIfCorrect(at: CGPoint(x: point.x, y: point.y + 30))
                confetti(at: point)
                impact(.heavy, intensity: 1)
            } else {
                markWrong(card.label, background: card.background)
                revealAnswer()
            }
            return
        }
        // Boş köşe ya da kale dışı.
        let inGoal = goalRect.insetBy(dx: 6, dy: 0).contains(point) && point.y < goalRect.maxY - 6
        floatingText(inGoal ? L10n.text("Boş köşe!") : L10n.text("Dışarı!"), at: CGPoint(x: min(max(point.x, 70), size.width - 70), y: point.y), color: UIColor(hex: 0xD9701A))
        if inGoal {
            goalNode?.run(.sequence([.scaleY(to: 1.02, duration: 0.06), .scaleY(to: 1, duration: 0.15)]))
            ball.run(.sequence([.moveBy(x: 0, y: -10, duration: 0.2), .fadeOut(withDuration: 0.25)]))
        } else {
            ball.run(.group([.moveBy(x: (point.x - spot.x) * 0.3, y: 80, duration: 0.4), .scale(to: 0.3, duration: 0.4), .fadeOut(withDuration: 0.4)]))
        }
        missed()
    }

    private func saved(_ ball: SKSpriteNode) {
        floatingText(L10n.text("Kurtardı!"), at: CGPoint(x: keeper?.position.x ?? size.width / 2, y: lineY + keeperSize.height + 20), color: UIColor(hex: 0xD9701A))
        ball.removeAllActions()
        ball.run(.group([.moveBy(x: CGFloat.random(in: -90...90), y: -140, duration: 0.5).withTiming(.easeOut), .scale(to: 0.8, duration: 0.5), .rotate(byAngle: 6, duration: 0.5), .sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.2)])]))
        if let keeper { poof(at: keeper.position, count: 6, spread: 26) }
        impact(.rigid, intensity: 1)
        missed()
    }

    private func missed() {
        flying = false
        guard let model else { return }
        if model.missed() {
            run(.sequence([.wait(forDuration: 0.7), .run { [weak self] in self?.loadBall(delay: 0) }]))
        } else {
            revealAnswer()
        }
    }

    private func revealAnswer() {
        guard let q = model?.current, let card = cards.first(where: { $0.index == q.answerIndex }) else { return }
        markCorrect(card.label, background: card.background, pulses: 3)
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        guard keeper != nil else { return }
        let half = keeperSize.width * 0.7
        let minX = goalRect.minX + half, maxX = goalRect.maxX - half
        if let reach = keeperReachX {
            // Şut sırasında topa doğru, sınırlı hızla.
            let step = min(abs(reach - keeperX), keeperSpeed * 1.4 * dt)
            keeperX += reach > keeperX ? step : -step
            if !flying { keeperReachX = nil }
        } else {
            keeperX += keeperDir * keeperSpeed * dt
            if keeperX > maxX { keeperX = maxX; keeperDir = -1 }
            if keeperX < minX { keeperX = minX; keeperDir = 1 }
            nextHop -= dt
            if nextHop <= 0, keeperHop == 0 {
                keeperHopVelocity = CGFloat.random(in: 240...320)
                nextHop = CGFloat.random(in: 1.4...3)
            }
        }
        keeperX = min(max(keeperX, minX), maxX)
        if keeperHop > 0 || keeperHopVelocity > 0 {
            keeperHopVelocity -= 900 * dt
            keeperHop = max(0, keeperHop + keeperHopVelocity * dt)
            if keeperHop == 0 { keeperHopVelocity = 0 }
        }
        placeKeeper()
    }
}
