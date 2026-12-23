import SpriteKit
import UIKit

/// Kelime Rallisi: üç cevap üstteki tabelalarda, üç şeritte aynı renkte birer kapı durur.
/// Araba dokunarak ya da kaydırarak şerit değiştirir; geçilen kapı verilen cevaptır.
final class RallyScene: WordGameScene {
    private struct Board {
        let node: SKNode
        let background: SKShapeNode
        let label: SKNode
    }

    private struct Prop {
        let node: SKSpriteNode
        let size: CGSize
        var side: CGFloat
        var z: CGFloat
    }

    private var boards: [Board] = []
    private var gates: [SKSpriteNode] = []
    private var props: [Prop] = []
    private let car = SKNode()
    private var carSprite: SKSpriteNode?
    private var flames: [SKSpriteNode] = []
    private let distanceUniform = SKUniform(name: "u_dist", float: 0)
    private let bendUniform = SKUniform(name: "u_bend", float: 0)

    private var horizonY: CGFloat = 0
    /// Yolun ekran altındaki yarı genişliği.
    private var roadHalf: CGFloat = 0
    private var laneOffset: CGFloat { roadHalf * 2 / 3 }
    private var travelled: CGFloat = 0
    private var bend: CGFloat = 0
    private var gateZ: CGFloat = 0
    private var gateSpeed: CGFloat = 1
    private var gatesActive = false
    private var boost: CGFloat = 1
    private var lane = 1
    private var carX: CGFloat = 0
    private var swipeStart: CGPoint?
    private var didSwipe = false

    private static let farZ: CGFloat = 15
    private static let carZ: CGFloat = 1.24

    // MARK: Kurulum

    override func buildScene() {
        boards = []
        gates = []
        props = []
        flames = []
        gatesActive = false
        lane = 1
        carX = 0
        boost = 1
        horizonY = (playTop - 74) * 0.84
        roadHalf = min(size.width * 0.56, 420)
        backgroundColor = UIColor(hex: 0x5B4B9A)
        addBackdrop(GameArt.sunsetBackground(size: size, horizon: size.height - horizonY))
        for i in 0..<3 {
            let cloud = addSprite(GameArt.cloud(i), at: CGPoint(x: size.width * (0.15 + 0.35 * CGFloat(i)), y: horizonY + 150 + CGFloat(i % 2) * 70), z: -18)
            cloud.setScale(0.65)
            cloud.color = UIColor(hex: 0xFFB9A8)
            cloud.colorBlendFactor = 0.75
            cloud.alpha = 0.8
            clouds.append((cloud, 3 + CGFloat(i)))
        }

        let road = SKSpriteNode(color: UIColor(hex: 0x4B4363), size: CGSize(width: size.width, height: horizonY))
        road.anchorPoint = .zero
        road.zPosition = -15
        let shader = SKShader(source: GameArt.roadShader)
        shader.uniforms = [distanceUniform, bendUniform, SKUniform(name: "u_half", float: Float(roadHalf)),
                           SKUniform(name: "u_area", vectorFloat2: vector_float2(Float(size.width), Float(horizonY)))]
        road.shader = shader
        addChild(road)

        for i in 0..<12 { addProp(z: 1.1 + CGFloat(i) * (Self.farZ - 1.1) / 12, index: i) }
        addCar()
        spawnGates()
    }

    private func addProp(z: CGFloat, index: Int) {
        let kinds: [GameArt.Roadside] = [.palm, .bush, .palm, .lamp, .palm, .sign, .bush, .palm]
        let image = GameArt.roadside(kinds[index % kinds.count])
        let node = addSprite(image, anchor: CGPoint(x: 0.5, y: 0.03))
        props.append(Prop(node: node, size: image.size, side: index.isMultiple(of: 2) ? 1 : -1, z: z))
    }

    private func addCar() {
        car.removeAllChildren()
        car.removeAllActions()
        car.zRotation = 0
        car.zPosition = 30
        addChild(car)
        let width = laneOffset / Self.carZ * 0.86
        for side in [-1, 1] as [CGFloat] {
            let flame = addSprite(GameArt.rocketFlame, to: car, at: CGPoint(x: side * width * 0.22, y: width * 0.06), z: -1, anchor: CGPoint(x: 0.5, y: 1))
            flame.size = CGSize(width: width * 0.2, height: width * 0.36)
            flame.alpha = 0
            flame.run(.repeatForever(.sequence([.scaleY(to: 0.7, duration: 0.06), .scaleY(to: 1.15, duration: 0.06)])))
            flames.append(flame)
        }
        let sprite = addSprite(GameArt.rallyCar, to: car, anchor: CGPoint(x: 0.5, y: 0.06))
        sprite.size = CGSize(width: width, height: width * GameArt.carSize.height / GameArt.carSize.width)
        sprite.run(.repeatForever(.sequence([.moveBy(x: 0, y: 1.6, duration: 0.07), .moveBy(x: 0, y: -1.6, duration: 0.07)])))
        carSprite = sprite
    }

    // MARK: Sorular

    override func roundChanged() {
        for board in boards { board.node.run(.sequence([.group([.moveBy(x: 0, y: 40, duration: 0.2), .fadeOut(withDuration: 0.2)]), .removeFromParent()])) }
        boards = []
        gates.forEach { $0.removeFromParent() }
        gates = []
        gatesActive = false
        guard model?.phase != .finished else { return }
        run(.sequence([.wait(forDuration: 0.25), .run { [weak self] in self?.spawnGates() }]))
    }

    private func spawnGates() {
        guard let model, let q = model.current, gates.isEmpty else { return }
        let count = q.options.count
        let slot = min(size.width, 720) / CGFloat(count)
        for i in 0..<count {
            let color = UIColor(hex: GameArt.laneColors[i % 3])
            // Seçili şeridin tabelası %7 büyür; o hâliyle de ekran kenarına taşmamalı.
            let (label, background) = makeLabel(q.options[i], ring: color, maxWidth: (slot - 12) / 1.07, boost: labelBoost)
            let box = labelSize(label)
            let node = SKNode()
            node.position = CGPoint(x: size.width / 2 + (CGFloat(i) - CGFloat(count - 1) / 2) * slot, y: playTop - box.height / 2)
            node.zPosition = 34
            // Tabelanın altındaki ok, aynı şeridi gösterir.
            let arrow = SKShapeNode(path: GameArt.line([CGPoint(x: -9, y: 0), CGPoint(x: 9, y: 0), CGPoint(x: 0, y: -11)]).cgPath)
            arrow.fillColor = color
            arrow.strokeColor = .clear
            arrow.position = CGPoint(x: 0, y: -box.height / 2 - 1)
            node.addChild(arrow)
            node.addChild(label)
            addChild(node)
            node.alpha = 0
            node.position.y += 30
            node.run(.sequence([.wait(forDuration: Double(i) * 0.08), .group([.fadeIn(withDuration: 0.2), .moveBy(x: 0, y: -30, duration: 0.28).withTiming(.easeOut)])]))
            boards.append(Board(node: node, background: background, label: label))
            gates.append(addSprite(GameArt.gateArch(i), anchor: CGPoint(x: 0.5, y: 0.02)))
        }
        gateZ = Self.farZ
        // İlk kapıya daha uzun süre tanınır: oyuncu tabelaları ve kontrolleri tanısın.
        gateSpeed = (Self.farZ - Self.carZ) / (model.index == 0 ? 11 : 8 - difficulty * 3)
        gatesActive = true
        highlight()
        layoutRoad()
    }

    /// Arabanın bulunduğu şeridin tabelası öne çıkar.
    private func highlight() {
        for (i, board) in boards.enumerated() where gatesActive {
            let isCurrent = i == lane
            board.node.zPosition = isCurrent ? 36 : 34
            board.label.run(.scale(to: isCurrent ? 1.07 : 0.94, duration: 0.15).withTiming(.easeOut))
            board.background.fillColor = isCurrent ? UIColor(hex: 0xFFF6D8) : .white
        }
    }

    // MARK: Dokunma

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self), p.y < playTop + 20 else { return }
        swipeStart = p
        didSwipe = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let start = swipeStart, let p = touches.first?.location(in: self), abs(p.x - start.x) > 30 else { return }
        steer(to: lane + (p.x > start.x ? 1 : -1))
        swipeStart = p
        didSwipe = true
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { swipeStart = nil }
        guard swipeStart != nil, !didSwipe, let p = touches.first?.location(in: self) else { return }
        let slot = min(size.width, 720) / 3
        steer(to: p.x < size.width / 2 - slot / 2 ? 0 : p.x > size.width / 2 + slot / 2 ? 2 : 1)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { swipeStart = nil }

    private func steer(to newLane: Int) {
        model?.markStarted()
        let goal = min(max(newLane, 0), 2)
        guard goal != lane, model?.phase == .aiming else { return }
        lane = goal
        impact(.light, intensity: 0.7)
        highlight()
    }

    // MARK: Döngü

    override func step(_ dt: CGFloat, time: TimeInterval) {
        boost += (1 - boost) * min(1, dt * 1.6)
        let speed = max(1.6, gateSpeed) * boost
        travelled = (travelled + speed * dt).truncatingRemainder(dividingBy: 1000)
        distanceUniform.floatValue = Float(travelled)
        bend = sin(CGFloat(time.truncatingRemainder(dividingBy: 1000)) * 0.21) * size.width * 0.2
        bendUniform.floatValue = Float(bend)

        for i in props.indices {
            props[i].z -= speed * dt
            if props[i].z < 0.86 { props[i].z += Self.farZ - 0.86 }
        }
        if gatesActive {
            gateZ -= gateSpeed * dt * (model?.hasFiredOnce == false && gateZ < 5 ? 0.5 : 1)
            if gateZ <= Self.carZ + 0.06 { passGate() }
        } else if !gates.isEmpty {
            gateZ = max(0.5, gateZ - speed * dt)
        }
        moveCar(dt)
        layoutRoad()
    }

    private func screenPoint(x: CGFloat, z: CGFloat) -> CGPoint {
        let depth = 1 - 1 / z
        return CGPoint(x: size.width / 2 + x / z + bend * depth * depth, y: horizonY * depth)
    }

    private func layoutRoad() {
        for prop in props {
            let scale = 1 / prop.z * (roadHalf / 225)
            prop.node.size = CGSize(width: prop.size.width * scale, height: prop.size.height * scale)
            prop.node.position = screenPoint(x: prop.side * roadHalf * 1.62, z: prop.z)
            prop.node.zPosition = 20 - prop.z
            prop.node.alpha = min(1, (Self.farZ - prop.z) / 1.5)
        }
        for (i, gate) in gates.enumerated() {
            let width = laneOffset * 0.98 / gateZ
            gate.size = CGSize(width: width, height: width * 176 / 180)
            gate.position = screenPoint(x: CGFloat(i - 1) * laneOffset, z: gateZ)
            // Kapı arabanın önündeyken arkasında, geçilince önünde çizilir.
            gate.zPosition = gateZ > Self.carZ ? 20 - gateZ + 0.5 : 32
            gate.alpha = gateZ > Self.carZ ? min(1, (Self.farZ + 0.4 - gateZ) / 1.2) : max(0, (gateZ - 0.7) / (Self.carZ - 0.7))
        }
    }

    private func moveCar(_ dt: CGFloat) {
        let goal = CGFloat(lane - 1) * laneOffset
        let previous = carX
        carX += (goal - carX) * min(1, dt * 9)
        car.position = screenPoint(x: carX, z: Self.carZ)
        let lean = max(-0.2, min(0.2, -(carX - previous) * 0.022))
        carSprite?.zRotation = lean
        for flame in flames { flame.alpha = max(0, min(1, (boost - 1.15) * 1.4)) }
    }

    // MARK: Sonuç

    private func passGate() {
        gatesActive = false
        guard let model, let q = model.current, model.phase == .aiming else { return }
        // Şerit değiştirirken geçilirse arabanın o an bulunduğu şerit sayılır.
        let passed = min(max(Int((carX / laneOffset).rounded()) + 1, 0), 2)
        model.hit(target: passed)
        for (i, board) in boards.enumerated() {
            if i == q.answerIndex {
                markCorrect(board.label, background: board.background, pulses: passed == i ? 2 : 3)
            } else if i == passed {
                markWrong(board.label, background: board.background)
            } else {
                board.node.run(.fadeAlpha(to: 0.4, duration: 0.2))
            }
        }
        let point = CGPoint(x: car.position.x, y: car.position.y + 80)
        if passed == q.answerIndex {
            impact(.medium, intensity: 1)
            boost = 2.6
            showPointsIfCorrect(at: point)
            confetti(at: point)
            speedLines()
            car.run(.sequence([.moveBy(x: 0, y: 0, duration: 0.01), .scale(to: 1.08, duration: 0.15), .scale(to: 1, duration: 0.3)]))
        } else {
            impact(.heavy, intensity: 1)
            boost = 0.35
            quake()
            let smoke = makeEmitter(GameArt.softDot, rate: 60, lifetime: 0.8, speed: 70, angle: .pi / 2, spread: 2, scale: 0.7, scaleSpeed: 0.8, alpha: 0.6, alphaSpeed: -0.8, color: UIColor(hex: 0xE8DDF0))
            burst(smoke, count: 18, at: car.position)
            car.run(.sequence([.rotate(byAngle: 0.28, duration: 0.12), .rotate(byAngle: -0.5, duration: 0.2), .rotate(byAngle: 0.34, duration: 0.18), .rotate(toAngle: 0, duration: 0.15)]))
            floatingText("✗", at: point, color: Self.wrongRed)
        }
    }

    private func speedLines() {
        for _ in 0..<16 {
            let streak = SKSpriteNode(color: UIColor.white.withAlphaComponent(0.75), size: CGSize(width: 2.5, height: .random(in: 36...90)))
            let side: CGFloat = Bool.random() ? 1 : -1
            streak.position = CGPoint(x: size.width / 2 + side * .random(in: 60...140), y: horizonY * .random(in: 0.6...0.95))
            let end = CGPoint(x: size.width / 2 + side * size.width * .random(in: 0.5...0.8), y: -80)
            streak.zRotation = atan2(end.y - streak.position.y, end.x - streak.position.x) + .pi / 2
            effects.addChild(streak)
            streak.run(.sequence([.wait(forDuration: .random(in: 0...0.5)), .group([.move(to: end, duration: 0.32).withTiming(.easeIn), .scale(to: 1.8, duration: 0.32)]), .removeFromParent()]))
        }
    }
}
