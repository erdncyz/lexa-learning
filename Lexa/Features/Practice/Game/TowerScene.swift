import SpriteKit
import UIKit

/// Kule Yap: vincin taşıdığı üç kat sırayla kulenin üstünden geçer, ekrana dokununca o an üstteki kat
/// bırakılır. Doğru kat kuleye eklenir; yanlış kat devrilir, kenara denk gelen kat düşüp can götürür.
final class TowerScene: WordGameScene {
    private struct Block {
        let index: Int
        let style: Int
        let node: SKNode
        let sling: SKNode
        let label: SKNode
        let background: SKShapeNode
        /// Dolap beygiri gibi dönen hat üzerindeki yeri (0…`loop`).
        var slot: CGFloat
        var isHanging = true
    }

    private struct Floor {
        let style: Int
        let word: String
        let x: CGFloat
    }

    /// Kule yükseldikçe aşağı kayan yer: zemin ve katlar.
    private let world = SKNode()
    private let guide = SKShapeNode()
    private var sky: SKSpriteNode?
    private var layers: [(node: SKNode, factor: CGFloat)] = []
    private var blocks: [Block] = []
    private var floorNodes: [SKNode] = []
    /// Kuleye eklenen katlar; ekran dönünce kule bunlardan yeniden kurulur.
    private var floors: [Floor] = []

    private var blockSize = GameArt.floorBase
    private var railY: CGFloat = 0
    private var hangY: CGFloat = 0
    private var lobbyTop: CGFloat = 0
    private var towerX: CGFloat = 0
    /// Kulenin tepesi (`world` içinde).
    private var towerTop: CGFloat = 0
    private var scroll: CGFloat = 0
    private var scrollGoal: CGFloat = 0
    private var skyRise: CGFloat = 0
    private var loop: CGFloat = 1
    private var direction: CGFloat = 1
    private var isMoving = false
    private var isDropping = false

    /// Bu kadar ortalanırsa "tam isabet".
    private var perfectRange: CGFloat { blockSize.width * 0.075 }

    // MARK: Kurulum

    override func buildScene() {
        world.removeAllChildren()
        world.position = .zero
        layers = []
        blocks = []
        floorNodes = []
        isMoving = false
        isDropping = false
        if model?.index == 0 { floors = [] }

        let width = min(size.width * 0.33, playTop * 0.24, 190)
        blockSize = CGSize(width: width, height: width * GameArt.floorBase.height / GameArt.floorBase.width)
        let rope = blockSize.height * 0.42
        railY = playTop - 16
        hangY = railY - rope - 12 - blockSize.height / 2
        loop = max(size.width + blockSize.width + 24, blockSize.width * 3.5)
        backgroundColor = UIColor(hex: 0x8CCBF2)

        let sky = addSprite(GameArt.towerSky, z: -30, anchor: .zero)
        sky.size = CGSize(width: size.width, height: size.height * 2.6)
        self.sky = sky
        addStars(to: sky)

        let ground = bottomInset + 58
        addLayer(GameArt.skyline(width: size.width, height: playTop * 0.5, depth: 0), bottom: ground + 4, factor: 0.25, z: -20)
        addAir()
        addLayer(GameArt.skyline(width: size.width, height: playTop * 0.34, depth: 1), bottom: ground, factor: 0.5, z: -16)
        world.zPosition = 0
        addChild(world)
        addStreet(ground: ground)

        towerX = size.width / 2
        let lobby = CGSize(width: blockSize.width * 1.26, height: blockSize.width * 1.26 * 72 / 170)
        addSprite(GameArt.towerLobby(size: lobby), to: world, at: CGPoint(x: towerX, y: ground - 4), z: 4, anchor: CGPoint(x: 0.5, y: 0))
        lobbyTop = ground - 4 + lobby.height - 3
        towerTop = lobbyTop
        for floor in floors { restore(floor) }
        updateScrollGoal()
        scroll = scrollGoal
        skyRise = skyGoal
        applyScroll()

        let beam = addSprite(GameArt.craneBeam(width: size.width), at: CGPoint(x: size.width / 2, y: railY), z: 14)
        beam.name = "beam"
        addGuide()
        hangBlocks()
    }

    private func addStars(to sky: SKSpriteNode) {
        for i in 0..<46 {
            let near = i.isMultiple(of: 5)
            let star = addSprite(near ? GameArt.sparkle : GameArt.softDot, to: sky, at: CGPoint(x: .random(in: 0...size.width), y: sky.size.height * .random(in: 0.72...0.995)), z: 1)
            let side: CGFloat = near ? .random(in: 10...17) : .random(in: 3...6)
            star.size = CGSize(width: side, height: side)
            star.run(.repeatForever(.sequence([.fadeAlpha(to: 0.3, duration: .random(in: 0.7...1.8)), .fadeAlpha(to: 0.95, duration: .random(in: 0.7...1.8))])))
        }
        let moon = addSprite(GameArt.moon, to: sky, at: CGPoint(x: size.width * 0.8, y: sky.size.height * 0.86), z: 2)
        moon.setScale(1.15)
    }

    private func addLayer(_ image: UIImage, bottom: CGFloat, factor: CGFloat, z: CGFloat) {
        let node = SKNode()
        node.zPosition = z
        addSprite(image, to: node, at: CGPoint(x: 0, y: bottom), anchor: .zero)
        addChild(node)
        layers.append((node, factor))
    }

    /// Bulutlar ve pankartlı uçak: kule yükseldikçe aralarından geçilir.
    private func addAir() {
        let air = SKNode()
        air.zPosition = -18
        for i in 0..<9 {
            let cloud = addSprite(GameArt.cloud(i % 3), to: air, at: CGPoint(x: .random(in: 0...size.width), y: playTop * (0.5 + 0.17 * CGFloat(i))))
            cloud.setScale(.random(in: 0.5...0.9))
            cloud.alpha = 0.92
            clouds.append((cloud, .random(in: 5...13)))
        }
        let plane = addSprite(GameArt.bannerPlane, to: air, at: CGPoint(x: -120, y: playTop * 0.72), z: 1)
        plane.setScale(0.8)
        let trip = size.width + 260
        plane.run(.repeatForever(.sequence([.moveBy(x: trip, y: 34, duration: 13), .wait(forDuration: 5), .moveBy(x: -trip, y: 60, duration: 0)])))
        addChild(air)
        layers.append((air, 0.4))
    }

    private func addStreet(ground: CGFloat) {
        addSprite(GameArt.street(width: size.width, height: ground + 12), to: world, at: CGPoint(x: 0, y: ground + 10), z: 1, anchor: CGPoint(x: 0, y: 1))
        for (x, scale) in [(0.07, 0.85), (0.2, 0.62), (0.82, 0.7), (0.95, 0.95)] as [(CGFloat, CGFloat)] {
            let tree = addSprite(GameArt.cityTree, to: world, at: CGPoint(x: size.width * x, y: ground - 2), z: 2, anchor: CGPoint(x: 0.5, y: 0))
            tree.setScale(scale)
            tree.run(Self.sway(0.025, duration: 1.8 + Double(x)))
        }
    }

    private func addGuide() {
        let box = CGRect(x: -blockSize.width / 2, y: 0, width: blockSize.width, height: blockSize.height)
        guide.path = CGPath(roundedRect: box, cornerWidth: 9, cornerHeight: 9, transform: nil).copy(dashingWithPhase: 0, lengths: [9, 7])
        guide.strokeColor = .white
        guide.lineWidth = 3
        guide.zPosition = 6
        guide.alpha = 0
        world.addChild(guide)
    }

    // MARK: Sorular

    override func roundChanged() {
        isMoving = false
        isDropping = false
        blocks.filter(\.isHanging).forEach { retract($0) }
        blocks = []
        guide.run(.fadeOut(withDuration: 0.15))
        guard let model, model.phase != .finished else { return }
        if model.index == 0 { resetTower() }
        run(.sequence([.wait(forDuration: model.index == 0 ? 0.7 : 0.3), .run { [weak self] in self?.hangBlocks() }]))
    }

    private func retract(_ b: Block) {
        for node in [b.node, b.sling] {
            node.run(.sequence([.group([.moveBy(x: 0, y: 60, duration: 0.2), .fadeOut(withDuration: 0.2)]), .removeFromParent()]))
        }
    }

    /// Baştan oynanırken katlar yukarıdan aşağı sökülür.
    private func resetTower() {
        for (i, node) in floorNodes.reversed().enumerated() {
            node.run(.sequence([.wait(forDuration: Double(i) * 0.05), .group([.scale(to: 0.2, duration: 0.2), .fadeOut(withDuration: 0.2)]), .removeFromParent()]))
        }
        floorNodes = []
        floors = []
        towerX = size.width / 2
        towerTop = lobbyTop
        updateScrollGoal()
    }

    private func hangBlocks() {
        guard let model, let q = model.current, blocks.isEmpty else { return }
        direction = model.round.isMultiple(of: 2) ? 1 : -1
        let count = q.options.count
        // İlk blok ekranın ortasına gelmeden önce oyuncu üçünü de görebilsin.
        let start = loop * 0.18 + .random(in: 0...loop * 0.2)
        for i in 0..<count {
            let style = (model.round + i * 2) % GameArt.floorStyles.count
            let node = SKNode()
            node.zPosition = 12
            addSprite(GameArt.towerFloor(style, size: blockSize), to: node)
            let (label, background) = addSign(q.options[i], style: style, to: node)
            let sling = SKNode()
            sling.zPosition = 11
            addSprite(GameArt.craneSling(width: blockSize.width, rope: blockSize.height * 0.42), to: sling, anchor: CGPoint(x: 0.5, y: 1))
            addChild(node)
            addChild(sling)
            blocks.append(Block(index: i, style: style, node: node, sling: sling, label: label, background: background,
                                slot: (start + loop * CGFloat(i) / CGFloat(count)).truncatingRemainder(dividingBy: loop)))
        }
        placeBlocks(time: 0)
        for b in blocks {
            for node in [b.node, b.sling] {
                node.alpha = 0
                node.run(.fadeIn(withDuration: 0.3))
            }
        }
        guide.position = CGPoint(x: towerX, y: towerTop)
        guide.run(.repeatForever(.sequence([.fadeAlpha(to: 0.9, duration: 0.5), .fadeAlpha(to: 0.4, duration: 0.5)])))
        isMoving = true
    }

    /// Katın alt yarısındaki tabela. Uzun metin kattan taşmasın diye tabela küçülür.
    private func addSign(_ text: String, style: Int, to node: SKNode) -> (SKNode, SKShapeNode) {
        let (label, background) = makeLabel(text, ring: UIColor(hex: GameArt.floorStyles[style].ring), maxWidth: blockSize.width - 4, boost: blockSize.width > 160 ? labelBoost : 0)
        let box = labelSize(label)
        let holder = SKNode()
        let scale = min(1, (blockSize.height - 6) / box.height)
        holder.setScale(scale)
        holder.position = CGPoint(x: 0, y: min(0, -blockSize.height / 2 + 5 + box.height * scale / 2))
        holder.zPosition = 1
        holder.name = "sign"
        holder.addChild(label)
        node.addChild(holder)
        return (label, background)
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        if abs(scrollGoal - scroll) > 0.1 || abs(skyGoal - skyRise) > 0.001 {
            scroll += (scrollGoal - scroll) * min(1, dt * 4.5)
            skyRise += (skyGoal - skyRise) * min(1, dt * 2)
            applyScroll()
        }
        guard isMoving else { return }
        let period = (model?.index == 0 ? 8 : 7) - difficulty * 2.4
        for i in blocks.indices {
            blocks[i].slot = (blocks[i].slot + loop / period * dt).truncatingRemainder(dividingBy: loop)
        }
        placeBlocks(time: time)
        let isAligned = blocks.contains { $0.isHanging && abs($0.node.position.x - towerX) < perfectRange }
        guide.strokeColor = isAligned ? UIColor(hex: 0xFFE27A) : .white
    }

    private func placeBlocks(time: TimeInterval) {
        for (i, b) in blocks.enumerated() {
            let along = b.slot - blockSize.width / 2 - 12
            let x = direction > 0 ? along : size.width - along
            b.sling.position = CGPoint(x: x, y: railY - 8)
            guard b.isHanging else { continue }
            b.node.position = CGPoint(x: x, y: hangY)
            b.node.zRotation = sin(CGFloat(time.truncatingRemainder(dividingBy: 1000)) * 2.4 + CGFloat(i) * 2) * 0.022
        }
    }

    private var skyGoal: CGFloat { min(1, CGFloat(floors.count) / 8) }

    private func updateScrollGoal() {
        let highest = hangY - blockSize.height * 1.85
        scrollGoal = max(0, towerTop - highest)
    }

    private func applyScroll() {
        world.position.y = -scroll
        for layer in layers { layer.node.position.y = -scroll * layer.factor }
        if let sky { sky.position.y = -skyRise * (sky.size.height - size.height) }
    }

    // MARK: Bırakma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop + 20, isMoving, !isDropping, model?.phase == .aiming,
              let i = blocks.indices.filter({ blocks[$0].isHanging }).min(by: { abs(blocks[$0].node.position.x - towerX) < abs(blocks[$1].node.position.x - towerX) }) else { return }
        // Kulenin üstünde hiç kat yokken dokunmak ceza değildir.
        guard abs(blocks[i].node.position.x - towerX) < blockSize.width * 0.72 else {
            impact(.soft, intensity: 0.5)
            return
        }
        drop(i)
    }

    private func drop(_ i: Int) {
        isDropping = true
        model?.shotFired()
        impact(.light, intensity: 0.8)
        blocks[i].isHanging = false
        let b = blocks[i]
        b.node.removeAllActions()
        b.node.alpha = 1
        b.node.zRotation = 0
        let dx = b.node.position.x - towerX
        let landing = towerTop - scrollGoal + blockSize.height / 2
        let duration = sqrt(2 * max(20, b.node.position.y - landing) / 2000)
        b.node.run(.sequence([.moveTo(y: landing, duration: Double(duration)).withTiming(.easeIn), .run { [weak self] in self?.land(i, dx: dx) }]))
    }

    private func land(_ i: Int, dx: CGFloat) {
        guard let model, let q = model.current, model.phase == .aiming, blocks.indices.contains(i) else { return }
        let b = blocks[i]
        let contact = CGPoint(x: b.node.position.x, y: b.node.position.y - blockSize.height / 2)
        dust(at: CGPoint(x: contact.x - blockSize.width * 0.4, y: contact.y))
        dust(at: CGPoint(x: contact.x + blockSize.width * 0.4, y: contact.y))
        guard abs(dx) <= blockSize.width * 0.5 else {
            let canRetry = model.missed()
            topple(b.node, side: dx > 0 ? 1 : -1)
            if canRetry {
                run(.sequence([.wait(forDuration: 0.9), .run { [weak self] in self?.rehang(i) }]))
            } else {
                showAnswer(q.answerIndex)
            }
            return
        }
        let isPerfect = abs(dx) <= perfectRange
        model.hit(target: b.index, bonus: isPerfect ? 50 : 0)
        guide.removeAllActions()
        guide.run(.fadeOut(withDuration: 0.1))
        wobble()
        if b.index == q.answerIndex {
            impact(.medium, intensity: 1)
            settle(b, dx: isPerfect ? 0 : dx, word: q.isForward ? q.prompt : q.options[q.answerIndex])
            markCorrect(b.label, background: b.background, pulses: 2)
            let point = CGPoint(x: b.node.position.x, y: contact.y + blockSize.height * 0.5)
            showPointsIfCorrect(at: point + CGPoint(x: 0, y: blockSize.height * 0.5))
            confetti(at: point)
            if isPerfect {
                floatingText(L10n.text("Tam isabet!"), at: point + CGPoint(x: 0, y: blockSize.height * 1.3), color: UIColor(hex: 0xE58A00))
                ripple(at: contact, color: UIColor(hex: 0xFFE27A), from: blockSize.width, to: blockSize.width * 2.3, duration: 0.5, squash: 0.3)
            }
            blocks.filter(\.isHanging).forEach { retract($0) }
            b.sling.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
            isMoving = false
        } else {
            impact(.heavy, intensity: 1)
            quake(5)
            markWrong(b.label, background: b.background)
            splinters(at: contact, color: UIColor(hex: GameArt.floorStyles[b.style].wall[1]), count: 10, spread: 90)
            b.node.run(.sequence([.rotate(toAngle: 0.05, duration: 0.07), .rotate(toAngle: -0.05, duration: 0.09), .rotate(toAngle: 0.03, duration: 0.07), .wait(forDuration: 0.12), .run { [weak self] in
                self?.topple(b.node, side: dx > 0 ? 1 : -1)
            }]))
            showAnswer(q.answerIndex)
        }
    }

    /// Doğru kat kuleye katılır; tabelasında artık öğrenilen kelime yazar.
    private func settle(_ b: Block, dx: CGFloat, word: String) {
        let limit = min(size.width * 0.1, 60)
        let x = min(max(towerX + dx * 0.75, size.width / 2 - limit), size.width / 2 + limit)
        let y = towerTop + blockSize.height / 2 - 1
        b.node.removeAllActions()
        b.node.removeFromParent()
        b.node.position = world.convert(b.node.position, from: self)
        b.node.zPosition = 5
        world.addChild(b.node)
        b.node.run(.group([
            .move(to: CGPoint(x: x, y: y), duration: 0.14).withTiming(.easeOut),
            .sequence([.scaleY(to: 0.86, duration: 0.07), .scaleY(to: 1.05, duration: 0.12), .scaleY(to: 1, duration: 0.1)])
        ]))
        b.node.run(.sequence([.wait(forDuration: 1), .run { [weak self] in self?.rename(b.node, word: word, style: b.style) }]))
        floorNodes.append(b.node)
        floors.append(Floor(style: b.style, word: word, x: x - size.width / 2))
        towerX = x
        towerTop += blockSize.height - 2
        if model?.index == (model?.total ?? 0) - 1 { raiseFlag() }
        run(.sequence([.wait(forDuration: 0.75), .run { [weak self] in self?.updateScrollGoal() }]))
    }

    private func rename(_ node: SKNode, word: String, style: Int) {
        node.childNode(withName: "sign")?.removeFromParent()
        _ = addSign(word, style: style, to: node)
    }

    /// Ekran döndüğünde önceki katlar yeni ölçülerle yeniden dizilir.
    private func restore(_ floor: Floor) {
        let node = SKNode()
        addSprite(GameArt.towerFloor(floor.style, size: blockSize), to: node)
        _ = addSign(floor.word, style: floor.style, to: node)
        node.position = CGPoint(x: size.width / 2 + floor.x, y: towerTop + blockSize.height / 2 - 1)
        node.zPosition = 5
        world.addChild(node)
        floorNodes.append(node)
        towerX = node.position.x
        towerTop += blockSize.height - 2
    }

    private func raiseFlag() {
        let flag = addSprite(GameArt.rooftop, to: world, at: CGPoint(x: towerX, y: towerTop - 6), z: 4, anchor: CGPoint(x: 0.5, y: 0))
        flag.setScale(0)
        flag.run(.sequence([.wait(forDuration: 0.4), .scale(to: 1.15, duration: 0.2), .scale(to: 1, duration: 0.12)]))
        floorNodes.append(flag)
    }

    /// Kule darbeyle esner: üst katlar daha çok oynar.
    private func wobble() {
        for (i, node) in floorNodes.enumerated() {
            let reach = CGFloat(i + 1) * 0.7
            node.run(.sequence([.moveBy(x: reach, y: 0, duration: 0.07), .moveBy(x: -reach * 2, y: 0, duration: 0.11), .moveBy(x: reach * 1.5, y: 0, duration: 0.1), .moveBy(x: -reach * 0.5, y: 0, duration: 0.09)]))
        }
    }

    private func topple(_ node: SKNode, side: CGFloat) {
        node.zPosition = 20
        node.run(.sequence([
            .group([.rotate(byAngle: -side * 2.6, duration: 0.85), .moveBy(x: side * blockSize.width * 0.95, y: 0, duration: 0.85).withTiming(.easeOut),
                    .moveTo(y: -blockSize.height, duration: 0.85).withTiming(.easeIn)]),
            .removeFromParent()
        ]))
    }

    /// Düşen kat vince yeniden asılır.
    private func rehang(_ i: Int) {
        guard let q = model?.current, model?.phase == .aiming, blocks.indices.contains(i), isDropping else { return }
        let old = blocks[i]
        let node = SKNode()
        node.zPosition = 12
        node.alpha = 0
        addSprite(GameArt.towerFloor(old.style, size: blockSize), to: node)
        let (label, background) = addSign(q.options[old.index], style: old.style, to: node)
        addChild(node)
        node.run(.fadeIn(withDuration: 0.25))
        blocks[i] = Block(index: old.index, style: old.style, node: node, sling: old.sling, label: label, background: background, slot: old.slot)
        isDropping = false
    }

    /// Yanlış cevaptan sonra doğru kat kulenin üstüne gelip yeşil yanar.
    private func showAnswer(_ answer: Int) {
        isMoving = false
        for b in blocks where b.isHanging {
            if b.index == answer {
                b.node.run(.group([.moveTo(x: towerX, duration: 0.4).withTiming(.easeInEaseOut), .rotate(toAngle: 0, duration: 0.2)]))
                b.sling.run(.moveTo(x: towerX, duration: 0.4).withTiming(.easeInEaseOut))
                markCorrect(b.label, background: b.background, pulses: 3)
            } else {
                retract(b)
            }
        }
        for b in blocks where !b.isHanging { b.sling.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()])) }
    }
}
