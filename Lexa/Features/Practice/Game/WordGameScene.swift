import SpriteKit
import UIKit

/// Kelime oyunu sahnelerinin ortak tabanı: yerleşim, soru değişimi, bulutlar,
/// cevap etiketleri ve kutlama/hata efektleri. Her oyun `buildScene`, `roundChanged`
/// ve `step` metotlarını kendine göre doldurur.
class WordGameScene: SKScene {
    weak var model: WordGameModel?

    /// Üstte HUD'un (soru kartı) kapladığı yükseklik; hedefler bunun altında kalır.
    let topReserved: CGFloat
    let bottomInset: CGFloat

    let effects = SKNode()
    var clouds: [(node: SKSpriteNode, speed: CGFloat)] = []
    var lastUpdate: TimeInterval = 0
    var currentRound = -1
    private var laidOutSize: CGSize = .zero

    /// Oyun alanının üst sınırı (sahne koordinatında).
    var playTop: CGFloat { size.height - topReserved }

    init(size: CGSize, model: WordGameModel, topReserved: CGFloat, bottomInset: CGFloat) {
        self.model = model
        self.topReserved = topReserved
        self.bottomInset = bottomInset
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = UIColor(hex: 0xA9D8F7)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Uygulama öne gelince SpriteKit sahneyi kendiliğinden başlatır; çıkış sorusu açıkken durmuş kalmalıdır.
    override var isPaused: Bool {
        get { super.isPaused }
        set { super.isPaused = newValue || model?.isPaused == true }
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        layoutIfNeeded()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layoutIfNeeded()
    }

    private func layoutIfNeeded() {
        guard size.width > 50, size.height > 200, view != nil else { return }
        guard abs(size.width - laidOutSize.width) > 1 || abs(size.height - laidOutSize.height) > 1 else { return }
        laidOutSize = size
        removeAllActions()
        removeAllChildren()
        effects.removeAllChildren()
        clouds = []
        currentRound = model?.round ?? 0
        buildScene()
        effects.zPosition = 40
        if effects.parent == nil { addChild(effects) }
    }

    // MARK: Alt sınıfların dolduracağı yerler

    /// Sahneyi sıfırdan kurar (boyut değişince de çağrılır).
    func buildScene() {}

    /// Model yeni soruya geçti (ya da oyun bitti / yeniden başladı).
    func roundChanged() {}

    /// Her kare: `dt` saniye cinsinden.
    func step(_ dt: CGFloat, time: TimeInterval) {}

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 1.0 / 60 : min(1.0 / 20, currentTime - lastUpdate)
        lastUpdate = currentTime
        for cloud in clouds {
            cloud.node.position.x += cloud.speed * CGFloat(dt)
            if cloud.node.position.x - cloud.node.frame.width / 2 > size.width {
                cloud.node.position.x = -cloud.node.frame.width / 2
            }
        }
        guard laidOutSize != .zero else { return }
        if let model, model.round != currentRound {
            currentRound = model.round
            effects.removeAllChildren()
            roundChanged()
        }
        step(CGFloat(dt), time: currentTime)
    }

    // MARK: Sahne parçaları

    /// Gökyüzü, tepeler, çimen ve süzülen bulutlar.
    func addSky(groundY: CGFloat, image: UIImage? = nil, cloudCount: Int = 4) {
        let bg = SKSpriteNode(texture: SKTexture(image: image ?? GameArt.background(size: size, groundFromTop: size.height - groundY)))
        bg.anchorPoint = .zero
        bg.position = .zero
        bg.size = size
        bg.zPosition = -20
        addChild(bg)
        let low = min(groundY + 200, size.height - 60)
        let band = low...max(low + 10, size.height - 40)
        for i in 0..<cloudCount {
            let cloud = SKSpriteNode(texture: SKTexture(image: GameArt.cloud(i)))
            cloud.setScale(CGFloat.random(in: 0.55...0.95))
            cloud.alpha = 0.92
            cloud.position = CGPoint(x: CGFloat.random(in: 0...size.width), y: CGFloat.random(in: band))
            cloud.zPosition = -15
            addChild(cloud)
            clouds.append((cloud, CGFloat.random(in: 4...11)))
        }
    }

    // MARK: Cevap etiketleri

    /// Beyaz, renkli kenarlı cevap kartı. Arka plan şekli renk değiştirmek için ayrıca döner.
    func makeLabel(_ text: String, ring: UIColor, maxWidth: CGFloat, boost: CGFloat = 0) -> (SKNode, SKShapeNode) {
        let container = SKNode()
        let textNode = SKLabelNode()
        // En uzun kelime satıra sığacak kadar küçült (kelime ortadan bölünmesin).
        let words: [String] = text.components(separatedBy: .whitespacesAndNewlines)
        let longestWord: String = words.max { $0.count < $1.count } ?? text
        var fontSize: CGFloat = (text.count > 18 ? 14 : 16) + boost
        while fontSize > 10,
              (longestWord as NSString).size(withAttributes: [.font: Self.roundedFont(size: fontSize, weight: .heavy)]).width > maxWidth - 26 {
            fontSize -= 1
        }
        let font = Self.roundedFont(size: fontSize, weight: .heavy)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        textNode.attributedText = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor(hex: 0x1D2230),
            .paragraphStyle: paragraph
        ])
        textNode.numberOfLines = 3
        textNode.preferredMaxLayoutWidth = maxWidth - 20
        textNode.lineBreakMode = .byWordWrapping
        textNode.verticalAlignmentMode = .center
        textNode.horizontalAlignmentMode = .center
        textNode.zPosition = 2

        let textSize = textNode.frame.size
        let boxSize = CGSize(width: max(54, min(maxWidth, textSize.width + 24)), height: max(36, textSize.height + 14))
        let rect = CGRect(x: -boxSize.width / 2, y: -boxSize.height / 2, width: boxSize.width, height: boxSize.height)

        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -3), cornerRadius: 12)
        shadow.fillColor = UIColor.black.withAlphaComponent(0.16)
        shadow.strokeColor = .clear
        container.addChild(shadow)

        let bg = SKShapeNode(rect: rect, cornerRadius: 12)
        bg.fillColor = .white
        bg.strokeColor = ring
        bg.lineWidth = 3.5
        bg.zPosition = 1
        container.addChild(bg)
        container.addChild(textNode)
        container.userData = ["height": boxSize.height, "width": boxSize.width]
        return (container, bg)
    }

    func labelSize(_ label: SKNode) -> CGSize {
        CGSize(width: (label.userData?["width"] as? CGFloat) ?? 80, height: (label.userData?["height"] as? CGFloat) ?? 40)
    }

    /// Etiket ekran kenarından taşmasın.
    func clampedLabelX(_ x: CGFloat, label: SKNode) -> CGFloat {
        let half = labelSize(label).width / 2
        return min(max(x, half + 8), size.width - half - 8)
    }

    static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if let descriptor = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return base
    }

    static let correctGreen = UIColor(hex: 0x2FB45A)
    static let wrongRed = UIColor(hex: 0xE5484D)

    func markCorrect(_ label: SKNode, background: SKShapeNode, pulses: Int = 1) {
        background.strokeColor = Self.correctGreen
        background.fillColor = UIColor(hex: 0xE6F8EA)
        label.run(.repeat(.sequence([.scale(to: 1.14, duration: 0.18), .scale(to: 1.0, duration: 0.2)]), count: pulses))
    }

    func markWrong(_ label: SKNode, background: SKShapeNode) {
        background.strokeColor = Self.wrongRed
        background.fillColor = UIColor(hex: 0xFDECEC)
        label.run(shake())
    }

    /// Doğru gelen puanı yazar (model `hit` sonrası çağrılır).
    func showPointsIfCorrect(at point: CGPoint) {
        if case .correct(let points) = model?.feedback {
            floatingText("+\(points)", at: point, color: Self.correctGreen)
        }
    }

    // MARK: Efektler

    func shake() -> SKAction {
        .sequence([.moveBy(x: -6, y: 0, duration: 0.05), .moveBy(x: 12, y: 0, duration: 0.07), .moveBy(x: -10, y: 0, duration: 0.07), .moveBy(x: 4, y: 0, duration: 0.05)])
    }

    func dizzyStars(on creature: SKSpriteNode) {
        let orbit = SKNode()
        orbit.position = CGPoint(x: 0, y: creature.size.height * 0.42)
        orbit.zPosition = 5
        for i in 0..<3 {
            let star = SKLabelNode(text: "★")
            star.fontSize = 13
            star.fontColor = UIColor(hex: 0xFFD23F)
            let a = CGFloat(i) / 3 * .pi * 2
            star.position = CGPoint(x: cos(a) * creature.size.width * 0.32, y: sin(a) * 6)
            orbit.addChild(star)
        }
        creature.addChild(orbit)
        orbit.run(.repeatForever(.customAction(withDuration: 1) { node, t in
            for (i, child) in node.children.enumerated() {
                let a = CGFloat(i) / 3 * .pi * 2 + t * .pi * 2
                child.position = CGPoint(x: cos(a) * creature.size.width * 0.32, y: sin(a) * 6)
                child.zPosition = sin(a) > 0 ? -1 : 1
            }
        }))
    }

    func floatingText(_ text: String, at point: CGPoint, color: UIColor) {
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: Self.roundedFont(size: 26, weight: .black),
            .foregroundColor: color,
            .strokeColor: UIColor.white,
            .strokeWidth: -4
        ])
        label.position = point
        label.zPosition = 50
        effects.addChild(label)
        label.setScale(0.4)
        label.run(.sequence([
            .group([.scale(to: 1.1, duration: 0.18), .moveBy(x: 0, y: 30, duration: 0.18)]),
            .group([.moveBy(x: 0, y: 40, duration: 0.8), .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.3)])]),
            .removeFromParent()
        ]))
    }

    func confetti(at point: CGPoint) {
        let colors: [UInt32] = [0xFF5C7A, 0xFFD23F, 0x4FA3F7, 0x52C46A, 0xA15DE6, 0xFF9F3D]
        for i in 0..<34 {
            let piece = SKSpriteNode(color: UIColor(hex: colors[i % colors.count]), size: CGSize(width: CGFloat.random(in: 5...8), height: CGFloat.random(in: 8...12)))
            piece.position = point
            piece.zRotation = CGFloat.random(in: 0...(.pi))
            effects.addChild(piece)
            let angle = CGFloat.random(in: 0.15...(.pi - 0.15))
            let speed = CGFloat.random(in: 90...210)
            let dx = cos(angle) * speed
            let up = sin(angle) * speed
            piece.run(.sequence([
                .group([
                    .sequence([
                        .moveBy(x: dx * 0.5, y: up * 0.5, duration: 0.35).withTiming(.easeOut),
                        .moveBy(x: dx * 0.4, y: -up * 0.9 - 60, duration: 0.9).withTiming(.easeIn)
                    ]),
                    .rotate(byAngle: CGFloat.random(in: -8...8), duration: 1.25),
                    .sequence([.wait(forDuration: 0.85), .fadeOut(withDuration: 0.4)])
                ]),
                .removeFromParent()
            ]))
        }
    }

    func poof(at point: CGPoint, color: UIColor? = nil, count: Int = 10, spread: CGFloat = 34) {
        for _ in 0..<count {
            let puff = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
            if let color {
                puff.color = color
                puff.colorBlendFactor = 1
            }
            let s = CGFloat.random(in: 14...26)
            puff.size = CGSize(width: s, height: s)
            puff.position = point
            puff.alpha = 0.9
            effects.addChild(puff)
            let a = CGFloat.random(in: 0...(.pi * 2))
            puff.run(.sequence([
                .group([
                    .moveBy(x: cos(a) * spread, y: sin(a) * spread, duration: 0.4).withTiming(.easeOut),
                    .scale(to: 1.6, duration: 0.4),
                    .fadeOut(withDuration: 0.4)
                ]),
                .removeFromParent()
            ]))
        }
    }

    func dust(at point: CGPoint) {
        for _ in 0..<7 {
            let puff = SKSpriteNode(texture: SKTexture(image: GameArt.sparkDot))
            puff.color = UIColor(hex: 0xD9B98C)
            puff.colorBlendFactor = 1
            let s = CGFloat.random(in: 8...14)
            puff.size = CGSize(width: s, height: s)
            puff.position = CGPoint(x: point.x + CGFloat.random(in: -8...8), y: point.y + 4)
            puff.alpha = 0.8
            effects.addChild(puff)
            puff.run(.sequence([
                .group([
                    .moveBy(x: CGFloat.random(in: -26...26), y: CGFloat.random(in: 6...20), duration: 0.5).withTiming(.easeOut),
                    .scale(to: 1.8, duration: 0.5),
                    .fadeOut(withDuration: 0.5)
                ]),
                .removeFromParent()
            ]))
        }
    }

    /// Küçük parçalar (tahta, taş, balon lastiği, meyve suyu…).
    func splinters(at point: CGPoint, color: UIColor, count: Int = 6, spread: CGFloat = 60) {
        for _ in 0..<count {
            let piece = SKSpriteNode(color: color, size: CGSize(width: CGFloat.random(in: 3...6), height: CGFloat.random(in: 6...11)))
            piece.position = point
            piece.zRotation = CGFloat.random(in: 0...(.pi))
            effects.addChild(piece)
            let dx = CGFloat.random(in: -spread...spread)
            piece.run(.sequence([
                .group([
                    .sequence([
                        .moveBy(x: dx * 0.5, y: CGFloat.random(in: 20...50), duration: 0.2).withTiming(.easeOut),
                        .moveBy(x: dx * 0.5, y: -90, duration: 0.45).withTiming(.easeIn)
                    ]),
                    .rotate(byAngle: CGFloat.random(in: -10...10), duration: 0.65),
                    .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.25)])
                ]),
                .removeFromParent()
            ]))
        }
    }

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .rigid, intensity: CGFloat = 0.8) {
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }
}

extension SKAction {
    func withTiming(_ mode: SKActionTimingMode) -> SKAction {
        timingMode = mode
        return self
    }
}

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    func distance(to p: CGPoint) -> CGFloat { hypot(x - p.x, y - p.y) }
}
