import SpriteKit
import UIKit

/// Kurbağa Göleti: ekrana basılı tutunca iniş işareti nilüferlerin üstünde gidip gelir, bırakınca
/// kurbağa oraya zıplar. Suya düşmek ya da yanlış yaprak bir can götürür; doğru yaprak yeni başlangıç olur.
final class FrogScene: WordGameScene {
    private struct Pad {
        let index: Int
        let node: SKNode
        let leaf: SKNode
        let label: SKNode
        let background: SKShapeNode
        /// `world` içindeki yeri.
        let center: CGPoint
    }

    private enum State { case waiting, charging, busy }

    /// Kurbağa ilerledikçe aşağı kayan her şey.
    private let world = SKNode()
    private var decor: [SKNode] = []
    private var pads: [Pad] = []
    private var base: (node: SKNode, center: CGPoint)?
    private let frog = SKNode()
    private var frogSprite: SKSpriteNode?
    private var frogShadow: SKSpriteNode?
    private let marker = SKNode()
    private var trail: [SKSpriteNode] = []

    private var state: State = .waiting
    private var padSize: CGFloat = 90
    private var startY: CGFloat = 0
    private var scroll: CGFloat = 0
    private var scrollGoal: CGFloat = 0
    private var scrollUniform = SKUniform(name: "u_scroll", float: 0)

    /// İşaretin izlediği yol: eşit aralıklı noktalar.
    private var route: [CGPoint] = []
    private static let routeStep: CGFloat = 4
    private var charge: CGFloat = 0
    private var chargeDirection: CGFloat = 1
    private var heldFor: CGFloat = 0

    // MARK: Kurulum

    override func buildScene() {
        world.removeAllChildren()
        world.position = .zero
        decor = []
        pads = []
        trail = []
        state = .waiting
        scroll = 0
        scrollGoal = 0
        startY = bottomInset + 82
        let spacing = (playTop - 64 - startY) / 3
        padSize = min(104, spacing * 0.84, size.width * 0.27)

        let water = SKSpriteNode(color: UIColor(hex: 0x1F9C93), size: size)
        water.anchorPoint = .zero
        water.zPosition = -20
        let shader = SKShader(source: GameArt.pondShader)
        scrollUniform = SKUniform(name: "u_scroll", float: 0)
        shader.uniforms = [scrollUniform, SKUniform(name: "u_area", vectorFloat2: vector_float2(Float(size.width), Float(size.height)))]
        water.shader = shader
        addChild(water)
        addKoi()
        world.zPosition = 0
        addChild(world)
        addDecor()
        addDragonfly()

        let start = CGPoint(x: size.width / 2, y: startY)
        base = (addLeaf(at: start, flower: nil), start)
        addFrog(at: start)
        for _ in 0..<26 {
            let dot = addSprite(GameArt.softDot, to: world, z: 24)
            dot.size = CGSize(width: 13, height: 13)
            dot.alpha = 0
            trail.append(dot)
        }
        marker.removeAllChildren()
        addSprite(GameArt.frogTarget, to: marker)
        marker.zPosition = 25
        marker.alpha = 0
        world.addChild(marker)
        spawnPads()
    }

    private func addKoi() {
        for i in 0..<3 {
            let koi = addSprite(GameArt.koi(i), z: -15)
            koi.alpha = 0.4
            koi.setScale(0.9)
            koi.run(.repeatForever(.sequence([.scaleY(to: 0.8, duration: 0.45), .scaleY(to: 0.95, duration: 0.45)])))
            let w = size.width, y = size.height * (0.16 + 0.2 * CGFloat(i))
            let path = CGMutablePath()
            path.addEllipse(in: CGRect(x: w * (i == 1 ? 0.25 : -0.1), y: y - 90, width: w * 0.85, height: 200))
            koi.run(.repeatForever(.follow(path, asOffset: false, orientToPath: true, duration: 19 + Double(i) * 4)))
        }
    }

    private func addDecor() {
        let w = size.width, h = size.height
        for (i, spot) in [(0.03, 0.1), (0.98, 0.24), (0.02, 0.5), (0.99, 0.62), (0.04, 0.86)].enumerated() {
            let reed = addSprite(GameArt.reeds(i), to: world, at: CGPoint(x: w * spot.0, y: h * spot.1), z: 16, anchor: CGPoint(x: 0.5, y: 0.05))
            reed.setScale(0.72)
            reed.run(Self.sway(0.05, duration: 1.8 + Double(i) * 0.2))
            decor.append(reed)
        }
        for (i, spot) in [(0.9, 0.06), (0.1, 0.3), (0.93, 0.43), (0.08, 0.7), (0.9, 0.8)].enumerated() {
            let cluster = SKNode()
            cluster.position = CGPoint(x: w * spot.0, y: h * spot.1)
            cluster.zPosition = 2
            addSprite(GameArt.lilyPad(46, notch: CGFloat(i)), to: cluster)
            addSprite(GameArt.lilyPad(34, notch: CGFloat(i) + 2), to: cluster, at: CGPoint(x: spot.0 > 0.5 ? 30 : -28, y: -22))
            if i.isMultiple(of: 2) { addSprite(GameArt.lotus(i / 2, width: 30), to: cluster, at: CGPoint(x: 4, y: 2), z: 1) }
            cluster.run(Self.bob(3, duration: 2 + Double(i) * 0.3))
            world.addChild(cluster)
            decor.append(cluster)
        }
    }

    private func addDragonfly() {
        let fly = SKNode()
        // Yaprakların üstünden, etiketlerin altından uçar: yazıyı örtmez.
        fly.zPosition = 21
        fly.position = CGPoint(x: size.width * 0.8, y: playTop - 30)
        let wings = addSprite(GameArt.dragonflyWings, to: fly)
        wings.run(.repeatForever(.sequence([.scaleY(to: 0.55, duration: 0.05), .scaleY(to: 1, duration: 0.05)])))
        addSprite(GameArt.dragonflyBody, to: fly, z: 1)
        addChild(fly)
        let area = size
        let top = playTop
        let hop = SKAction.run { [weak fly] in
            guard let fly else { return }
            let goal = CGPoint(x: .random(in: 40...area.width - 40), y: .random(in: top * 0.35...top))
            let d = goal - fly.position
            fly.run(.rotate(toAngle: atan2(d.y, d.x) - .pi / 2, duration: 0.25, shortestUnitArc: true))
            fly.run(.move(to: goal, duration: 1.1).withTiming(.easeInEaseOut))
        }
        fly.run(.repeatForever(.sequence([hop, .wait(forDuration: 3.4)])))
    }

    @discardableResult
    private func addLeaf(at center: CGPoint, flower: Int?) -> SKNode {
        let node = SKNode()
        node.position = center
        node.zPosition = 6
        let leaf = SKNode()
        addSprite(GameArt.lilyPad(padSize, notch: [0.9, 2.3, 4.1][flower ?? 0]), to: leaf)
        if let flower {
            addSprite(GameArt.lotus(flower, width: padSize * 0.4), to: leaf, at: CGPoint(x: padSize * 0.33, y: padSize * 0.33), z: 1)
        }
        leaf.run(.repeatForever(.sequence([.rotate(toAngle: 0.05, duration: 1.7).withTiming(.easeInEaseOut), .rotate(toAngle: -0.05, duration: 1.7).withTiming(.easeInEaseOut)])))
        leaf.name = "leaf"
        node.addChild(leaf)
        world.addChild(node)
        return node
    }

    private func addFrog(at point: CGPoint) {
        frog.removeAllChildren()
        frog.removeAllActions()
        frog.removeFromParent()
        frog.position = point
        frog.zPosition = 20
        frog.setScale(1)
        frog.alpha = 1
        frog.zRotation = 0
        let shadow = addSprite(GameArt.softDot, to: frog, at: CGPoint(x: 0, y: -4), z: -1)
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.28
        shadow.size = CGSize(width: padSize * 0.8, height: padSize * 0.8)
        frogShadow = shadow
        let sprite = addSprite(GameArt.frog(leaping: false), to: frog)
        sprite.size = CGSize(width: GameArt.frogSize.width * frogScale, height: GameArt.frogSize.height * frogScale)
        frogSprite = sprite
        breathe()
        world.addChild(frog)
    }

    private var frogScale: CGFloat { padSize / 118 }

    private func breathe() {
        frogSprite?.run(.repeatForever(.sequence([.scaleX(to: 1.05, duration: 0.6).withTiming(.easeInEaseOut), .scaleX(to: 1, duration: 0.6).withTiming(.easeInEaseOut)])), withKey: "breathe")
    }

    // MARK: Sorular

    override func roundChanged() {
        hideMarker()
        let isRestart = model?.index == 0
        if isRestart, let start = base?.center {
            // Baştan oynanırken kurbağa olduğu yapraktan devam eder; gölün sonu yoktur.
            frog.position = start
        }
        for pad in pads where pad.node !== base?.node { fade(pad) }
        pads = []
        guard model?.phase != .finished else { return }
        if let base { settleFrog(at: base.center) }
        scrollGoal = (base?.center.y ?? startY) - startY
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.spawnPads() }]))
    }

    private func fade(_ pad: Pad) {
        pad.label.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
        pad.node.run(.sequence([.group([.fadeOut(withDuration: 0.3), .scale(to: 0.6, duration: 0.3)]), .removeFromParent()]))
    }

    private func settleFrog(at point: CGPoint) {
        frog.removeAllActions()
        frogSprite?.removeAllActions()
        frogSprite?.texture = SKTexture(image: GameArt.frog(leaping: false))
        frogSprite?.setScale(1)
        frog.run(.group([.move(to: point, duration: 0.15), .fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.15), .rotate(toAngle: 0, duration: 0.2, shortestUnitArc: true)]))
        breathe()
        state = .waiting
    }

    private func spawnPads() {
        guard let model, let q = model.current, let base, pads.isEmpty else { return }
        let count = q.options.count
        let spacing = (playTop - 64 - startY) / CGFloat(count)
        // Yapraklar sağlı sollu dizilir; ilk yaprak kurbağanın karşı tarafındadır.
        var onLeft = base.center.x > size.width * 0.52 ? true : base.center.x < size.width * 0.48 ? false : Bool.random()
        let inset = min(size.width * 0.27, padSize / 2 + 62)
        for i in 0..<count {
            let x = (onLeft ? inset : size.width - inset) + .random(in: -8...8)
            let center = CGPoint(x: x, y: base.center.y + spacing * (CGFloat(i) + 0.92))
            let node = addLeaf(at: center, flower: i)
            let room = size.width - inset - padSize / 2 - 24
            let (label, background) = makeLabel(q.options[i], ring: UIColor(hex: GameArt.lilyStyles[i % 3].ring), maxWidth: min(220, room), boost: labelBoost)
            let half = labelSize(label).width / 2
            let edge = padSize / 2 + 8 + half
            label.position = CGPoint(x: onLeft ? min(x + edge, size.width - half - 6) : max(x - edge, half + 6), y: center.y)
            label.zPosition = 22
            world.addChild(label)
            for (part, from) in [(node, CGFloat(0.2)), (label, CGFloat(0.4))] {
                part.setScale(from)
                part.alpha = 0
                part.run(.sequence([.wait(forDuration: Double(i) * 0.12), .group([.fadeIn(withDuration: 0.2), .sequence([.scale(to: 1.08, duration: 0.2), .scale(to: 1, duration: 0.12)])])]))
            }
            pads.append(Pad(index: i, node: node, leaf: node.childNode(withName: "leaf") ?? node, label: label, background: background, center: center))
            onLeft.toggle()
        }
        buildRoute()
    }

    /// Kurbağadan son yaprağın biraz ötesine giden yumuşak yol.
    private func buildRoute() {
        guard let start = base?.center, let last = pads.last?.center else { return }
        let points = [start] + pads.map(\.center) + [CGPoint(x: size.width / 2, y: last.y + 46)]
        func at(_ i: Int) -> CGPoint { points[min(max(i, 0), points.count - 1)] }
        route = [start]
        for i in 0..<points.count - 1 {
            let a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2)
            for k in 1...60 {
                let t = CGFloat(k) / 60, t2 = t * t, t3 = t2 * t
                func mix(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
                    0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3)
                }
                let p = CGPoint(x: mix(a.x, b.x, c.x, d.x), y: mix(a.y, b.y, c.y, d.y))
                if let end = route.last, end.distance(to: p) >= Self.routeStep { route.append(p) }
            }
        }
    }

    private func routePoint(_ distance: CGFloat) -> CGPoint {
        let i = min(max(0, Int(distance / Self.routeStep)), route.count - 1)
        return route.isEmpty ? frog.position : route[i]
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard state == .waiting, let p = touches.first?.location(in: self), p.y < playTop + 20,
              model?.phase == .aiming, !pads.isEmpty else { return }
        state = .charging
        charge = padSize * 0.4
        chargeDirection = 1
        heldFor = 0
        model?.markStarted()
        marker.run(.fadeIn(withDuration: 0.1))
        frogSprite?.removeAction(forKey: "breathe")
        frogSprite?.run(.group([.scaleX(to: 1.12, duration: 0.15), .scaleY(to: 0.86, duration: 0.15)]))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard state == .charging else { return }
        let goal = routePoint(charge)
        hideMarker()
        // Kısa dokunuş zıplama sayılmaz: basılı tutmayı hatırlat.
        guard heldFor > 0.16, let start = base?.center, goal.distance(to: start) > padSize * 0.5 else {
            state = .waiting
            frogSprite?.run(.scale(to: 1, duration: 0.1))
            breathe()
            floatingText(L10n.text("Basılı tut!"), at: world.convert(frog.position, to: self) + CGPoint(x: 0, y: padSize * 0.5), color: UIColor(hex: 0x1F7A4D))
            return
        }
        jump(to: goal)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard state == .charging else { return }
        hideMarker()
        state = .waiting
        frogSprite?.run(.scale(to: 1, duration: 0.1))
        breathe()
    }

    private func hideMarker() {
        marker.removeAllActions()
        marker.alpha = 0
        trail.forEach { $0.alpha = 0 }
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        if abs(scrollGoal - scroll) > 0.2 {
            scroll += (scrollGoal - scroll) * min(1, dt * 5)
            world.position.y = -scroll
            scrollUniform.floatValue = Float(scroll)
            for node in decor where node.position.y - scroll < -90 { node.position.y += size.height + 170 }
        }
        guard state == .charging else { return }
        guard model?.phase == .aiming else {
            hideMarker()
            state = .waiting
            return
        }
        heldFor += dt
        let length = CGFloat(route.count - 1) * Self.routeStep
        charge += (length / (2.9 - difficulty * 0.9)) * chargeDirection * dt
        if charge >= length { charge = length; chargeDirection = -1 }
        if charge <= padSize * 0.4, chargeDirection < 0 { chargeDirection = 1 }
        let point = routePoint(charge)
        marker.position = point
        let isOverPad = pads.contains { $0.center.distance(to: point) < padSize * 0.5 }
        marker.setScale(isOverPad ? 1.18 : 0.9)
        for (i, dot) in trail.enumerated() {
            let d = CGFloat(i + 1) * 24
            dot.position = routePoint(d)
            dot.alpha = d < charge - 18 ? 0.85 : 0
        }
        let d = point - frog.position
        frog.zRotation = atan2(d.y, d.x) - .pi / 2
    }

    // MARK: Zıplama

    private func jump(to point: CGPoint) {
        state = .busy
        model?.shotFired()
        impact(.light, intensity: 0.9)
        let distance = frog.position.distance(to: point)
        let duration = 0.3 + Double(distance) / 1500
        frogSprite?.removeAllActions()
        frogSprite?.setScale(1)
        frogSprite?.texture = SKTexture(image: GameArt.frog(leaping: true))
        ripple(at: frog.position, color: .white, from: padSize * 0.7, to: padSize * 1.5, duration: 0.5, in: world, z: 5)
        frog.zPosition = 26
        frog.run(.sequence([
            .group([
                .move(to: point, duration: duration).withTiming(.easeInEaseOut),
                .sequence([.scale(to: 1.5, duration: duration / 2).withTiming(.easeOut), .scale(to: 1, duration: duration / 2).withTiming(.easeIn)])
            ]),
            .run { [weak self] in self?.land(at: point) }
        ]))
        frogShadow?.run(.sequence([.group([.moveTo(y: -26, duration: duration / 2), .fadeAlpha(to: 0.14, duration: duration / 2)]),
                                   .group([.moveTo(y: -4, duration: duration / 2), .fadeAlpha(to: 0.28, duration: duration / 2)])]))
    }

    private func land(at point: CGPoint) {
        frog.zPosition = 20
        guard let model, let q = model.current, model.phase == .aiming else { return }
        guard let pad = pads.first(where: { $0.center.distance(to: point) < padSize * 0.5 + 5 }) else {
            fallIntoWater(at: point)
            return
        }
        frogSprite?.texture = SKTexture(image: GameArt.frog(leaping: false))
        let isPerfect = pad.center.distance(to: point) < padSize * 0.2
        model.hit(target: pad.index, bonus: isPerfect ? 50 : 0)
        ripple(at: pad.center, color: .white, from: padSize * 0.9, to: padSize * 1.8, duration: 0.6, in: world, z: 5)
        pad.leaf.run(.sequence([.scale(to: 0.92, duration: 0.07), .scale(to: 1.04, duration: 0.12), .scale(to: 1, duration: 0.1)]))
        let screenPoint = world.convert(pad.center, to: self)
        if pad.index == q.answerIndex {
            impact(.medium, intensity: 1)
            frog.run(.move(to: pad.center, duration: 0.12))
            markCorrect(pad.label, background: pad.background, pulses: 2)
            showPointsIfCorrect(at: screenPoint + CGPoint(x: 0, y: padSize * 0.55))
            if isPerfect { floatingText(L10n.text("Tam isabet!"), at: screenPoint + CGPoint(x: 0, y: padSize * 1.02), color: UIColor(hex: 0xE58A00)) }
            confetti(at: screenPoint)
            frogSprite?.run(.repeat(.sequence([.scale(to: 1.16, duration: 0.14), .scale(to: 1, duration: 0.14)]), count: 2))
            base?.node.run(.sequence([.wait(forDuration: 0.5), .group([.fadeOut(withDuration: 0.5), .scale(to: 0.7, duration: 0.5)]), .removeFromParent()]))
            base = (pad.node, pad.center)
            pad.label.run(.sequence([.wait(forDuration: 1.5), .fadeOut(withDuration: 0.25), .removeFromParent()]))
        } else {
            markWrong(pad.label, background: pad.background)
            sink(pad)
            revealAnswer()
        }
    }

    private func revealAnswer() {
        guard let q = model?.current, let answer = pads.first(where: { $0.index == q.answerIndex }) else { return }
        markCorrect(answer.label, background: answer.background, pulses: 3)
    }

    /// Yanlış yaprak kurbağayla birlikte batar.
    private func sink(_ pad: Pad) {
        impact(.rigid, intensity: 0.9)
        let down = SKAction.group([.scale(to: 0.35, duration: 0.7).withTiming(.easeIn), .fadeOut(withDuration: 0.7), .rotate(byAngle: 0.8, duration: 0.7)])
        pad.node.run(.sequence([.wait(forDuration: 0.3), down]))
        frog.run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.splash(at: pad.center) }, down]))
    }

    private func fallIntoWater(at point: CGPoint) {
        splash(at: point)
        let canRetry = model?.missed() ?? false
        if !canRetry { revealAnswer() }
        frog.run(.sequence([.group([.scale(to: 0.3, duration: 0.3), .fadeOut(withDuration: 0.3)]), .wait(forDuration: 0.45), .run { [weak self] in
            guard let self, canRetry, let start = self.base?.center, self.model?.phase == .aiming else { return }
            // Yüzerek yaprağına döner.
            self.frog.position = start
            self.ripple(at: start, color: .white, from: 20, to: self.padSize * 1.4, duration: 0.5, in: self.world, z: 5)
            self.settleFrog(at: start)
        }]))
    }

    private func splash(at point: CGPoint) {
        for (i, reach) in [CGFloat(90), 150].enumerated() {
            ripple(at: point, color: .white, from: 16, to: reach, duration: 0.6 + Double(i) * 0.25, in: world, z: 7)
        }
        let drops = makeEmitter(GameArt.sparkDot, rate: 200, lifetime: 0.45, speed: 170, angle: 0, spread: .pi * 2, scale: 0.55, scaleSpeed: -0.9, alpha: 0.95, color: UIColor(hex: 0xD8FBF6))
        burst(drops, count: 24, at: point, z: 27, in: world)
        impact(.soft, intensity: 1)
    }
}
