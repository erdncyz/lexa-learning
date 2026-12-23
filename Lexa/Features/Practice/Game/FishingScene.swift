import SpriteKit
import UIKit

/// Balık Avı: parmak suda gezdikçe kanca onu izler, bırakınca tekneye döner.
/// Kancanın değdiği ilk balık yakalanır; doğru balığa öbürlerinin arasından geçerek ulaşılır.
final class FishingScene: WordGameScene {
    private struct Fish {
        let index: Int
        let node: SKNode
        /// Yüzdüğü yöne göre çevrilen parça (etiket çevrilmez).
        let figure: SKNode
        let label: SKNode
        let background: SKShapeNode
        let radius: CGSize
        let range: ClosedRange<CGFloat>
        let speed: CGFloat
        let baseY: CGFloat
        let phase: CGFloat
        var direction: CGFloat
        var isFree = true
    }

    private var fish: [Fish] = []
    private var surfaceY: CGFloat = 0
    private var floorY: CGFloat = 0

    private let boat = SKNode()
    private let rodTip = SKNode()
    private let hook = SKNode()
    private let fishingLine = SKShapeNode()
    private var angler: SKSpriteNode?
    private var boatX: CGFloat = 0
    /// Parmağın gösterdiği yer; parmak kalkınca nil olur ve kanca geri sarılır.
    private var target: CGPoint?
    /// Kancaya takılıp tekneye çekilen balık.
    private var landing: (node: SKNode, drop: CGFloat, splashed: Bool)?

    // MARK: Kurulum

    override func buildScene() {
        fish = []
        landing = nil
        target = nil
        surfaceY = playTop - 58
        floorY = max(64, bottomInset + 44)
        addBackdrop(GameArt.seaBackground(size: size, surface: size.height - surfaceY, floor: size.height - floorY))
        for i in 0..<2 {
            let cloud = addSprite(GameArt.cloud(i), at: CGPoint(x: size.width * (i == 0 ? 0.2 : 0.75), y: surfaceY + 96 + CGFloat(i) * 46), z: -18)
            cloud.setScale(0.6)
            clouds.append((cloud, 5 + CGFloat(i) * 3))
        }
        addLight()
        addSeabed()
        addSmallFry()
        addBoat()
        spawnFish()
    }

    private func addLight() {
        for i in 0..<5 {
            let ray = addSprite(GameArt.lightRay, at: CGPoint(x: size.width * (0.08 + 0.21 * CGFloat(i)), y: surfaceY), z: -14, anchor: CGPoint(x: 0.5, y: 1))
            ray.size = CGSize(width: CGFloat.random(in: 80...150), height: (surfaceY - floorY) * CGFloat.random(in: 0.75...1.05))
            ray.blendMode = .add
            ray.zRotation = -0.16 + CGFloat(i) * 0.07
            ray.alpha = 0.12
            let peak = CGFloat.random(in: 0.3...0.5)
            ray.run(.repeatForever(.sequence([
                .group([.fadeAlpha(to: peak, duration: 2.4 + Double(i) * 0.3), .rotate(byAngle: 0.05, duration: 2.4 + Double(i) * 0.3)]),
                .group([.fadeAlpha(to: 0.12, duration: 2.8), .rotate(byAngle: -0.05, duration: 2.8)])
            ])))
        }
        let bubbles = makeEmitter(GameArt.bubble, rate: 1.6, lifetime: 9, speed: 46, angle: .pi / 2, spread: 0.3, scale: 0.42, alpha: 0.75, alphaSpeed: -0.06)
        bubbles.position = CGPoint(x: size.width / 2, y: floorY)
        bubbles.particlePositionRange = CGVector(dx: size.width, dy: 0)
        bubbles.particleAction = .repeatForever(.sequence([.moveBy(x: 7, y: 0, duration: 0.7), .moveBy(x: -7, y: 0, duration: 0.7)]))
        bubbles.zPosition = -8
        bubbles.advanceSimulationTime(6)
        addChild(bubbles)
    }

    private func addSeabed() {
        let w = size.width
        for (i, x) in [0.05, 0.2, 0.83, 0.96].enumerated() {
            let weed = addSprite(GameArt.seaweed(i), at: CGPoint(x: w * x, y: floorY - 14), z: i.isMultiple(of: 2) ? -9 : 12, anchor: CGPoint(x: 0.5, y: 0))
            weed.setScale(i.isMultiple(of: 2) ? 0.95 : 0.7)
            weed.run(Self.sway(0.07, duration: 1.7 + Double(i) * 0.25))
        }
        addSprite(GameArt.coral(0), at: CGPoint(x: w * 0.34, y: floorY - 12), z: -9, anchor: CGPoint(x: 0.5, y: 0)).setScale(0.85)
        addSprite(GameArt.coral(1), at: CGPoint(x: w * 0.7, y: floorY - 16), z: -9, anchor: CGPoint(x: 0.5, y: 0)).setScale(0.75)
        addSprite(GameArt.treasureChest, at: CGPoint(x: w * 0.12, y: floorY - 24), z: 11, anchor: CGPoint(x: 0.5, y: 0)).zRotation = 0.08
        addSprite(GameArt.starfish, at: CGPoint(x: w * 0.9, y: floorY - 34), z: 11).zRotation = -0.3
        let crab = addSprite(GameArt.crab, at: CGPoint(x: w * 0.42, y: floorY - 26), z: 11)
        crab.setScale(0.8)
        let walk = w * 0.26
        crab.run(.repeatForever(.sequence([.moveBy(x: walk, y: 0, duration: 5), .wait(forDuration: 1.2), .moveBy(x: -walk, y: 0, duration: 5), .wait(forDuration: 0.8)])))
        crab.run(.repeatForever(.sequence([.rotate(toAngle: 0.07, duration: 0.14), .rotate(toAngle: -0.07, duration: 0.14)])))
    }

    /// Arkada gezen küçük balık sürüleri.
    private func addSmallFry() {
        for group in 0..<2 {
            let school = SKNode()
            for i in 0..<6 {
                let tiny = SKSpriteNode(texture: SKTexture(image: GameArt.fishBody(1)))
                tiny.size = CGSize(width: 17, height: 12)
                tiny.color = UIColor(hex: 0x0E4F86)
                tiny.colorBlendFactor = 1
                tiny.position = CGPoint(x: CGFloat(i % 3) * 25 + CGFloat(i / 3) * 12, y: CGFloat(i / 3) * 15 + CGFloat(i % 2) * 6)
                school.addChild(tiny)
            }
            let leftward = group == 1
            school.alpha = 0.3
            school.xScale = leftward ? -1 : 1
            school.zPosition = -12
            let y = floorY + (surfaceY - floorY) * (leftward ? 0.62 : 0.28)
            let from = CGPoint(x: leftward ? size.width + 100 : -100, y: y), to = CGPoint(x: leftward ? -100 : size.width + 100, y: y + 30)
            school.position = CGPoint(x: size.width * (leftward ? 0.7 : 0.25), y: y)
            addChild(school)
            school.run(.sequence([.move(to: to, duration: 14), .repeatForever(.sequence([.move(to: from, duration: 0), .move(to: to, duration: 26)]))]))
        }
    }

    private func addBoat() {
        boat.removeAllChildren()
        boat.removeAllActions()
        rodTip.removeFromParent()
        hook.removeAllChildren()
        boatX = size.width * 0.36
        boat.position = CGPoint(x: boatX, y: surfaceY + 8)
        boat.zPosition = 4
        addChild(boat)

        let angler = addSprite(GameArt.creature(2), to: boat, at: CGPoint(x: -16, y: 33), z: 0)
        angler.size = CGSize(width: 54, height: 58)
        addSprite(GameArt.strawHat, to: angler, at: CGPoint(x: 0, y: 22), z: 1).size = CGSize(width: 50, height: 24)
        self.angler = angler
        let rod = addSprite(GameArt.fishingRod, to: boat, at: CGPoint(x: 2, y: 12), z: 1, anchor: .zero)
        rodTip.position = CGPoint(x: GameArt.rodTip.x, y: GameArt.rodSize.height - GameArt.rodTip.y)
        rod.addChild(rodTip)
        addSprite(GameArt.boat, to: boat, at: .zero, z: 2)
        boat.run(Self.sway(0.035, duration: 1.5))

        // Arka dalga teknenin arkasında, ön dalga önünde kalır.
        for front in [false, true] {
            let period = size.width / (front ? 3 : 4)
            let strip = addSprite(GameArt.waveStrip(width: size.width, period: period, height: 46, color: front ? 0x4CCBDD : 0x8BE6EE, foam: front),
                                  at: CGPoint(x: 0, y: surfaceY + (front ? 10 : 15)), z: front ? 8 : 2, anchor: CGPoint(x: 0, y: 1))
            if !front { strip.position.x = -period }
            strip.run(.repeatForever(.sequence([.moveBy(x: front ? -period : period, y: 0, duration: front ? 3.4 : 5), .moveBy(x: front ? period : -period, y: 0, duration: 0)])))
        }

        fishingLine.strokeColor = UIColor.white.withAlphaComponent(0.9)
        fishingLine.lineWidth = 1.6
        fishingLine.zPosition = 9
        fishingLine.removeFromParent()
        addChild(fishingLine)
        addSprite(GameArt.fishHook, to: hook, at: CGPoint(x: 0, y: 14))
        hook.zPosition = 22
        hook.position = CGPoint(x: boatX + 80, y: surfaceY - 24)
        hook.removeFromParent()
        addChild(hook)
    }

    // MARK: Sorular

    override func roundChanged() {
        for f in fish where f.isFree { swimAway(f) }
        fish = []
        landing?.node.removeFromParent()
        landing = nil
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.3), .run { [weak self] in self?.spawnFish() }]))
    }

    private func spawnFish() {
        guard let model, let q = model.current, fish.isEmpty else { return }
        let count = q.options.count
        let bottom = floorY + 22, top = surfaceY - 34
        let lane = (top - bottom) / CGFloat(count)
        let styles = Array(GameArt.fishStyles.indices).shuffled()
        for i in 0..<count {
            let style = styles[i % styles.count]
            let maxWidth = min(210, size.width * 0.44)
            let (label, background) = makeLabel(q.options[i], ring: UIColor(hex: GameArt.fishStyles[style].ring), maxWidth: maxWidth, boost: labelBoost)
            let labelBox = labelSize(label)
            let height = max(38, min(66, lane - labelBox.height - 12))
            let scale = height / GameArt.fishSize.height
            let figure = makeFish(style)
            figure.setScale(scale)
            let node = SKNode()
            let block = height + 4 + labelBox.height
            figure.position = CGPoint(x: 0, y: block / 2 - height / 2)
            label.position = CGPoint(x: 0, y: -block / 2 + labelBox.height / 2)
            node.addChild(figure)
            node.addChild(label)
            let inset = max(labelBox.width / 2, GameArt.fishSize.width * scale * 0.7) + 8
            let range = inset...max(inset + 1, size.width - inset)
            let direction: CGFloat = Bool.random() ? 1 : -1
            // Üst sıradan alta: seçenek sırası üreticide dengeli karıştırılmıştır.
            let y = top - lane * (CGFloat(i) + 0.5)
            node.position = CGPoint(x: direction > 0 ? -inset : size.width + inset, y: y)
            node.zPosition = 14 + CGFloat(i)
            figure.xScale = scale * direction
            addChild(node)
            fish.append(Fish(index: i, node: node, figure: figure, label: label, background: background,
                             radius: CGSize(width: GameArt.fishSize.width * scale * 0.5, height: height * 0.5), range: range,
                             speed: CGFloat.random(in: 42...58) + difficulty * 42, baseY: y, phase: CGFloat.random(in: 0...6), direction: direction))
        }
    }

    private func makeFish(_ style: Int) -> SKNode {
        let figure = SKNode()
        let tail = addSprite(GameArt.fishTail(style), to: figure, at: CGPoint(x: -39, y: -2), z: 0, anchor: CGPoint(x: 0.95, y: 0.5))
        let beat = 0.17 + Double.random(in: 0...0.05)
        tail.run(.repeatForever(.sequence([.scaleX(to: 0.62, duration: beat).withTiming(.easeInEaseOut), .scaleX(to: 1.05, duration: beat).withTiming(.easeInEaseOut)])))
        addSprite(GameArt.fishBody(style), to: figure, z: 1)
        let fin = addSprite(GameArt.fishFin(style), to: figure, at: CGPoint(x: 10, y: -10), z: 2, anchor: CGPoint(x: 0.9, y: 0.6))
        fin.run(.repeatForever(.sequence([.rotate(toAngle: 0.35, duration: 0.3).withTiming(.easeInEaseOut), .rotate(toAngle: -0.25, duration: 0.3).withTiming(.easeInEaseOut)])))
        return figure
    }

    private func swimAway(_ f: Fish) {
        let distance = f.direction > 0 ? size.width + 160 - f.node.position.x : -160 - f.node.position.x
        f.label.run(.fadeOut(withDuration: 0.2))
        f.node.run(.sequence([.moveBy(x: distance, y: 0, duration: 0.55).withTiming(.easeIn), .removeFromParent()]))
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { follow(touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { follow(touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { target = nil }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { target = nil }

    private func follow(_ touches: Set<UITouch>) {
        guard let p = touches.first?.location(in: self), p.y < playTop, model?.phase == .aiming else { return }
        // Kanca parmağın biraz üstünde durur, altında kalıp görünmez olmaz.
        target = CGPoint(x: min(max(p.x, 14), size.width - 14), y: min(surfaceY - 16, max(floorY - 10, p.y + 24)))
        model?.markStarted()
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        moveFish(dt, time: CGFloat(time.truncatingRemainder(dividingBy: 1000)))
        moveHook(dt)
        if target != nil, landing == nil, model?.phase == .aiming,
           let i = fish.firstIndex(where: { $0.isFree && isTouching($0) }) {
            caught(i)
        }
    }

    private func moveFish(_ dt: CGFloat, time: CGFloat) {
        for i in fish.indices where fish[i].isFree {
            let f = fish[i]
            // Sahneye girerken hızlı yüzer: etiket bir an önce okunur.
            let isEntering = !f.range.contains(f.node.position.x)
            f.node.position.x += (isEntering ? 210 : f.speed) * f.direction * dt
            f.node.position.y = f.baseY + sin(time * 1.6 + f.phase) * 5
            let turnRight = f.direction < 0 && f.node.position.x < f.range.lowerBound
            let turnLeft = f.direction > 0 && f.node.position.x > f.range.upperBound
            if turnRight || turnLeft {
                fish[i].direction = -f.direction
                f.figure.run(.scaleX(to: f.figure.yScale * -f.direction, duration: 0.28).withTiming(.easeInEaseOut))
            }
        }
    }

    private func moveHook(_ dt: CGFloat) {
        let tip = rodTip.parent?.convert(rodTip.position, to: self) ?? CGPoint(x: boatX + 80, y: surfaceY + 60)
        let rest = CGPoint(x: tip.x, y: surfaceY - 24)
        let goal = landing != nil ? CGPoint(x: tip.x, y: tip.y - 34) : (target ?? rest)
        let delta = goal - hook.position
        let distance = max(0.001, hypot(delta.x, delta.y))
        let reach = min(distance, (landing != nil ? 460 : target != nil ? 400 : 300) * dt)
        hook.position = hook.position + CGPoint(x: delta.x / distance * reach, y: delta.y / distance * reach)
        hook.zRotation += (max(-0.5, min(0.5, -delta.x * 0.01)) - hook.zRotation) * min(1, dt * 8)

        let boatGoal = min(max((target?.x ?? boatX + 40) - 60, 84), size.width - 100)
        boatX += (boatGoal - boatX) * min(1, dt * 1.6)
        boat.position.x = boatX

        let end = CGPoint(x: hook.position.x, y: hook.position.y + 28)
        let path = CGMutablePath()
        path.move(to: tip)
        path.addQuadCurve(to: end, control: CGPoint(x: (tip.x + end.x) / 2 + (tip.x - end.x) * 0.25, y: (tip.y + end.y) / 2 - abs(tip.x - end.x) * 0.12))
        fishingLine.path = path

        guard var load = landing else { return }
        load.node.position = CGPoint(x: hook.position.x, y: hook.position.y - load.drop)
        if !load.splashed, hook.position.y > surfaceY - 6 {
            load.splashed = true
            splash(at: CGPoint(x: hook.position.x, y: surfaceY + 4))
        }
        landing = load
        if hook.position.distance(to: goal) < 8 {
            landing = nil
            dropIntoBoat(load.node)
        }
    }

    private func isTouching(_ f: Fish) -> Bool {
        let center = f.node.position + f.figure.position
        let dx = (hook.position.x - center.x) / (f.radius.width + 5), dy = (hook.position.y - center.y) / (f.radius.height + 5)
        return dx * dx + dy * dy < 1
    }

    // MARK: Sonuç

    private func caught(_ i: Int) {
        guard let model, let q = model.current else { return }
        fish[i].isFree = false
        target = nil
        let f = fish[i]
        let point = f.node.position + f.figure.position
        impact(.medium, intensity: 0.9)
        burst(makeEmitter(GameArt.bubble, rate: 60, lifetime: 0.8, speed: 90, angle: .pi / 2, spread: .pi * 2, scale: 0.4, alphaSpeed: -1), count: 12, at: point)
        model.hit(target: f.index)
        if f.index == q.answerIndex {
            // Etiket olduğu yerde kalıp yeşil yanar; balık kancayla yukarı çıkar.
            f.label.move(toParent: self)
            f.label.zPosition = 30
            f.label.position.x = clampedLabelX(f.label.position.x, label: f.label)
            markCorrect(f.label, background: f.background, pulses: 2)
            f.label.run(.sequence([.wait(forDuration: 1.35), .fadeOut(withDuration: 0.3), .removeFromParent()]))
            showPointsIfCorrect(at: CGPoint(x: point.x, y: point.y + 30))
            f.figure.position = .zero
            f.node.zPosition = 21
            f.figure.run(.rotate(toAngle: f.direction * .pi / 2, duration: 0.15))
            f.figure.run(.sequence([.wait(forDuration: 0.16), .repeatForever(.sequence([.rotate(byAngle: 0.22, duration: 0.09), .rotate(byAngle: -0.44, duration: 0.18), .rotate(byAngle: 0.22, duration: 0.09)]))]))
            landing = (f.node, f.radius.width - 4, false)
        } else {
            markWrong(f.label, background: f.background)
            floatingText("✗", at: point, color: Self.wrongRed)
            f.figure.run(.sequence([shake(), .run { [weak self] in self?.dart(f) }]))
            if let answer = fish.first(where: { $0.index == q.answerIndex }) {
                markCorrect(answer.label, background: answer.background, pulses: 3)
            }
        }
    }

    /// Yanlış balık kancadan kurtulup kaçar; etiketi okunacak kadar kalır.
    private func dart(_ f: Fish) {
        let away = f.direction > 0 ? size.width + 140 - f.node.position.x : -140 - f.node.position.x
        f.figure.run(.moveBy(x: away, y: 26, duration: 0.7).withTiming(.easeIn))
        f.node.run(.sequence([.wait(forDuration: 1.7), .fadeOut(withDuration: 0.3), .removeFromParent()]))
    }

    private func splash(at point: CGPoint) {
        ripple(at: point, color: .white, from: 14, to: 120, duration: 0.6, squash: 0.28)
        let drops = makeEmitter(GameArt.sparkDot, rate: 200, lifetime: 0.6, speed: 190, angle: .pi / 2, spread: 1.1, scale: 0.4, scaleSpeed: -0.4, alpha: 0.9, color: UIColor(hex: 0xDFF8FF))
        drops.yAcceleration = -620
        burst(drops, count: 22, at: point)
        impact(.soft, intensity: 0.9)
    }

    private func dropIntoBoat(_ node: SKNode) {
        let landingPoint = CGPoint(x: boat.position.x + 34, y: boat.position.y + 12)
        node.zPosition = 5
        node.run(.sequence([
            .group([.move(to: landingPoint, duration: 0.32).withTiming(.easeIn), .scale(to: 0.45, duration: 0.32)]),
            .run { [weak self] in
                guard let self else { return }
                self.confetti(at: CGPoint(x: landingPoint.x, y: landingPoint.y + 26))
                self.impact(.light, intensity: 1)
            },
            .fadeOut(withDuration: 0.12), .removeFromParent()
        ]))
        angler?.run(.repeat(.sequence([.moveBy(x: 0, y: 12, duration: 0.13).withTiming(.easeOut), .moveBy(x: 0, y: -12, duration: 0.13).withTiming(.easeIn)]), count: 3))
    }
}
