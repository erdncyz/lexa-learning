import SpriteKit
import UIKit

/// Basket atışı: top parmakla yukarı fırlatılır, birlikte sağa sola kayan üç potadan
/// doğru cevabın potasına atılır. Top çıkarken çembere değmez; inerken çemberin
/// iki ucuna çarpıp sekebilir. Çemberin içinden aşağı geçmek o potaya atış sayılır.
final class BasketballScene: WordGameScene {
    private struct Hoop {
        let index: Int
        let board: SKSpriteNode
        let rim: SKSpriteNode
        let label: SKNode
        let background: SKShapeNode
        let baseX: CGFloat
        let rimY: CGFloat
    }

    private var hoops: [Hoop] = []
    private var hoopTime: CGFloat = 0
    private var amplitude: CGFloat = 0
    private var hoopSpeed: CGFloat = 0
    private var rimWidth: CGFloat = 64
    private var boardSize = CGSize(width: 96, height: 64)

    private var ball: SKSpriteNode?
    private var shadow: SKSpriteNode?
    private var velocity: CGVector = .zero
    private var flying = false
    private var shotResolved = false
    private var flightTime: CGFloat = 0
    private var home: CGPoint = .zero
    private var floorY: CGFloat = 0
    private let ballRadius: CGFloat = 17
    private let gravity: CGFloat = 1500
    private var dots: [SKSpriteNode] = []
    private var touchStart: CGPoint?

    // MARK: Kurulum

    override func buildScene() {
        hoops = []
        dots = []
        ball = nil
        flying = false
        floorY = bottomInset + 70
        home = CGPoint(x: size.width / 2, y: floorY + 56)
        addSky(groundY: floorY, image: GameArt.courtBackground(size: size, floorFromTop: size.height - floorY), cloudCount: 3)

        for i in 0..<16 {
            let dot = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
            let s = 11 - CGFloat(i) * 0.35
            dot.size = CGSize(width: s, height: s)
            dot.alpha = 0
            dot.zPosition = 20
            let rim = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
            rim.size = CGSize(width: s + 3, height: s + 3)
            rim.color = UIColor(hex: 0x1D2230)
            rim.colorBlendFactor = 1
            rim.alpha = 0.35
            rim.zPosition = -0.1
            dot.addChild(rim)
            addChild(dot)
            dots.append(dot)
        }
        buildHoops(animated: false)
        if model?.phase == .aiming { loadBall(delay: 0.2) }
    }

    override func roundChanged() {
        removeBall()
        hideDots()
        for hoop in hoops {
            for node in [hoop.board, hoop.rim, hoop.label] {
                node.run(.sequence([.group([.fadeOut(withDuration: 0.22), .scale(to: 0.8, duration: 0.22)]), .removeFromParent()]))
            }
        }
        hoops = []
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.28), .run { [weak self] in
            self?.buildHoops(animated: true)
            self?.loadBall(delay: 0.3)
        }]))
    }

    private func buildHoops(animated: Bool) {
        guard let model, let q = model.current else { return }
        let w = size.width
        let count = q.options.count
        let spacing = w / CGFloat(count)
        boardSize = CGSize(width: min(100, spacing - 22), height: min(66, (spacing - 22) * 0.66))
        rimWidth = boardSize.width * 0.66
        let labelMax = spacing - 8
        // Pano + etiket üstte HUD'a değmesin.
        let rimTop = playTop - 14 - 58 - 6 - boardSize.height * 0.82
        let offsets: [CGFloat] = [[0, 46, 22], [36, 0, 44], [20, 50, 0], [44, 10, 30]].randomElement()!
        // Sorular ilerledikçe potalar daha çok ve daha hızlı kayar.
        let level = CGFloat(model.index) / CGFloat(max(1, model.total - 1))
        amplitude = min(spacing / 2 - boardSize.width / 2 + 10, 8 + level * 26)
        hoopSpeed = 1.1 + level * 0.9
        hoopTime = CGFloat.random(in: 0...(.pi * 2))

        for i in 0..<count {
            let x = spacing * (CGFloat(i) + 0.5)
            let rimY = max(home.y + 200, rimTop - offsets[i % offsets.count])
            let board = SKSpriteNode(texture: SKTexture(image: GameArt.backboard(boardSize)), size: boardSize)
            board.position = CGPoint(x: x, y: rimY + boardSize.height * 0.36)
            board.zPosition = 2
            addChild(board)

            let rimImage = GameArt.hoop(width: rimWidth)
            let rim = SKSpriteNode(texture: SKTexture(image: rimImage), size: rimImage.size)
            rim.anchorPoint = CGPoint(x: 0.5, y: 1 - (rimWidth * 0.1 + 2) / rimImage.size.height)
            rim.position = CGPoint(x: x, y: rimY)
            rim.zPosition = 12
            addChild(rim)

            let ring = UIColor(hex: GameArt.creatureStyles[i % GameArt.creatureStyles.count].ring)
            let (label, background) = makeLabel(q.options[i], ring: ring, maxWidth: labelMax)
            label.position = CGPoint(x: x, y: board.position.y + boardSize.height / 2 + labelSize(label).height / 2 + 6)
            label.zPosition = 30
            addChild(label)

            if animated {
                for (k, node) in [board, rim, label].enumerated() {
                    node.alpha = 0
                    node.setScale(0.6)
                    node.run(.sequence([.wait(forDuration: 0.06 * Double(i) + 0.04 * Double(k)),
                                        .group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.25).withTiming(.easeOut)])]))
                }
            }
            hoops.append(Hoop(index: i, board: board, rim: rim, label: label, background: background, baseX: x, rimY: rimY))
        }
        placeHoops()
    }

    private func hoopX(_ hoop: Hoop) -> CGFloat {
        hoop.baseX + amplitude * sin(hoopTime * hoopSpeed)
    }

    private func placeHoops() {
        for hoop in hoops {
            let x = hoopX(hoop)
            hoop.board.position.x = x
            hoop.rim.position.x = x
            hoop.label.position.x = clampedLabelX(x, label: hoop.label)
        }
    }

    // MARK: Top

    private func loadBall(delay: TimeInterval) {
        removeBall()
        guard model?.phase == .aiming else { return }
        let ball = SKSpriteNode(texture: SKTexture(image: GameArt.basketball(ballRadius * 2)), size: CGSize(width: ballRadius * 2, height: ballRadius * 2))
        ball.position = home
        ball.zPosition = 15
        ball.alpha = 0
        ball.setScale(0.5)
        addChild(ball)
        ball.run(.sequence([.wait(forDuration: delay), .group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.25).withTiming(.easeOut)]),
                            .repeatForever(.sequence([.moveBy(x: 0, y: 5, duration: 0.5).withTiming(.easeInEaseOut), .moveBy(x: 0, y: -5, duration: 0.5).withTiming(.easeInEaseOut)]))]))
        let shadow = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.22
        shadow.size = CGSize(width: ballRadius * 2, height: 8)
        shadow.position = CGPoint(x: home.x, y: floorY + 18)
        shadow.zPosition = 1
        addChild(shadow)
        self.ball = ball
        self.shadow = shadow
        flying = false
        shotResolved = false
    }

    private func removeBall() {
        ball?.removeFromParent()
        shadow?.removeFromParent()
        ball = nil
        shadow = nil
        flying = false
    }

    /// Sürükleme vektöründen fırlatma hızı: uzunluk yüksekliği, yön tepe noktasını belirler.
    private func launchVelocity(for drag: CGVector) -> CGVector? {
        guard drag.dy > 24 else { return nil }
        let length = min(hypot(drag.dx, drag.dy), 280)
        let lowest = (hoops.map(\.rimY).min() ?? home.y + 200) - home.y
        let minH = lowest * 0.75
        let maxH = playTop - 8 - home.y
        let t = max(0, min(1, (length - 30) / 230))
        let apex = minH + (maxH - minH) * t
        let vy = sqrt(2 * gravity * apex)
        // Tepe noktası sürükleme doğrultusunda: x_tepe = x + (dx/dy)·H
        let vx = drag.dx / drag.dy * vy * 0.5
        return CGVector(dx: max(-700, min(700, vx)), dy: vy)
    }

    private func fire(_ v: CGVector) {
        guard let ball, let model, model.phase == .aiming else { return }
        ball.removeAllActions()
        ball.position = home
        ball.setScale(1)
        model.shotFired()
        velocity = v
        flying = true
        flightTime = 0
        hideDots()
        impact(.medium, intensity: 0.6)
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop, !flying, ball != nil,
              model?.phase == .aiming else { return }
        touchStart = p
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let start = touchStart, let p = touches.first?.location(in: self) else { return }
        let drag = CGVector(dx: p.x - start.x, dy: p.y - start.y)
        if let v = launchVelocity(for: drag) { showDots(v) } else { hideDots() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { touchStart = nil }
        guard let start = touchStart, let p = touches.first?.location(in: self) else { return }
        if let v = launchVelocity(for: CGVector(dx: p.x - start.x, dy: p.y - start.y)) { fire(v) } else { hideDots() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = nil
        hideDots()
    }

    /// Yalnız yükselişin ilk kısmı gösterilir; gerisini oyuncu kestirir.
    private func showDots(_ v: CGVector) {
        let apexTime = v.dy / gravity
        for (i, dot) in dots.enumerated() {
            let t = apexTime * 0.85 * CGFloat(i + 1) / CGFloat(dots.count)
            dot.position = CGPoint(x: home.x + v.dx * t, y: home.y + v.dy * t - gravity * t * t / 2)
            dot.alpha = 0.95 - CGFloat(i) * 0.04
        }
    }

    private func hideDots() {
        for dot in dots { dot.alpha = 0 }
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        hoopTime += dt
        placeHoops()
        guard flying, let ball else { return }
        flightTime += dt
        let previous = ball.position
        velocity.dy -= gravity * dt
        var p = CGPoint(x: previous.x + velocity.dx * dt, y: previous.y + velocity.dy * dt)
        ball.zRotation -= velocity.dx * dt * 0.02 + 0.08
        // Uzaklaştıkça küçülür (derinlik hissi).
        let height = max(0, p.y - home.y)
        let scale = max(0.72, 1 - height / 900)
        ball.setScale(scale)
        let r = ballRadius * scale
        shadow?.position.x = p.x
        shadow?.alpha = max(0.05, 0.22 - height / 1600)

        if velocity.dy < 0 {
            for hoop in hoops {
                let cx = hoopX(hoop)
                // Çemberin iki ucu sekme noktası.
                for edge in [cx - rimWidth / 2, cx + rimWidth / 2] {
                    let e = CGPoint(x: edge, y: hoop.rimY)
                    let d = p.distance(to: e)
                    if d < r + 3, d > 0.01 {
                        let n = CGVector(dx: (p.x - e.x) / d, dy: (p.y - e.y) / d)
                        let vn = velocity.dx * n.dx + velocity.dy * n.dy
                        if vn < 0 {
                            velocity.dx -= 1.6 * vn * n.dx
                            velocity.dy -= 1.6 * vn * n.dy
                            p = CGPoint(x: e.x + n.dx * (r + 3.5), y: e.y + n.dy * (r + 3.5))
                            impact(.light, intensity: 0.5)
                        }
                    }
                }
                // Çemberin içinden aşağı geçti mi?
                if !shotResolved, previous.y >= hoop.rimY, p.y < hoop.rimY, abs(p.x - cx) < rimWidth / 2 - r * 0.35 {
                    scored(hoop, ball: ball)
                }
            }
        }
        ball.position = p

        if p.y < home.y - 30 || p.x < -60 || p.x > size.width + 60 || flightTime > 5 {
            endShot()
        }
    }

    private func endShot() {
        guard flying else { return }
        flying = false
        let ball = self.ball
        ball?.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
        shadow?.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
        self.ball = nil
        self.shadow = nil
        guard !shotResolved, let model, model.phase == .aiming else { return }
        shotResolved = true
        if model.missed() {
            loadBall(delay: 0.45)
        } else {
            revealAnswer()
        }
    }

    // MARK: Sonuç

    private func scored(_ hoop: Hoop, ball: SKSpriteNode) {
        shotResolved = true
        ball.zPosition = 8
        velocity.dx *= 0.3
        velocity.dy = min(velocity.dy, -180)
        hoop.rim.run(.sequence([.scaleY(to: 1.12, duration: 0.08), .scaleY(to: 1, duration: 0.18)]))
        guard let model, model.phase == .aiming, let q = model.current else { return }
        model.hit(target: hoop.index)
        let center = CGPoint(x: hoopX(hoop), y: hoop.rimY)
        if hoop.index == q.answerIndex {
            markCorrect(hoop.label, background: hoop.background)
            showPointsIfCorrect(at: CGPoint(x: center.x, y: center.y + boardSize.height))
            confetti(at: center)
            impact(.heavy, intensity: 0.9)
        } else {
            markWrong(hoop.label, background: hoop.background)
            hoop.board.run(shake())
            revealAnswer()
        }
    }

    private func revealAnswer() {
        guard let q = model?.current, let hoop = hoops.first(where: { $0.index == q.answerIndex }) else { return }
        markCorrect(hoop.label, background: hoop.background, pulses: 3)
    }
}
