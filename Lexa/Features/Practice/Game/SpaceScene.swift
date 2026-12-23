import SpriteKit
import UIKit

/// Uzay Görevi: göktaşları Dünya'ya iner. Roket parmakla sağa sola kayar, parmak kalkınca ateş eder.
/// Boşa giden atış ceza getirmez ama doğru göktaşı Dünya'ya ulaşırsa bir can gider.
final class SpaceScene: WordGameScene {
    private struct Meteor {
        let index: Int
        let style: Int
        let node: SKNode
        let rock: SKSpriteNode
        let label: SKNode
        let background: SKShapeNode
        let laneX: CGFloat
        let halfWidth: CGFloat
        let radius: CGFloat
        let speed: CGFloat
        let phase: CGFloat
        var delay: CGFloat
        var alive = true
    }

    private var meteors: [Meteor] = []
    private var bolts: [SKSpriteNode] = []
    private var stars: [(node: SKSpriteNode, speed: CGFloat)] = []
    private var elapsed: CGFloat = 0
    private var earthY: CGFloat = 0

    private let rocket = SKNode()
    private let sight = SKShapeNode()
    private var rocketX: CGFloat = 0
    private var targetX: CGFloat = 0
    private var dragOffset: CGFloat = 0
    private var isAiming = false
    /// Parmak kalktı ama roket henüz hedefin altına varmadı: varınca ateşler.
    private var isFireQueued = false
    private var cooldown: CGFloat = 0

    private var rocketY: CGFloat { earthY + 44 }

    // MARK: Kurulum

    override func buildScene() {
        meteors = []
        bolts = []
        stars = []
        isAiming = false
        isFireQueued = false
        earthY = max(64, bottomInset + 44)
        backgroundColor = UIColor(hex: 0x141438)
        addBackdrop(GameArt.spaceBackground(size: size, earth: size.height - earthY))

        let planet = addSprite(GameArt.ringedPlanet, at: CGPoint(x: size.width * 0.83, y: playTop + 34), z: -16)
        planet.run(Self.bob(7, duration: 4))
        // Ay göktaşlarıyla karışmasın: gezegen gibi, oyun alanının üstünde durur.
        let moon = addSprite(GameArt.moon, at: CGPoint(x: size.width * 0.1, y: playTop + 44), z: -16)
        moon.setScale(0.85)
        moon.run(Self.bob(-6, duration: 5))
        let satellite = addSprite(GameArt.satellite, at: CGPoint(x: -60, y: earthY + 190), z: -14)
        satellite.setScale(0.6)
        satellite.zRotation = 0.25
        satellite.run(.repeatForever(.sequence([.moveBy(x: size.width + 140, y: 70, duration: 24), .wait(forDuration: 3), .moveBy(x: -size.width - 140, y: -70, duration: 0)])))
        addStars()
        addRocket()
        spawnMeteors()
    }

    /// İki derinlikte aşağı akan yıldızlar: roket yukarı uçuyormuş gibi görünür.
    private func addStars() {
        for i in 0..<34 {
            let near = i.isMultiple(of: 4)
            let star = addSprite(near ? GameArt.sparkle : GameArt.softDot, at: CGPoint(x: .random(in: 0...size.width), y: .random(in: earthY...size.height)), z: -13)
            let side: CGFloat = near ? .random(in: 9...15) : .random(in: 3...6)
            star.size = CGSize(width: side, height: side)
            star.alpha = near ? 0.85 : 0.6
            star.run(.repeatForever(.sequence([.fadeAlpha(to: 0.25, duration: .random(in: 0.8...2)), .fadeAlpha(to: near ? 0.95 : 0.7, duration: .random(in: 0.8...2))])))
            stars.append((star, near ? 26 : 12))
        }
    }

    private func addRocket() {
        rocket.removeAllChildren()
        rocketX = size.width / 2
        targetX = rocketX
        rocket.position = CGPoint(x: rocketX, y: rocketY)
        rocket.zPosition = 20
        addChild(rocket)
        let flame = addSprite(GameArt.rocketFlame, to: rocket, at: CGPoint(x: 0, y: -41), z: 0, anchor: CGPoint(x: 0.5, y: 1))
        flame.run(.repeatForever(.sequence([.group([.scaleY(to: 0.7, duration: 0.07), .scaleX(to: 1.08, duration: 0.07)]), .group([.scaleY(to: 1.1, duration: 0.08), .scaleX(to: 0.92, duration: 0.08)])])))
        addSprite(GameArt.rocket, to: rocket, z: 1).size = CGSize(width: 68, height: 93)
        let smoke = makeEmitter(GameArt.softDot, rate: 26, lifetime: 0.6, speed: 70, angle: -.pi / 2, spread: 0.4, scale: 0.28, scaleSpeed: -0.3, alpha: 0.5, alphaSpeed: -0.8, color: UIColor(hex: 0xFFB36B), additive: true)
        smoke.position = CGPoint(x: 0, y: -66)
        smoke.targetNode = self
        smoke.zPosition = -1
        rocket.addChild(smoke)

        sight.removeFromParent()
        sight.strokeColor = UIColor(hex: 0x7FF3FF)
        sight.lineWidth = 2
        sight.lineCap = .round
        sight.zPosition = 6
        sight.alpha = 0
        addChild(sight)
    }

    // MARK: Sorular

    override func roundChanged() {
        // Cevap gösterilirken durdurulan taşlar da (alive == false) kaldırılır.
        for m in meteors where m.node.parent != nil { vanish(m) }
        meteors = []
        bolts.forEach { $0.removeFromParent() }
        bolts = []
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.spawnMeteors() }]))
    }

    private func spawnMeteors() {
        guard let model, let q = model.current, meteors.isEmpty else { return }
        elapsed = 0
        let count = q.options.count
        let lane = size.width / CGFloat(count)
        let diameter = min(66, lane * 0.52)
        let distance = playTop + 20 - earthY
        // İlk soruda oyuncu kontrolleri tanısın diye taşlar daha ağır iner.
        let duration = model.index == 0 ? 17 : 14 - difficulty * 5
        let styles = Array(GameArt.meteorStyles.indices).shuffled()
        let order = Array(0..<count).shuffled()
        for i in 0..<count {
            let style = styles[i % styles.count]
            let node = SKNode()
            // Alev, taş görünmeye başlayınca yanar.
            let trail = makeEmitter(GameArt.emberTrail, rate: 0, lifetime: 0.7, speed: 60, angle: .pi / 2, spread: 0.35, scale: diameter / 62, scaleSpeed: -0.9, alpha: 0.7, alphaSpeed: -0.9, additive: true)
            trail.position = CGPoint(x: 0, y: diameter * 0.2)
            trail.targetNode = self
            trail.zPosition = -1
            node.addChild(trail)
            let rock = addSprite(GameArt.meteor(style), to: node, z: 1)
            rock.size = CGSize(width: diameter, height: diameter)
            rock.run(.repeatForever(.rotate(byAngle: Bool.random() ? 1.2 : -1.2, duration: 3)))
            addSprite(GameArt.meteorShade, to: node, z: 2).size = rock.size
            let (label, background) = makeLabel(q.options[i], ring: UIColor(hex: GameArt.meteorStyles[style].ring), maxWidth: min(230, lane - 14), boost: labelBoost)
            let box = labelSize(label)
            label.position = CGPoint(x: 0, y: -diameter / 2 - box.height / 2 - 3)
            label.zPosition = 3
            node.addChild(label)
            let x = lane * (CGFloat(i) + 0.5)
            node.position = CGPoint(x: x, y: playTop + 20)
            node.zPosition = 10
            node.alpha = 0
            node.setScale(0.5)
            addChild(node)
            let delay = CGFloat(order[i]) * max(0.4, 1.0 - difficulty * 0.5)
            node.run(.sequence([.wait(forDuration: delay), .run { trail.particleBirthRate = 34 }, .group([.fadeIn(withDuration: 0.35), .scale(to: 1, duration: 0.4).withTiming(.easeOut)])]))
            meteors.append(Meteor(index: i, style: style, node: node, rock: rock, label: label, background: background, laneX: x,
                                  halfWidth: max(diameter, box.width) / 2, radius: diameter / 2, speed: distance / duration * CGFloat.random(in: 0.94...1.08),
                                  phase: .random(in: 0...6), delay: delay))
        }
    }

    private func vanish(_ m: Meteor) {
        // Sırası gelmemiş taş, kaldırılırken yeniden belirmesin.
        m.node.removeAllActions()
        extinguish(m)
        m.node.run(.sequence([.group([.fadeOut(withDuration: 0.25), .scale(to: 0.5, duration: 0.25)]), .removeFromParent()]))
    }

    /// Alevin kıvılcımları sahneye çizilir: taşla birlikte silinirse son hâlleriyle havada asılı kalır.
    /// Bu yüzden alev taştan ayrılıp kendi kendine söner.
    private func extinguish(_ m: Meteor) {
        for case let trail as SKEmitterNode in m.node.children {
            trail.move(toParent: self)
            trail.zPosition = 9
            trail.particleBirthRate = 0
            trail.run(.sequence([.wait(forDuration: 1.1), .removeFromParent()]))
        }
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop, model?.phase == .aiming else { return }
        // Rokete dokunup sürüklerken parmağın altında kalması için mesafe korunur; başka yere dokununca oraya gider.
        dragOffset = abs(p.x - rocketX) < 44 && p.y < rocketY + 90 ? rocketX - p.x : 0
        targetX = p.x + dragOffset
        isAiming = true
        isFireQueued = false
        model?.markStarted()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isAiming, let p = touches.first?.location(in: self) else { return }
        targetX = p.x + dragOffset
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isAiming else { return }
        isAiming = false
        isFireQueued = true
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { isAiming = false }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        for star in stars {
            star.node.position.y -= star.speed * dt
            if star.node.position.y < earthY - 20 { star.node.position = CGPoint(x: .random(in: 0...size.width), y: size.height + 10) }
        }
        moveRocket(dt)
        moveMeteors(dt)
        moveBolts(dt)
        updateSight()
    }

    private func moveRocket(_ dt: CGFloat) {
        targetX = min(max(targetX, 30), size.width - 30)
        let previous = rocketX
        rocketX += (targetX - rocketX) * min(1, dt * 14)
        rocket.position.x = rocketX
        rocket.zRotation = max(-0.3, min(0.3, -(rocketX - previous) * 0.035))
        cooldown = max(0, cooldown - dt)
        if isFireQueued, abs(targetX - rocketX) < 5, cooldown == 0 {
            isFireQueued = false
            fire()
        }
    }

    private func moveMeteors(_ dt: CGFloat) {
        elapsed += dt
        for i in meteors.indices where meteors[i].alive && elapsed > meteors[i].delay + 0.3 {
            let m = meteors[i]
            m.node.position.y -= m.speed * dt
            m.node.position.x = m.laneX + sin(elapsed * 1.1 + m.phase) * 4
            // Etiketin altı Dünya'nın kalkanına değince iniş biter.
            if m.node.position.y - m.radius - labelSize(m.label).height < earthY + 6 { landed(i) }
        }
    }

    private func moveBolts(_ dt: CGFloat) {
        for bolt in bolts {
            bolt.position.y += 980 * dt
            if let i = meteors.firstIndex(where: { isHit($0, by: bolt.position) }) {
                remove(bolt)
                struck(i, at: bolt.position)
            } else if bolt.position.y > size.height - 200 {
                remove(bolt)
            }
        }
    }

    private func remove(_ bolt: SKSpriteNode) {
        bolt.removeFromParent()
        bolts.removeAll { $0 === bolt }
    }

    private func isHit(_ m: Meteor, by p: CGPoint) -> Bool {
        guard m.alive, m.node.alpha > 0.5, abs(p.x - m.node.position.x) < m.halfWidth else { return false }
        let bottom = m.node.position.y - m.radius - labelSize(m.label).height
        return p.y + 20 > bottom && p.y < m.node.position.y + m.radius
    }

    /// Nişan çizgisi: roketin üstündeki ilk göktaşına kadar uzanır.
    private func updateSight() {
        guard isAiming, model?.phase == .aiming else {
            sight.alpha = max(0, sight.alpha - 0.12)
            return
        }
        sight.alpha = min(0.75, sight.alpha + 0.12)
        let start = rocketY + 52
        let blocker = meteors.filter { $0.alive && abs(rocketX - $0.node.position.x) < $0.halfWidth }
            .map { $0.node.position.y - $0.radius - labelSize($0.label).height }.min()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rocketX, y: start))
        path.addLine(to: CGPoint(x: rocketX, y: max(start + 1, (blocker ?? playTop) - 6)))
        sight.path = path.copy(dashingWithPhase: 0, lengths: [2, 10])
    }

    // MARK: Atış ve sonuç

    private func fire() {
        guard model?.phase == .aiming else { return }
        cooldown = 0.3
        let bolt = addSprite(GameArt.laserBolt, at: CGPoint(x: rocketX, y: rocketY + 62), z: 9)
        bolt.blendMode = .add
        bolts.append(bolt)
        impact(.light, intensity: 0.7)
        rocket.run(.sequence([.moveBy(x: 0, y: -7, duration: 0.05), .moveBy(x: 0, y: 7, duration: 0.14)]))
        ripple(at: CGPoint(x: rocketX, y: rocketY + 50), color: UIColor(hex: 0x7FF3FF), from: 6, to: 46, duration: 0.25)
    }

    private func struck(_ i: Int, at point: CGPoint) {
        guard let model, let q = model.current, model.phase == .aiming else { return }
        meteors[i].alive = false
        let m = meteors[i]
        model.hit(target: m.index)
        if m.index == q.answerIndex {
            explode(m)
            // Doğru cevap patlamadan sonra yeşil kartta kalır.
            m.label.move(toParent: self)
            m.label.zPosition = 30
            markCorrect(m.label, background: m.background, pulses: 2)
            m.label.run(.sequence([.wait(forDuration: 1.35), .fadeOut(withDuration: 0.3), .removeFromParent()]))
            extinguish(m)
            m.node.removeFromParent()
            showPointsIfCorrect(at: CGPoint(x: m.node.position.x, y: m.node.position.y + 20))
            confetti(at: m.node.position)
            for k in meteors.indices where meteors[k].alive {
                meteors[k].alive = false
                vanish(meteors[k])
            }
        } else {
            markWrong(m.label, background: m.background)
            m.rock.run(.sequence([.colorize(with: Self.wrongRed, colorBlendFactor: 0.7, duration: 0.1), .colorize(withColorBlendFactor: 0.2, duration: 0.5)]))
            poof(at: point, color: UIColor(hex: 0xFF9A6B), count: 9)
            impact(.heavy, intensity: 1)
            revealAnswer()
        }
    }

    private func explode(_ m: Meteor) {
        let c = m.node.position
        impact(.heavy, intensity: 1)
        let flash = addSprite(GameArt.softDot, to: effects, at: c, z: 1)
        flash.size = CGSize(width: 60, height: 60)
        flash.blendMode = .add
        flash.run(.sequence([.group([.resize(toWidth: 260, height: 260, duration: 0.22), .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        ripple(at: c, color: UIColor(hex: 0xFFD27A), from: 20, to: 230, duration: 0.55)
        for part in 0..<7 {
            let shard = addSprite(GameArt.meteorShard(m.style, part), to: effects, at: c, z: 2)
            shard.setScale(.random(in: 0.6...1.15))
            let a = CGFloat(part) / 7 * .pi * 2 + .random(in: -0.3...0.3), reach = CGFloat.random(in: 70...130)
            shard.run(.sequence([
                .group([.moveBy(x: cos(a) * reach, y: sin(a) * reach, duration: 0.75).withTiming(.easeOut), .rotate(byAngle: .random(in: -7...7), duration: 0.75),
                        .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.35)])]),
                .removeFromParent()
            ]))
        }
        burst(makeEmitter(GameArt.emberTrail, rate: 100, lifetime: 0.6, speed: 190, angle: 0, spread: .pi * 2, scale: 0.4, scaleSpeed: -0.5, additive: true), count: 26, at: c)
    }

    private func landed(_ i: Int) {
        meteors[i].alive = false
        let m = meteors[i]
        let point = CGPoint(x: m.node.position.x, y: earthY + 8)
        ripple(at: point, color: UIColor(hex: 0x8BE9FF), from: 20, to: 170, duration: 0.5, squash: 0.5)
        guard let model, model.phase == .aiming, m.index == model.current?.answerIndex else {
            vanish(m)
            return
        }
        model.timedOut()
        impact(.heavy, intensity: 1)
        markCorrect(m.label, background: m.background, pulses: 3)
        burst(makeEmitter(GameArt.emberTrail, rate: 100, lifetime: 0.6, speed: 150, angle: .pi / 2, spread: 2.2, scale: 0.5, scaleSpeed: -0.5, additive: true), count: 20, at: point)
        quake()
    }

    private func revealAnswer() {
        guard let q = model?.current, let m = meteors.first(where: { $0.index == q.answerIndex }) else { return }
        markCorrect(m.label, background: m.background, pulses: 3)
        // Cevap okunurken taşlar yerinde durur.
        for k in meteors.indices { meteors[k].alive = false }
    }
}
