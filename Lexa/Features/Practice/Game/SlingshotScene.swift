import SpriteKit
import UIKit

/// Sapan oyununun fizik sahnesi.
/// Kirpi sapanla atılır; kasalar, taş ve tahtalar SpriteKit fiziğiyle devrilir.
/// Merminin ilk değdiği kule (ya da karakter) o atışın cevabı sayılır.
final class SlingshotScene: WordGameScene, SKPhysicsContactDelegate {
    private enum Category {
        static let ground: UInt32 = 1 << 0
        static let block: UInt32 = 1 << 1
        static let creature: UInt32 = 1 << 2
        static let ball: UInt32 = 1 << 3
        /// Karakter + etiketi saran görünmez alan: mermi içinden geçer ama dokunması vuruş sayılır.
        static let zone: UInt32 = 1 << 4
    }

    private enum BallState { case none, loading, loaded, dragging, flying }

    private struct Target {
        let index: Int
        let creature: SKSpriteNode
        let label: SKNode
        let labelBackground: SKShapeNode
        let ring: UIColor
        let nodes: [SKNode]
        let restY: CGFloat
        let style: Int
    }


    // Yerleşim
    private var groundY: CGFloat = 90
    private var anchor: CGPoint = .zero
    private var leftTip: CGPoint = .zero
    private var rightTip: CGPoint = .zero
    private var slingX: CGFloat = 80
    private let ballRadius: CGFloat = 18
    private let maxPull: CGFloat = 85
    /// Merminin yerçekimi (pt/s²). Mermiye kendimiz uygularız ki nişan izi birebir doğru olsun.
    private let ballGravity: CGFloat = 760
    private var launchFactor: CGFloat = 6.4

    // Düğümler
    private let world = SKNode()
    private let bandBack = SKShapeNode()
    private let bandFront = SKShapeNode()
    private var ball: SKSpriteNode?
    private var ammo: [SKSpriteNode] = []
    private var dots: [SKSpriteNode] = []
    private var targets: [Target] = []

    // Durum
    private var ballState: BallState = .none
    private var shotResolved = false
    private var launchTime: TimeInterval = 0
    private var slowTime: TimeInterval = 0
    private var lastImpactHaptic: TimeInterval = 0
    /// Parmağın ilk değdiği yer: çekiş buna göre ölçülür, ekranın her yerinden germek mümkün.
    private var touchStart: CGPoint = .zero

    override init(size: CGSize, model: WordGameModel, topReserved: CGFloat, bottomInset: CGFloat) {
        super.init(size: size, model: model, topReserved: topReserved, bottomInset: bottomInset)
        physicsWorld.gravity = CGVector(dx: 0, dy: -9.8)
        physicsWorld.contactDelegate = self
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Kurulum

    override func buildScene() {
        world.removeAllChildren()
        targets = []
        ammo = []
        dots = []
        ball = nil
        ballState = .none

        let w = size.width
        let h = size.height
        groundY = max(72, bottomInset + 58, h * 0.1)

        addSky(groundY: groundY)
        world.zPosition = 0
        addChild(world)

        // Zemin
        let ground = SKNode()
        ground.physicsBody = SKPhysicsBody(edgeFrom: CGPoint(x: -1000, y: groundY), to: CGPoint(x: w + 1000, y: groundY))
        ground.physicsBody?.categoryBitMask = Category.ground
        ground.physicsBody?.friction = 0.9
        ground.physicsBody?.restitution = 0.1
        ground.name = "ground"
        addChild(ground)

        // Sapan
        let slingScale = min(1, max(0.78, h / 900))
        slingX = max(76, min(w * 0.19, 130))
        let img = GameArt.slingshot
        let sling = SKSpriteNode(texture: SKTexture(image: img))
        sling.size = CGSize(width: img.size.width * slingScale, height: img.size.height * slingScale)
        sling.anchorPoint = CGPoint(x: 0.5, y: 0)
        sling.position = CGPoint(x: slingX, y: groundY - 10)
        sling.zPosition = 3
        addChild(sling)
        func toScene(_ p: CGPoint) -> CGPoint {
            CGPoint(x: slingX - sling.size.width / 2 + p.x * slingScale,
                    y: groundY - 10 + (img.size.height - p.y) * slingScale)
        }
        leftTip = toScene(GameArt.slingshotTips.left)
        rightTip = toScene(GameArt.slingshotTips.right)
        anchor = CGPoint(x: (leftTip.x + rightTip.x) / 2, y: leftTip.y - 4)

        for band in [bandBack, bandFront] {
            band.removeFromParent()
            band.strokeColor = UIColor(hex: 0x4A2512)
            band.lineCap = .round
            band.lineJoin = .round
            band.lineWidth = 6
            addChild(band)
        }
        bandBack.zPosition = 2
        bandFront.zPosition = 6

        // Nişan izi noktaları
        for i in 0..<24 {
            let dot = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
            let s = 12 - CGFloat(i) * 0.25
            dot.size = CGSize(width: s, height: s)
            dot.alpha = 0
            dot.zPosition = 7
            // İnce koyu kenar: dokular ahşap ve bulut üstünde de seçilsin.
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

        // En uzak hedefe kadar rahatça yetişecek hız: menzil ≈ v² / g
        let reach = (w - anchor.x) * 2.3 + 60
        launchFactor = sqrt(reach * ballGravity) / maxPull

        buildTargets(animated: false)
        refreshAmmo()
        if model?.phase == .aiming { loadBall(delay: 0.2) }
        drawBands()
    }

    // MARK: Hedefler

    private func buildTargets(animated: Bool) {
        for target in targets {
            for node in target.nodes { node.removeFromParent() }
            target.label.removeFromParent()
        }
        targets = []
        guard let question = model?.current else { return }

        let w = size.width
        let count = question.options.count
        let left = slingX + 132
        let right = w - 40
        let spacing = count > 1 ? (right - left) / CGFloat(count - 1) : 0
        let available = size.height - topReserved - groundY
        // 5 kasalık en yüksek kule + tahta + karakter + etiket sığmalı.
        let crate = max(28, min(46, (available - 150) / 5.6))
        // Yakından uzağa yükselen kuleler: yakındaki kule arkadakilerin önünü kapatmaz.
        var levels = [[0, 2, 4], [1, 3, 5], [0, 3, 5], [0, 2, 5]].randomElement()!
        if count == 2 { levels = [1, 4] }
        let styles = Array(0..<GameArt.creatureStyles.count).shuffled()
        let labelMax = min(150, max(96, spacing * 1.45))

        for i in 0..<count {
            let x = left + spacing * CGFloat(i)
            var nodes: [SKNode] = []
            var top = groundY

            func addBlock(_ node: SKSpriteNode, density: CGFloat, friction: CGFloat = 0.9, countsAsHit: Bool = true) {
                node.position = CGPoint(x: x, y: top + node.size.height / 2 + 0.25)
                let body = SKPhysicsBody(rectangleOf: CGSize(width: node.size.width - 1, height: node.size.height - 0.5))
                body.density = density
                body.friction = friction
                body.restitution = 0.04
                body.angularDamping = 0.6
                body.linearDamping = 0.1
                body.categoryBitMask = Category.block
                body.collisionBitMask = Category.block | Category.ground | Category.creature | Category.ball
                body.contactTestBitMask = 0
                node.physicsBody = body
                // Yerde yuvarlanan mermi taş kaideye çarparsa cevap sayılmaz.
                if countsAsHit { node.userData = ["target": i] }
                node.zPosition = 1
                world.addChild(node)
                nodes.append(node)
                top += node.size.height + 0.25
            }

            let stoneSize = CGSize(width: (crate * 1.15).rounded(), height: (crate * 0.6).rounded())
            addBlock(SKSpriteNode(texture: SKTexture(image: GameArt.stone(stoneSize)), size: stoneSize), density: 4, countsAsHit: false)
            for _ in 0..<levels[i % levels.count] {
                let side = crate.rounded()
                addBlock(SKSpriteNode(texture: SKTexture(image: GameArt.crate(side)), size: CGSize(width: side, height: side)), density: 0.9)
            }
            let plankSize = CGSize(width: (crate * 1.7).rounded(), height: max(8, (crate * 0.24).rounded()))
            addBlock(SKSpriteNode(texture: SKTexture(image: GameArt.plank(plankSize)), size: plankSize), density: 0.7)

            // Karakter
            let style = styles[i % styles.count]
            let cw = crate * 1.45
            let ch = cw * 104 / 96
            let creature = SKSpriteNode(texture: SKTexture(image: GameArt.creature(style)), size: CGSize(width: cw, height: ch))
            let bodySize = CGSize(width: cw * 0.6, height: ch * 0.6)
            let bodyCenter = CGPoint(x: 0, y: -ch * 0.13)
            creature.position = CGPoint(x: x, y: top + bodySize.height / 2 - bodyCenter.y + 0.25)
            let body = SKPhysicsBody(rectangleOf: bodySize, center: bodyCenter)
            body.density = 0.6
            body.friction = 0.85
            body.restitution = 0.1
            body.angularDamping = 0.5
            body.categoryBitMask = Category.creature
            body.collisionBitMask = Category.block | Category.ground | Category.creature | Category.ball
            body.contactTestBitMask = 0
            creature.physicsBody = body
            creature.userData = ["target": i]
            creature.zPosition = 2
            world.addChild(creature)
            nodes.append(creature)

            let ring = GameArt.creatureStyles[style].ring
            let (label, background) = makeLabel(question.options[i], ring: UIColor(hex: ring), maxWidth: labelMax)
            label.position = CGPoint(x: clampedLabelX(x, label: label), y: creature.position.y + ch / 2 + labelSize(label).height / 2 + 6)
            label.zPosition = 30
            addChild(label)

            if animated {
                for (k, node) in nodes.enumerated() {
                    node.alpha = 0
                    node.run(.sequence([.wait(forDuration: 0.04 * Double(k)), .fadeIn(withDuration: 0.25)]))
                }
                label.setScale(0.2)
                label.alpha = 0
                label.run(.sequence([
                    .wait(forDuration: 0.25 + 0.08 * Double(i)),
                    .group([.fadeIn(withDuration: 0.2), .scale(to: 1.08, duration: 0.18)]),
                    .scale(to: 1, duration: 0.1)
                ]))
            }

            // Hedef alanı: karakterin çevresi, biraz bol. Etiketler dahil değil; yoksa yakındaki
            // etiket uzaktaki hedeflere giden her atışı yolda yakalar.
            let zoneBottom = creature.position.y - ch * 0.45
            let zoneTop = creature.position.y + ch * 0.42
            let zoneWidth = cw * 0.95
            let zone = SKNode()
            zone.position = CGPoint(x: x, y: (zoneBottom + zoneTop) / 2)
            let zoneBody = SKPhysicsBody(rectangleOf: CGSize(width: zoneWidth, height: zoneTop - zoneBottom))
            zoneBody.isDynamic = false
            zoneBody.categoryBitMask = Category.zone
            zoneBody.collisionBitMask = 0
            zoneBody.contactTestBitMask = Category.ball
            zone.physicsBody = zoneBody
            zone.userData = ["target": i]
            world.addChild(zone)
            nodes.append(zone)

            targets.append(Target(index: i, creature: creature, label: label, labelBackground: background,
                                  ring: UIColor(hex: ring), nodes: nodes, restY: creature.position.y, style: style))
        }
    }

    // MARK: Mermi

    private func refreshAmmo() {
        for node in ammo { node.removeFromParent() }
        ammo = []
        guard let model else { return }
        let waiting = max(0, model.shotsLeft - (ballState == .none ? 0 : 1))
        for i in 0..<waiting {
            let node = SKSpriteNode(texture: SKTexture(image: GameArt.hedgehog))
            let r: CGFloat = 14
            node.size = CGSize(width: r * 2, height: r * 2)
            node.position = CGPoint(x: slingX - 34 - CGFloat(i) * 27, y: groundY + r - 1)
            node.zPosition = 4
            addChild(node)
            node.run(.repeatForever(.sequence([
                .wait(forDuration: Double.random(in: 1.2...2.6)),
                .moveBy(x: 0, y: 6, duration: 0.12),
                .moveBy(x: 0, y: -6, duration: 0.14)
            ])))
            ammo.append(node)
        }
    }

    private func loadBall(delay: TimeInterval = 0) {
        guard model?.phase == .aiming, (model?.shotsLeft ?? 0) > 0 else { return }
        ball?.removeFromParent()
        let node = SKSpriteNode(texture: SKTexture(image: GameArt.hedgehog))
        node.size = CGSize(width: ballRadius * 2.25, height: ballRadius * 2.25)
        node.zPosition = 5
        let start = CGPoint(x: slingX - 34, y: groundY + 14)
        node.position = start
        node.alpha = 0
        addChild(node)
        ball = node
        ballState = .loading
        shotResolved = false
        refreshAmmo()

        let hop = SKAction.customAction(withDuration: 0.42) { [weak self] node, elapsed in
            guard let self else { return }
            let t = min(1, elapsed / 0.42)
            let x = start.x + (self.anchor.x - start.x) * t
            let y = start.y + (self.anchor.y - start.y) * t + sin(t * .pi) * 50
            node.position = CGPoint(x: x, y: y)
            node.zRotation = -t * .pi * 2
        }
        node.run(.sequence([
            .wait(forDuration: delay),
            .fadeIn(withDuration: 0.05),
            hop,
            .run { [weak self] in
                guard let self, self.ball === node else { return }
                node.zRotation = 0
                node.position = self.anchor
                self.ballState = .loaded
                #if DEBUG
                // QA: `-lexaAim YES` mermiyi gerili tutar (nişan izini görmek için).
                if UserDefaults.standard.bool(forKey: "lexaAim") {
                    self.ballState = .dragging
                    self.moveBall(node, to: CGPoint(x: self.anchor.x - 62, y: self.anchor.y - 52))
                }
                #endif
            }
        ]))
    }

    private func fire() {
        guard let ball, let model else { return }
        let pull = CGVector(dx: anchor.x - ball.position.x, dy: anchor.y - ball.position.y)
        let length = hypot(pull.dx, pull.dy)
        guard length > 16 else {
            ballState = .loaded
            ball.run(.move(to: anchor, duration: 0.12))
            return
        }
        let body = SKPhysicsBody(circleOfRadius: ballRadius)
        body.density = 5
        body.friction = 0.55
        body.restitution = 0.38
        body.linearDamping = 0
        body.angularDamping = 0.8
        body.affectedByGravity = false
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = Category.ball
        body.collisionBitMask = Category.ground | Category.block | Category.creature
        body.contactTestBitMask = Category.ground | Category.block | Category.creature | Category.zone
        ball.physicsBody = body
        body.velocity = CGVector(dx: pull.dx * launchFactor, dy: pull.dy * launchFactor)
        body.angularVelocity = -6
        ballState = .flying
        launchTime = lastUpdate
        slowTime = 0
        model.shotFired()
        hideDots()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        snapBands()
    }

    private func endShot() {
        guard let ball else { return }
        ballState = .none
        let node = ball
        self.ball = nil
        node.physicsBody?.contactTestBitMask = 0
        node.run(.sequence([.wait(forDuration: 0.15), .fadeOut(withDuration: 0.3), .removeFromParent()]))

        guard !shotResolved, let model, model.phase == .aiming else { return }
        if model.missed() {
            run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.loadBall() }]))
        } else {
            revealAnswer(highlightCorrectOnly: true)
        }
    }

    // MARK: Lastikler ve nişan

    private func drawBands() {
        let p = ball.map { ballState == .loaded || ballState == .dragging ? $0.position : anchor } ?? anchor
        let back = CGMutablePath()
        let front = CGMutablePath()
        let dir = CGVector(dx: p.x - anchor.x, dy: p.y - anchor.y)
        let len = max(1, hypot(dir.dx, dir.dy))
        // Kese, merminin arka tarafını sarar.
        let pouch = CGPoint(x: p.x + dir.dx / len * ballRadius * 0.7, y: p.y + dir.dy / len * ballRadius * 0.7)
        back.move(to: leftTip)
        back.addLine(to: len < 4 ? p : pouch)
        front.move(to: rightTip)
        front.addLine(to: len < 4 ? p : pouch)
        bandBack.path = back
        bandFront.path = front
        let stretch = min(1, len / maxPull)
        bandBack.lineWidth = 6.5 - stretch * 2.5
        bandFront.lineWidth = 7 - stretch * 2.8
    }

    private func snapBands() {
        // Bırakınca lastik ileri fırlayıp titreyerek durulur.
        let overshoot = CGPoint(x: anchor.x + 14, y: anchor.y + 6)
        let steps: [(CGPoint, TimeInterval)] = [(overshoot, 0.05), (CGPoint(x: anchor.x - 6, y: anchor.y - 3), 0.06), (CGPoint(x: anchor.x + 3, y: anchor.y + 1), 0.06), (anchor, 0.05)]
        var actions: [SKAction] = []
        for (point, duration) in steps {
            actions.append(.run { [weak self] in self?.setBandTarget(point) })
            actions.append(.wait(forDuration: duration))
        }
        run(.sequence(actions), withKey: "snap")
    }

    private func setBandTarget(_ p: CGPoint) {
        let back = CGMutablePath()
        back.move(to: leftTip)
        back.addLine(to: p)
        let front = CGMutablePath()
        front.move(to: rightTip)
        front.addLine(to: p)
        bandBack.path = back
        bandFront.path = front
        bandBack.lineWidth = 6.5
        bandFront.lineWidth = 7
    }

    private func updateDots() {
        guard let ball else { return hideDots() }
        let pull = CGVector(dx: anchor.x - ball.position.x, dy: anchor.y - ball.position.y)
        let strength = hypot(pull.dx, pull.dy)
        guard strength > 16 else { return hideDots() }
        let v = CGVector(dx: pull.dx * launchFactor, dy: pull.dy * launchFactor)
        let p0 = ball.position
        for (i, dot) in dots.enumerated() {
            let t = CGFloat(i + 1) * 0.045
            dot.position = CGPoint(x: p0.x + v.dx * t, y: p0.y + v.dy * t - 0.5 * ballGravity * t * t)
            dot.alpha = (1 - CGFloat(i) / CGFloat(dots.count) * 0.75) * 0.95 * min(1, strength / 40)
        }
    }

    private func hideDots() {
        for dot in dots { dot.alpha = 0 }
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, ballState == .loaded, let ball else { return }
        let p = touch.location(in: self)
        // Soru kartının altında kalan her yerden gerilebilir.
        guard p.y < size.height - topReserved + 40 else { return }
        touchStart = p
        ballState = .dragging
        removeAction(forKey: "snap")
        moveBall(ball, to: anchor)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, ballState == .dragging, let ball else { return }
        let p = touch.location(in: self)
        moveBall(ball, to: CGPoint(x: anchor.x + p.x - touchStart.x, y: anchor.y + p.y - touchStart.y))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard ballState == .dragging else { return }
        fire()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard ballState == .dragging, let ball else { return }
        ballState = .loaded
        ball.run(.move(to: anchor, duration: 0.15))
        hideDots()
    }

    private func moveBall(_ ball: SKSpriteNode, to point: CGPoint) {
        var v = CGVector(dx: point.x - anchor.x, dy: point.y - anchor.y)
        let len = hypot(v.dx, v.dy)
        if len > maxPull {
            v = CGVector(dx: v.dx / len * maxPull, dy: v.dy / len * maxPull)
        }
        var p = CGPoint(x: anchor.x + v.dx, y: anchor.y + v.dy)
        p.y = max(p.y, groundY + ballRadius + 2)
        ball.position = p
        // Mermi atış yönüne baksın.
        ball.zRotation = atan2(anchor.y - p.y, anchor.x - p.x) * 0.5
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time currentTime: TimeInterval) {

        switch ballState {
        case .loaded, .loading:
            drawBands()
        case .dragging:
            drawBands()
            updateDots()
        case .flying:
            if let ball, let body = ball.physicsBody {
                body.velocity.dy -= ballGravity * dt
                let speed = hypot(body.velocity.dx, body.velocity.dy)
                let elapsed = currentTime - launchTime
                if ball.position.x > size.width + 80 || ball.position.x < -80 || ball.position.y < -60 {
                    endShot()
                } else if elapsed > 0.5, speed < 25 {
                    slowTime += dt
                    if slowTime > 0.45 { endShot() }
                } else {
                    slowTime = 0
                }
                if elapsed > 7 { endShot() }
            }
        case .none:
            break
        }

        // Etiketler karakteri izler (dönmeden); düşen karakterin etiketi solar.
        for target in targets where target.label.parent != nil {
            let c = target.creature
            guard c.parent != nil else { continue }
            let ch = c.size.height
            target.label.position = CGPoint(x: clampedLabelX(c.position.x, label: target.label), y: c.position.y + ch / 2 + labelSize(target.label).height / 2 + 6)
        }
    }

    override func roundChanged() {
        guard let model else { return }
        ball?.removeFromParent()
        ball = nil
        ballState = .none
        hideDots()
        let old = targets
        targets = []
        for target in old {
            for node in target.nodes {
                node.physicsBody = nil
                node.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))
            }
            target.label.run(.sequence([.group([.fadeOut(withDuration: 0.2), .scale(to: 0.6, duration: 0.2)]), .removeFromParent()]))
        }
        guard model.phase != .finished else {
            refreshAmmo()
            return
        }
        run(.sequence([.wait(forDuration: 0.28), .run { [weak self] in
            guard let self else { return }
            self.buildTargets(animated: true)
            self.refreshAmmo()
            self.loadBall(delay: 0.35)
        }]))
    }

    // MARK: Çarpışmalar

    func didBegin(_ contact: SKPhysicsContact) {
        let (ballBody, other): (SKPhysicsBody, SKPhysicsBody)
        if contact.bodyA.categoryBitMask == Category.ball {
            (ballBody, other) = (contact.bodyA, contact.bodyB)
        } else if contact.bodyB.categoryBitMask == Category.ball {
            (ballBody, other) = (contact.bodyB, contact.bodyA)
        } else {
            return
        }
        guard ballBody.node === ball else { return }
        let point = contact.contactPoint
        let impulse = contact.collisionImpulse

        if other.categoryBitMask == Category.ground {
            if impulse > 40 { dust(at: CGPoint(x: point.x, y: groundY)) }
            return
        }

        if impulse > 30, other.categoryBitMask != Category.zone {
            splinters(at: point, color: UIColor(hex: other.density > 2 ? 0x8E98A3 : 0xB97A43))
            if lastUpdate - lastImpactHaptic > 0.12 {
                lastImpactHaptic = lastUpdate
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: min(1, impulse / 400))
            }
        }

        guard !shotResolved, ballState == .flying,
              let index = other.node?.userData?["target"] as? Int,
              let model, model.phase == .aiming else { return }
        shotResolved = true
        model.hit(target: index)
        if let q = model.current, index == q.answerIndex {
            celebrate(index)
        } else {
            wrongHit(index)
        }
    }

    // MARK: Sonuç efektleri

    private func celebrate(_ index: Int) {
        guard let target = targets.first(where: { $0.index == index }) else { return }
        markCorrect(target.label, background: target.labelBackground)
        let c = target.creature
        showPointsIfCorrect(at: CGPoint(x: c.position.x, y: c.position.y + c.size.height))
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in
            guard let self, c.parent != nil else { return }
            self.confetti(at: c.position)
            self.poof(at: c.position)
            c.physicsBody = nil
            c.run(.sequence([.group([.scale(to: 1.4, duration: 0.18), .fadeOut(withDuration: 0.18)]), .removeFromParent()]))
            target.label.run(.sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.3)]))
        }]))
    }

    private func wrongHit(_ index: Int) {
        guard let target = targets.first(where: { $0.index == index }) else { return }
        target.creature.texture = SKTexture(image: GameArt.creature(target.style, dizzy: true))
        target.labelBackground.strokeColor = UIColor(hex: 0xE5484D)
        target.labelBackground.fillColor = UIColor(hex: 0xFDECEC)
        target.label.run(shake())
        dizzyStars(on: target.creature)
        revealAnswer(highlightCorrectOnly: false)
    }

    private func revealAnswer(highlightCorrectOnly: Bool) {
        guard let q = model?.current, let target = targets.first(where: { $0.index == q.answerIndex }) else { return }
        target.labelBackground.strokeColor = UIColor(hex: 0x2FB45A)
        target.labelBackground.fillColor = UIColor(hex: 0xE6F8EA)
        target.label.run(.repeat(.sequence([.scale(to: 1.12, duration: 0.22), .scale(to: 1.0, duration: 0.22)]), count: 3))
        // Doğru cevabın karakteri zıplar.
        target.creature.run(.sequence([.wait(forDuration: 0.2), .run {
            target.creature.physicsBody?.applyImpulse(CGVector(dx: 0, dy: (target.creature.physicsBody?.mass ?? 0.3) * 260))
        }, .wait(forDuration: 0.6), .run {
            target.creature.physicsBody?.applyImpulse(CGVector(dx: 0, dy: (target.creature.physicsBody?.mass ?? 0.3) * 220))
        }]))
    }

}
