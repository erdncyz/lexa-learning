import SpriteKit
import UIKit

/// Köprü Kur: cümledeki boşluğa uyan kelimenin kalası köprüdeki boşluğa konur.
/// Doğru kalasta kâşif karşıya geçer ve sıradaki kanyona gelinir; yanlış kalas kırılır, paraşütle iner.
final class BridgeScene: WordGameScene {
    private struct Plank {
        let index: Int
        let node: SKNode
        let sprite: SKSpriteNode
        let ring: SKShapeNode
        let home: CGPoint
    }

    private struct Backdrop {
        let tiles: [SKSpriteNode]
        let width: CGFloat
        let factor: CGFloat
    }

    /// Kanyonlar; kâşif karşıya geçtikçe sola kayar.
    private let world = SKNode()
    private var canyons: [Int: [SKNode]] = [:]
    private var backdrops: [Backdrop] = []
    private var planks: [Plank] = []
    private let explorer = SKNode()
    private var body: SKSpriteNode?
    private let slot = SKShapeNode()

    /// Kâşifin üstünde durduğu sütun.
    private var stage = 0
    private var hasCrossed = false
    private var pan: CGFloat = 0
    private var panGoal: CGFloat = 0

    /// İki sütun arasındaki mesafe, sütun genişliği ve kalas ölçüsü.
    private var spacing: CGFloat = 0
    private var pillarWidth: CGFloat = 0
    private var plankSize = CGSize.zero
    private var deckY: CGFloat = 0
    private var riverY: CGFloat = 0
    private var span: CGFloat { spacing - pillarWidth }

    private var dragged: Int?
    private var dragOffset = CGPoint.zero
    private var dragStart = CGPoint.zero
    private var isPlacing = false

    // MARK: Kurulum

    override func buildScene() {
        world.removeAllChildren()
        canyons = [:]
        backdrops = []
        planks = []
        stage = 0
        hasCrossed = false
        pan = 0
        panGoal = 0
        dragged = nil
        isPlacing = false

        let unit = min(size.width, 800)
        spacing = unit * 0.76
        pillarWidth = unit * 0.24
        plankSize = CGSize(width: min(unit * 0.3, 176), height: min(48, max(42, unit * 0.118)))
        riverY = bottomInset + 122
        deckY = riverY + (playTop - riverY) * 0.44
        backgroundColor = UIColor(hex: 0xBFE3F2)

        addBackdrop(GameArt.canyonSky(size: size, horizon: size.height - deckY))
        for i in 0..<3 {
            let cloud = addSprite(GameArt.cloud(i), at: CGPoint(x: size.width * (0.1 + 0.4 * CGFloat(i)), y: deckY + 190 + CGFloat(i % 2) * 60), z: -19)
            cloud.setScale(0.6)
            clouds.append((cloud, 4 + CGFloat(i) * 2))
        }
        addWall(depth: 0, top: deckY + (playTop - deckY) * 0.62, factor: 0.14, z: -18)
        addWall(depth: 1, top: deckY + (playTop - deckY) * 0.36, factor: 0.3, z: -16)
        addRiver()

        addChild(world)
        for k in -1...2 { addCanyon(k) }
        addSlot()
        addExplorer()
        addBirds()
        launchPlanks()
    }

    /// Yatayda tekrarlanan arka duvar; yakın yamaçta şelale akar.
    private func addWall(depth: Int, top: CGFloat, factor: CGFloat, z: CGFloat) {
        let width = max(size.width, 420) * 1.1
        let height = top - riverY + 26
        let image = GameArt.canyonWall(width: width, height: height, depth: depth)
        let tiles = (0..<2).map { i in
            let tile = addSprite(image, at: CGPoint(x: width * CGFloat(i), y: riverY - 26), z: z, anchor: .zero)
            if depth == 1 { addWaterfall(to: tile, x: width * 0.47, height: height * 0.72) }
            return tile
        }
        backdrops.append(Backdrop(tiles: tiles, width: width, factor: factor))
    }

    private func addWaterfall(to tile: SKSpriteNode, x: CGFloat, height: CGFloat) {
        let fall = SKSpriteNode(color: .white, size: CGSize(width: 44, height: height))
        fall.anchorPoint = CGPoint(x: 0.5, y: 0)
        fall.position = CGPoint(x: x, y: 16)
        fall.zPosition = 0.5
        fall.shader = SKShader(source: GameArt.waterfallShader)
        tile.addChild(fall)
        let mist = makeEmitter(GameArt.softDot, rate: 9, lifetime: 1.6, speed: 16, angle: .pi / 2, spread: 2.4, scale: 0.7, scaleSpeed: 0.4, alpha: 0.5, alphaSpeed: -0.3)
        mist.particlePositionRange = CGVector(dx: 50, dy: 6)
        mist.position = CGPoint(x: x, y: 24)
        mist.zPosition = 0.8
        tile.addChild(mist)
    }

    private func addRiver() {
        let water = addSprite(GameArt.river(width: size.width, height: riverY), z: -10, anchor: .zero)
        water.size = CGSize(width: size.width, height: riverY)
        for (color, y, z, duration, height) in [(0x5FD0E2, 8, -9, 5.0, 40), (0x2C9FC4, -30, 7, 3.6, 62)] as [(UInt32, CGFloat, CGFloat, Double, CGFloat)] {
            let wave = addSprite(GameArt.waveStrip(width: size.width, period: 84, height: height, color: color, foam: true), at: CGPoint(x: -84, y: riverY + y), z: z, anchor: CGPoint(x: 0, y: 1))
            wave.run(.repeatForever(.sequence([.moveBy(x: 84, y: 0, duration: duration), .moveBy(x: -84, y: 0, duration: 0)])))
        }
    }

    private func addBirds() {
        for i in 0..<3 {
            let bird = SKShapeNode()
            let wings = CGMutablePath()
            wings.move(to: CGPoint(x: -9, y: 4))
            wings.addQuadCurve(to: .zero, control: CGPoint(x: -4, y: 6))
            wings.addQuadCurve(to: CGPoint(x: 9, y: 4), control: CGPoint(x: 4, y: 6))
            bird.path = wings
            bird.strokeColor = UIColor(hex: 0x3E6C86)
            bird.lineWidth = 2.4
            bird.lineCap = .round
            bird.position = CGPoint(x: -40 - CGFloat(i) * 26, y: playTop - 46 - CGFloat(i % 2) * 16)
            bird.zPosition = -12
            bird.run(.repeatForever(.sequence([.scaleY(to: 0.3, duration: 0.24), .scaleY(to: 1, duration: 0.24)])))
            let trip = size.width + 160
            bird.run(.repeatForever(.sequence([.moveBy(x: trip, y: 26, duration: 17), .wait(forDuration: 4), .moveBy(x: -trip, y: -26, duration: 0)])))
            addChild(bird)
        }
    }

    // MARK: Kanyonlar

    private func pillarX(_ k: Int) -> CGFloat { size.width / 2 + (CGFloat(k) - 0.5) * spacing }

    /// `k`. sütun ile sağındaki köprü.
    private func addCanyon(_ k: Int) {
        guard canyons[k] == nil else { return }
        let pillar = addSprite(GameArt.canyonPillar(width: pillarWidth, height: deckY + GameArt.pillarDeck + 10, variant: ((k % 3) + 3) % 3),
                               to: world, at: CGPoint(x: pillarX(k), y: deckY + GameArt.pillarDeck), z: 2, anchor: CGPoint(x: 0.5, y: 1))
        let left = pillarX(k) + pillarWidth / 2
        let bridge = addSprite(GameArt.ropeBridge(span: span, gap: plankSize.width), to: world, at: CGPoint(x: left - GameArt.bridgeMargin, y: deckY + GameArt.bridgeDeck), z: 3, anchor: CGPoint(x: 0, y: 1))
        var nodes: [SKNode] = [pillar, bridge]
        let scale = min(1.15, pillarWidth / 110)
        let prop: SKSpriteNode
        if ((k % 2) + 2) % 2 == 0 {
            prop = addSprite(GameArt.cityTree, to: world, at: CGPoint(x: pillarX(k) - pillarWidth * 0.3, y: deckY - 2), z: 1, anchor: CGPoint(x: 0.5, y: 0))
        } else {
            prop = addSprite(GameArt.roadside(.palm), to: world, at: CGPoint(x: pillarX(k) + pillarWidth * 0.26, y: deckY - 4), z: 1, anchor: CGPoint(x: 0.5, y: 0.03))
            prop.setScale(0.5 * scale)
        }
        if prop.xScale == 1 { prop.setScale(scale) }
        prop.run(Self.sway(0.03, duration: 1.9))
        nodes.append(prop)
        canyons[k] = nodes
    }

    private func addSlot() {
        slot.path = CGPath(roundedRect: CGRect(x: -plankSize.width / 2, y: -plankSize.height / 2, width: plankSize.width, height: plankSize.height), cornerWidth: 11, cornerHeight: 11, transform: nil)
            .copy(dashingWithPhase: 0, lengths: [9, 7])
        slot.strokeColor = .white
        slot.lineWidth = 3.2
        slot.zPosition = 4
        slot.alpha = 0
        world.addChild(slot)
    }

    /// Eksik tahtaların yeri (`world` içinde).
    private var gapCenter: CGPoint {
        CGPoint(x: (pillarX(stage) + pillarX(stage + 1)) / 2, y: deckY - GameArt.bridgeSag(0.5, span: span) - 4)
    }

    // MARK: Kâşif

    private func addExplorer() {
        explorer.removeAllChildren()
        explorer.removeAllActions()
        explorer.zPosition = 6
        explorer.setScale(1)
        explorer.alpha = 1
        explorer.zRotation = 0
        explorer.position = CGPoint(x: pillarX(0), y: deckY)
        addSprite(GameArt.backpack, to: explorer, at: CGPoint(x: -21, y: 27), z: -1).setScale(0.86)
        let figure = addSprite(GameArt.creature(0), to: explorer, anchor: CGPoint(x: 0.5, y: 0.07))
        figure.size = CGSize(width: 62, height: 67)
        addSprite(GameArt.safariHat, to: figure, at: CGPoint(x: 0, y: 48), z: 1).size = CGSize(width: 56, height: 29)
        body = figure
        breathe()
        world.addChild(explorer)
    }

    private func breathe() {
        body?.removeAllActions()
        body?.setScale(1)
        body?.run(.repeatForever(.sequence([.scaleY(to: 0.95, duration: 0.55).withTiming(.easeInEaseOut), .scaleY(to: 1, duration: 0.55).withTiming(.easeInEaseOut)])))
    }

    /// Kâşifin basacağı nokta: `t` 0 soldaki sütunun kenarı, 1 sağdaki.
    private func deckPoint(_ t: CGFloat) -> CGPoint {
        CGPoint(x: pillarX(stage) + pillarWidth / 2 + span * t, y: deckY + 2 - GameArt.bridgeSag(min(max(t, 0), 1), span: span))
    }

    private func hop(to point: CGPoint, height: CGFloat = 26) -> SKAction {
        let duration = 0.17
        return .sequence([
            .run { [weak self] in
                guard let self else { return }
                self.impact(.light, intensity: 0.45)
                let start = self.explorer.position
                self.explorer.run(.customAction(withDuration: duration) { node, t in
                    let k = t / CGFloat(duration)
                    node.position = CGPoint(x: start.x + (point.x - start.x) * k, y: start.y + (point.y - start.y) * k + sin(k * .pi) * height)
                    node.zRotation = -sin(k * .pi * 2) * 0.1
                })
            },
            .wait(forDuration: duration + 0.02)
        ])
    }

    // MARK: Sorular

    override func roundChanged() {
        isPlacing = false
        dragged = nil
        for p in planks where p.node.parent === self {
            p.node.run(.sequence([.group([.moveBy(x: -size.width, y: 0, duration: 0.45).withTiming(.easeIn), .fadeOut(withDuration: 0.45)]), .removeFromParent()]))
        }
        planks = []
        slot.removeAllActions()
        slot.alpha = 0
        guard model?.phase != .finished else { return }
        if hasCrossed {
            hasCrossed = false
            stage += 1
            addCanyon(stage + 2)
            for (k, nodes) in canyons where k < stage - 1 {
                nodes.forEach { $0.run(.sequence([.wait(forDuration: 1), .removeFromParent()])) }
                canyons[k] = nil
            }
            panGoal = CGFloat(stage) * spacing
        }
        settleExplorer()
        run(.sequence([.wait(forDuration: 0.4), .run { [weak self] in self?.launchPlanks() }]))
    }

    private func settleExplorer() {
        explorer.removeAllActions()
        explorer.childNode(withName: "chute")?.removeFromParent()
        body?.texture = SKTexture(image: GameArt.creature(0))
        let home = CGPoint(x: pillarX(stage), y: deckY)
        if explorer.alpha < 1 || explorer.position.distance(to: home) > 6 {
            // Nehre düşen kâşif sütunun üstünde yeniden belirir.
            explorer.position = home
            explorer.alpha = 1
            explorer.zRotation = 0
            explorer.setScale(0.2)
            explorer.run(.sequence([.scale(to: 1.12, duration: 0.2), .scale(to: 1, duration: 0.1)]))
        }
        breathe()
    }

    private func launchPlanks() {
        guard let model, let q = model.current, planks.isEmpty else { return }
        if model.index == model.total - 1 { addTreasure() }
        slot.position = gapCenter
        slot.run(.repeatForever(.sequence([.fadeAlpha(to: 1, duration: 0.55), .fadeAlpha(to: 0.35, duration: 0.55)])))
        let lane = min(size.width / CGFloat(q.options.count), plankSize.width + 70)
        for i in 0..<q.options.count {
            let home = CGPoint(x: size.width / 2 + (CGFloat(i) - CGFloat(q.options.count - 1) / 2) * lane, y: bottomInset + 56 + (i == 1 ? -10 : 8))
            let node = SKNode()
            node.zPosition = 12
            let sprite = addSprite(GameArt.wordPlank(i, size: plankSize), to: node)
            let text = SKLabelNode()
            var fontSize: CGFloat = plankSize.width > 140 ? 21 : 18
            let word = q.options[i]
            while fontSize > 9, (word as NSString).size(withAttributes: [.font: Self.roundedFont(size: fontSize, weight: .heavy)]).width > plankSize.width - 30 { fontSize -= 0.5 }
            text.attributedText = NSAttributedString(string: word, attributes: [.font: Self.roundedFont(size: fontSize, weight: .heavy), .foregroundColor: UIColor(hex: 0x3F2410)])
            text.verticalAlignmentMode = .center
            text.horizontalAlignmentMode = .center
            text.zPosition = 2
            node.addChild(text)
            let ring = SKShapeNode(rect: CGRect(x: -plankSize.width / 2, y: -plankSize.height / 2, width: plankSize.width, height: plankSize.height), cornerRadius: 10)
            ring.lineWidth = 4.5
            ring.strokeColor = .clear
            ring.fillColor = .clear
            ring.zPosition = 1
            node.addChild(ring)
            node.position = CGPoint(x: home.x + size.width * 0.9, y: home.y)
            node.run(.sequence([.wait(forDuration: Double(i) * 0.09), .move(to: home, duration: 0.55).withTiming(.easeOut), .run { [weak node] in node?.run(Self.afloat(i), withKey: "afloat") }]))
            addChild(node)
            planks.append(Plank(index: i, node: node, sprite: sprite, ring: ring, home: home))
        }
    }

    private static func afloat(_ i: Int) -> SKAction {
        .group([bob(5, duration: 0.95 + Double(i) * 0.13), sway(0.03, duration: 1.2 + Double(i) * 0.17)])
    }

    /// Son kanyonun karşı kıyısında hazine bekler.
    private func addTreasure() {
        guard world.childNode(withName: "treasure-\(stage + 1)") == nil else { return }
        let chest = addSprite(GameArt.treasureChest, to: world, at: CGPoint(x: pillarX(stage + 1) + pillarWidth * 0.2, y: deckY - 3), z: 5, anchor: CGPoint(x: 0.5, y: 0.06))
        chest.name = "treasure-\(stage + 1)"
        chest.setScale(0.74)
        canyons[stage + 1]?.append(chest)
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), model?.phase == .aiming, !isPlacing, dragged == nil,
              let i = planks.indices.first(where: { i in
                  let q = planks[i].node.position
                  return abs(p.x - q.x) < plankSize.width / 2 + 5 && abs(p.y - q.y) < plankSize.height / 2 + 16
              }) else { return }
        model?.markStarted()
        dragged = i
        dragStart = p
        let node = planks[i].node
        dragOffset = node.position - p
        node.removeAllActions()
        node.zPosition = 24
        node.run(.group([.scale(to: 1.1, duration: 0.1), .rotate(toAngle: 0, duration: 0.1)]))
        impact(.light, intensity: 0.7)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let i = dragged, let p = touches.first?.location(in: self) else { return }
        planks[i].node.position = p + dragOffset
        slot.strokeColor = isOverGap(planks[i].node.position) ? UIColor(hex: 0xFFE27A) : .white
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let i = dragged else { return }
        dragged = nil
        slot.strokeColor = .white
        let p = touches.first?.location(in: self) ?? dragStart
        // Dokunup bırakmak da yeter: kalas kendi uçar.
        if p.distance(to: dragStart) < 12 || isOverGap(planks[i].node.position) { place(i) } else { release(i) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let i = dragged else { return }
        dragged = nil
        slot.strokeColor = .white
        release(i)
    }

    private func isOverGap(_ p: CGPoint) -> Bool {
        let gap = world.convert(gapCenter, to: self)
        return abs(p.x - gap.x) < plankSize.width * 0.75 && abs(p.y - gap.y) < 78
    }

    private func release(_ i: Int) {
        let p = planks[i]
        p.node.run(.sequence([
            .group([.move(to: p.home, duration: 0.28).withTiming(.easeInEaseOut), .scale(to: 1, duration: 0.2)]),
            .run { p.node.zPosition = 12; p.node.run(Self.afloat(i), withKey: "afloat") }
        ]))
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        if abs(panGoal - pan) > 0.2 {
            pan += (panGoal - pan) * min(1, dt * 4.6)
        } else {
            pan = panGoal
        }
        world.position.x = -pan
        for layer in backdrops {
            let shift = (pan * layer.factor).truncatingRemainder(dividingBy: layer.width)
            for (i, tile) in layer.tiles.enumerated() { tile.position.x = CGFloat(i) * layer.width - shift }
        }
    }

    // MARK: Sonuç

    private func place(_ i: Int) {
        guard model?.phase == .aiming, !isPlacing else { return }
        isPlacing = true
        let node = planks[i].node
        node.removeAllActions()
        node.zPosition = 24
        node.run(.sequence([
            .group([.move(to: world.convert(gapCenter, to: self), duration: 0.24).withTiming(.easeInEaseOut), .rotate(toAngle: 0, duration: 0.12), .scale(to: 1, duration: 0.24)]),
            .run { [weak self] in self?.placed(i) }
        ]))
    }

    private func placed(_ i: Int) {
        guard let model, let q = model.current, model.phase == .aiming, planks.indices.contains(i), let word = q.word else { return }
        let p = planks[i]
        p.node.removeFromParent()
        p.node.position = gapCenter
        p.node.zPosition = 5
        world.addChild(p.node)
        slot.removeAllActions()
        slot.alpha = 0
        impact(.medium, intensity: 1)
        dust(at: world.convert(gapCenter, to: self))
        model.hit(target: p.index)
        if p.index == q.answerIndex {
            tint(p, Self.correctGreen)
            model.speak(word.term)
            hasCrossed = true
            showPointsIfCorrect(at: world.convert(gapCenter, to: self) + CGPoint(x: 0, y: 66))
            cross()
        } else {
            for other in planks where other.index == q.answerIndex {
                tint(other, Self.correctGreen)
                other.node.run(.repeat(.sequence([.scale(to: 1.14, duration: 0.18), .scale(to: 1, duration: 0.2)]), count: 3))
            }
            tint(p, Self.wrongRed)
            fall(from: p)
        }
    }

    private func tint(_ p: Plank, _ color: UIColor) {
        p.ring.strokeColor = color
        p.sprite.color = color
        p.sprite.colorBlendFactor = 0.22
    }

    /// Kâşif köprüden karşıya zıplayarak geçer.
    private func cross() {
        let goal = CGPoint(x: pillarX(stage + 1), y: deckY)
        let steps = [deckPoint(-0.06), deckPoint(0.13), deckPoint(0.38), deckPoint(0.62), deckPoint(0.87), CGPoint(x: goal.x, y: goal.y)]
        explorer.run(.sequence(steps.map { hop(to: $0) } + [.run { [weak self] in
            guard let self else { return }
            self.confetti(at: self.world.convert(goal, to: self) + CGPoint(x: 0, y: 60))
            self.explorer.run(.sequence([.moveBy(x: 0, y: 20, duration: 0.14).withTiming(.easeOut), .moveBy(x: 0, y: -20, duration: 0.14).withTiming(.easeIn)]))
            if let chest = self.world.childNode(withName: "treasure-\(self.stage + 1)") {
                chest.run(.sequence([.scale(to: 1, duration: 0.16), .scale(to: 0.82, duration: 0.14)]))
                self.poof(at: self.world.convert(chest.position, to: self) + CGPoint(x: 0, y: 24), color: UIColor(hex: 0xFFE27A), count: 14, spread: 60)
            }
        }]))
    }

    /// Yanlış kalas kâşifin altında kırılır; paraşüt açılır.
    private func fall(from plank: Plank) {
        explorer.run(.sequence([
            hop(to: deckPoint(-0.06)), hop(to: deckPoint(0.13)), hop(to: deckPoint(0.46)),
            .run { [weak self] in self?.snap(plank) },
            .wait(forDuration: 0.12),
            .moveBy(x: 0, y: -46, duration: 0.2).withTiming(.easeIn),
            .run { [weak self] in self?.openChute() },
            .group([.moveTo(y: riverY - 30, duration: 1.15).withTiming(.easeOut), .sequence([.rotate(toAngle: 0.14, duration: 0.38), .rotate(toAngle: -0.14, duration: 0.42), .rotate(toAngle: 0, duration: 0.3)])]),
            .run { [weak self] in
                guard let self else { return }
                self.ripple(at: self.world.convert(CGPoint(x: self.explorer.position.x, y: self.riverY - 6), to: self), color: .white, from: 20, to: 150, duration: 0.6, squash: 0.3)
            },
            .fadeOut(withDuration: 0.2)
        ]))
    }

    private func openChute() {
        let chute = addSprite(GameArt.parachute, to: explorer, at: CGPoint(x: 0, y: 46), z: -2, anchor: CGPoint(x: 0.5, y: 0))
        chute.name = "chute"
        chute.setScale(0.1)
        chute.run(.sequence([.scale(to: 1.1, duration: 0.14), .scale(to: 0.96, duration: 0.1)]))
        impact(.soft, intensity: 0.8)
    }

    private func snap(_ plank: Plank) {
        impact(.heavy, intensity: 1)
        quake(4)
        body?.texture = SKTexture(image: GameArt.creature(0, dizzy: true))
        let point = plank.node.position
        splinters(at: world.convert(point, to: self), color: UIColor(hex: 0xC98C4C), count: 12, spread: 80)
        let texture = SKTexture(image: GameArt.wordPlank(plank.index, size: plankSize))
        for side in [0, 1] as [CGFloat] {
            let half = SKSpriteNode(texture: SKTexture(rect: CGRect(x: side * 0.5, y: 0, width: 0.5, height: 1), in: texture))
            half.position = CGPoint(x: point.x + (side - 0.5) * plankSize.width / 2, y: point.y)
            half.zPosition = 5
            world.addChild(half)
            half.run(.sequence([
                .group([.rotate(byAngle: side == 0 ? -1.3 : 1.3, duration: 0.8), .moveTo(y: riverY - 40, duration: 0.8).withTiming(.easeIn)]),
                .fadeOut(withDuration: 0.15), .removeFromParent()
            ]))
        }
        plank.node.removeFromParent()
    }
}
