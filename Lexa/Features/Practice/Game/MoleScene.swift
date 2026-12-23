import SpriteKit
import UIKit

/// Köstebek Vurma: köstebekler ellerinde cevap tabelalarıyla rastgele yuvalardan çıkar ve saklanır.
/// Doğru tabelayı tutana vurmak gerekir; üç dalgada vurulmazsa bir can gider. Boş yere vurmak ücretsizdir.
final class MoleScene: WordGameScene {
    private struct Hole {
        let center: CGPoint
        let scale: CGFloat
        let z: CGFloat
    }

    private struct Mole {
        let index: Int
        let node: SKNode
        let sprite: SKSpriteNode
        let sign: SKNode
        let label: SKNode
        let background: SKShapeNode
        let hat: Int
        var hole: Int
        var isUp = false
    }

    private var holes: [Hole] = []
    private var moles: [Mole] = []
    private var holeWidth: CGFloat = 0
    private var wave = 0
    private var clock: CGFloat = 0
    private var stay: CGFloat = 3
    /// Dalga açık mı (köstebekler dışarıda), yoksa ara mı?
    private var isWaveOpen = false
    private var isRunning = false

    private static let waves = 3
    /// Köstebeğin saklanırken indiği derinlik (kendi boyuna oranla).
    private static let hidden: CGFloat = 0.92

    // MARK: Kurulum

    override func buildScene() {
        holes = []
        moles = []
        isRunning = false
        let lawnY = playTop - 34
        addBackdrop(GameArt.gardenBackground(size: size, lawn: size.height - lawnY))
        for i in 0..<3 {
            let cloud = addSprite(GameArt.cloud(i), at: CGPoint(x: size.width * (0.2 + 0.3 * CGFloat(i)), y: lawnY + 150 + CGFloat(i % 2) * 60), z: -15)
            cloud.setScale(0.65)
            clouds.append((cloud, 4 + CGFloat(i) * 2))
        }
        for (x, scale, delay) in [(0.06, 0.95, 1.7), (0.94, 1.05, 2.0), (0.83, 0.75, 1.5)] as [(CGFloat, CGFloat, Double)] {
            let flower = addSprite(GameArt.sunflower, at: CGPoint(x: size.width * x, y: lawnY - 6), z: -10, anchor: CGPoint(x: 0.5, y: 0))
            flower.setScale(scale)
            flower.run(Self.sway(0.05, duration: delay))
        }
        addButterflies(below: lawnY)

        let bottom = bottomInset + 34
        let rows = lawnY - bottom > 400 ? 3 : 2
        let cell = CGSize(width: min(size.width / 3, 230), height: (lawnY - bottom) / CGFloat(rows))
        holeWidth = min(cell.width * 0.9, cell.height * 0.86, 190)
        for row in 0..<rows {
            for column in 0..<3 {
                let depth = CGFloat(row) / CGFloat(max(1, rows - 1))
                let scale = holeWidth / GameArt.holeSize.width * (1 - depth * 0.1)
                let center = CGPoint(x: size.width / 2 + CGFloat(column - 1) * cell.width * (1 - depth * 0.05), y: bottom + cell.height * CGFloat(row) + 16)
                let z = CGFloat(rows - row) * 10
                addSprite(GameArt.moleHole, at: CGPoint(x: center.x, y: center.y), z: z - 5).setScale(scale)
                holes.append(Hole(center: CGPoint(x: center.x, y: center.y + 3 * scale), scale: scale, z: z))
            }
        }
        for (x, y) in [(0.34, 0.5), (0.66, 1.46), (0.33, 2.44)] as [(CGFloat, CGFloat)] where y < CGFloat(rows) {
            addSprite(GameArt.carrot, at: CGPoint(x: size.width * x, y: bottom + cell.height * y), z: 1).setScale(0.8)
        }
        spawnMoles()
    }

    private func addButterflies(below y: CGFloat) {
        for i in 0..<3 {
            let bug = addSprite(GameArt.butterfly(i), at: CGPoint(x: size.width * (0.2 + 0.3 * CGFloat(i)), y: y * (0.35 + 0.2 * CGFloat(i))), z: 44)
            bug.setScale(0.75)
            bug.run(.repeatForever(.sequence([.scaleX(to: 0.2, duration: 0.11), .scaleX(to: 0.75, duration: 0.11)])))
            let w = size.width
            let wander = SKAction.run { [weak bug] in
                guard let bug else { return }
                bug.run(.move(to: CGPoint(x: .random(in: 20...w - 20), y: .random(in: y * 0.12...y + 40)), duration: 3).withTiming(.easeInEaseOut))
            }
            bug.run(.repeatForever(.sequence([wander, .wait(forDuration: 3.2)])))
        }
    }

    // MARK: Sorular

    override func roundChanged() {
        isRunning = false
        for m in moles { remove(m) }
        moles = []
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.4), .run { [weak self] in self?.spawnMoles() }]))
    }

    private func remove(_ m: Mole) {
        m.sign.run(.sequence([.scale(to: 0, duration: 0.15), .removeFromParent()]))
        m.sprite.run(.moveTo(y: -m.sprite.size.height, duration: 0.2))
        m.node.run(.sequence([.wait(forDuration: 0.25), .removeFromParent()]))
    }

    private func spawnMoles() {
        guard let model, let q = model.current, moles.isEmpty else { return }
        let hats = [0, 1, 2].shuffled()
        let slot = min(size.width / 3, 230)
        for i in 0..<q.options.count {
            let node = SKNode()
            let width = holeWidth * 0.66
            let height = width * GameArt.moleSize.height / GameArt.moleSize.width
            let crop = SKCropNode()
            let mask = SKSpriteNode(texture: SKTexture(image: GameArt.moleMask(width: 120, height: 180, lip: 16)))
            mask.size = CGSize(width: holeWidth * 0.68, height: holeWidth * 0.68 * 1.5)
            mask.anchorPoint = CGPoint(x: 0.5, y: 0)
            mask.position = CGPoint(x: 0, y: -holeWidth * 0.1)
            crop.maskNode = mask
            let sprite = addSprite(GameArt.mole(hats[i % 3], dazed: false), to: crop, anchor: CGPoint(x: 0.5, y: 0))
            sprite.size = CGSize(width: width, height: height)
            sprite.position = CGPoint(x: 0, y: -height)
            node.addChild(crop)

            let (label, background) = makeLabel(q.options[i], ring: UIColor(hex: GameArt.signColors[i % 3]), maxWidth: slot - 6, boost: labelBoost)
            let sign = SKNode()
            let box = labelSize(label)
            let stick = SKShapeNode(rect: CGRect(x: -4, y: -20, width: 8, height: 34), cornerRadius: 3)
            stick.fillColor = UIColor(hex: 0xD59A5A)
            stick.strokeColor = UIColor(hex: 0x4E2C10)
            stick.lineWidth = 2
            // Sap köstebeğin arkasında kalır, tabela önde durur.
            stick.zPosition = -5
            label.position = CGPoint(x: 0, y: 8 + box.height / 2)
            sign.addChild(stick)
            sign.addChild(label)
            sign.zPosition = 4
            sign.setScale(0)
            node.addChild(sign)
            addChild(node)
            moles.append(Mole(index: i, node: node, sprite: sprite, sign: sign, label: label, background: background, hat: hats[i % 3], hole: -1))
        }
        wave = 0
        stay = (model.index == 0 ? 4.6 : 3.7) - difficulty * 1.6
        isWaveOpen = false
        clock = 0.15
        isRunning = true
    }

    // MARK: Dalgalar

    override func step(_ dt: CGFloat, time: TimeInterval) {
        guard isRunning, model?.phase == .aiming else { return }
        clock -= dt
        guard clock <= 0 else { return }
        if isWaveOpen {
            isWaveOpen = false
            if wave >= Self.waves {
                escaped()
            } else {
                for i in moles.indices { duck(i) }
                clock = 0.55
            }
        } else {
            openWave()
        }
    }

    private func openWave() {
        wave += 1
        isWaveOpen = true
        clock = stay * (wave == 1 ? 1.15 : 1)
        // Her köstebek bir öncekinden farklı bir yuvadan çıkar.
        var free = Array(holes.indices).shuffled()
        for i in moles.indices {
            let previous = moles[i].hole
            let pick = free.firstIndex { $0 != previous } ?? 0
            moles[i].hole = free.remove(at: pick)
            rise(i, delay: Double(i) * 0.1)
        }
    }

    private func rise(_ i: Int, delay: Double) {
        let m = moles[i], hole = holes[m.hole]
        m.node.position = hole.center
        m.node.zPosition = hole.z
        m.node.setScale(hole.scale / (holeWidth / GameArt.holeSize.width))
        m.sprite.removeAllActions()
        m.sprite.position.y = -m.sprite.size.height * Self.hidden - 20
        let top = -m.sprite.size.height * 0.2
        m.sprite.run(.sequence([
            .wait(forDuration: delay),
            .moveTo(y: top + 8, duration: 0.2).withTiming(.easeOut), .moveTo(y: top, duration: 0.1),
            .run { [weak self] in
                guard let self, self.moles.indices.contains(i) else { return }
                self.moles[i].isUp = true
                self.moles[i].sprite.run(Self.bob(3, duration: 0.5), withKey: "idle")
            }
        ]))
        // Tabela köstebek çıkınca açılır; kenar yuvalarda ekrandan taşmaz.
        let box = labelSize(m.label)
        let half = box.width / 2 * m.node.xScale
        let shift = min(0, size.width - 5 - half - hole.center.x) + max(0, 5 + half - hole.center.x)
        m.label.position.x = shift / m.node.xScale
        m.sign.position = CGPoint(x: 0, y: m.sprite.size.height * 0.72)
        m.sign.removeAllActions()
        m.sign.setScale(0)
        m.sign.run(.sequence([.wait(forDuration: delay + 0.14), .scale(to: 1.12, duration: 0.14).withTiming(.easeOut), .scale(to: 1, duration: 0.1)]))
        dust(at: CGPoint(x: hole.center.x, y: hole.center.y))
    }

    private func duck(_ i: Int) {
        guard moles[i].isUp else { return }
        moles[i].isUp = false
        let m = moles[i]
        m.sprite.removeAllActions()
        m.sign.run(.scale(to: 0, duration: 0.12))
        m.sprite.run(.sequence([.moveBy(x: 0, y: 7, duration: 0.07), .moveTo(y: -m.sprite.size.height * Self.hidden - 20, duration: 0.17).withTiming(.easeIn)]))
    }

    /// Son dalgada da vurulmadı: doğru tabela yukarıda kalıp yeşil yanar.
    private func escaped() {
        guard let model, let q = model.current else { return }
        isRunning = false
        model.timedOut()
        for i in moles.indices {
            if moles[i].index == q.answerIndex {
                markCorrect(moles[i].label, background: moles[i].background, pulses: 3)
            } else {
                duck(i)
            }
        }
    }

    // MARK: Vuruş

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop + 20, model?.phase == .aiming, isRunning else { return }
        model?.markStarted()
        guard let i = target(at: p) else {
            swing(at: p)
            run(.sequence([.wait(forDuration: 0.09), .run { [weak self] in self?.dust(at: p); self?.impact(.soft, intensity: 0.6) }]))
            return
        }
        whack(i)
    }

    /// Dokunulan köstebek: gövdesi ya da tabelası.
    private func target(at p: CGPoint) -> Int? {
        moles.indices.filter { moles[$0].isUp }.filter { i in
            let m = moles[i]
            let local = m.node.convert(p, from: self)
            let body = CGRect(x: -holeWidth * 0.36, y: -14, width: holeWidth * 0.72, height: m.sprite.size.height * 0.82)
            let box = labelSize(m.label)
            let signRect = CGRect(x: m.label.position.x - box.width / 2, y: m.sign.position.y, width: box.width, height: box.height + 16)
            return body.contains(local) || signRect.insetBy(dx: -4, dy: -4).contains(local)
        }
        // Üst üste binen tabelada öndeki (alttaki sıra) seçilir.
        .max { moles[$0].node.zPosition < moles[$1].node.zPosition }
    }

    private func swing(at p: CGPoint) {
        let mallet = addSprite(GameArt.mallet, to: effects, at: CGPoint(x: p.x + 52, y: p.y - 20), z: 8, anchor: CGPoint(x: 0.5, y: 0.06))
        mallet.setScale(0.9)
        mallet.zRotation = -0.5
        mallet.run(.sequence([
            .rotate(toAngle: 0.75, duration: 0.09).withTiming(.easeIn), .wait(forDuration: 0.12),
            .group([.rotate(toAngle: 0, duration: 0.16), .fadeOut(withDuration: 0.18)]), .removeFromParent()
        ]))
    }

    private func whack(_ i: Int) {
        guard let model, let q = model.current else { return }
        isRunning = false
        let m = moles[i]
        let head = m.node.convert(CGPoint(x: 0, y: m.sprite.size.height * 0.66), to: self)
        swing(at: head)
        model.hit(target: m.index)
        let isCorrect = m.index == q.answerIndex
        m.sprite.removeAllActions()
        run(.sequence([.wait(forDuration: 0.09), .run { [weak self] in
            guard let self else { return }
            m.sprite.texture = SKTexture(image: GameArt.mole(m.hat, dazed: true))
            m.sprite.run(.sequence([.scaleY(to: 0.72, duration: 0.06), .scaleY(to: 1.05, duration: 0.12), .scaleY(to: 1, duration: 0.08)]))
            self.impact(.heavy, intensity: 1)
            self.ripple(at: head, color: UIColor(hex: 0xFFE27A), from: 20, to: 130, duration: 0.35)
            self.orbitStars(above: m)
            if isCorrect {
                self.confetti(at: head)
                self.showPointsIfCorrect(at: head + CGPoint(x: 0, y: 40))
            } else {
                self.quake(4)
            }
        }]))
        if isCorrect {
            markCorrect(m.label, background: m.background, pulses: 2)
        } else {
            markWrong(m.label, background: m.background)
        }
        for k in moles.indices where k != i {
            if !isCorrect, moles[k].index == q.answerIndex {
                markCorrect(moles[k].label, background: moles[k].background, pulses: 3)
            } else {
                duck(k)
            }
        }
    }

    private func orbitStars(above m: Mole) {
        let orbit = SKNode()
        orbit.position = CGPoint(x: 0, y: m.sprite.size.height * 0.58)
        orbit.zPosition = 6
        for _ in 0..<3 {
            let star = addSprite(GameArt.sparkle, to: orbit)
            star.size = CGSize(width: 18, height: 18)
            star.color = UIColor(hex: 0xFFD23F)
            star.colorBlendFactor = 1
        }
        let radius = m.sprite.size.width * 0.42
        orbit.run(.repeatForever(.customAction(withDuration: 0.9) { node, t in
            for (k, star) in node.children.enumerated() {
                let a = (t / 0.9 + CGFloat(k) / 3) * .pi * 2
                star.position = CGPoint(x: cos(a) * radius, y: sin(a) * 7)
                star.zPosition = sin(a) > 0 ? -5 : 1
            }
        }))
        m.node.addChild(orbit)
    }
}
