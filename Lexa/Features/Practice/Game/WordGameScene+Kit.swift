import SpriteKit
import UIKit

/// Oyun sahnelerinin ortak parçaları: resimden düğüm, tam ekran arka plan, halka ve parçacık kaynağı.
extension WordGameScene {
    /// Oyunun ne kadar ilerlediği (0…1); hız ve zorluk buna göre artar.
    var difficulty: CGFloat {
        guard let model else { return 0 }
        return CGFloat(model.index) / CGFloat(max(1, model.total - 1))
    }

    /// iPad'de sahneler büyüdüğü için etiket yazısına eklenen boy.
    var labelBoost: CGFloat { size.width > 700 ? 5 : 0 }

    @discardableResult
    func addSprite(_ image: UIImage, to parent: SKNode? = nil, at point: CGPoint = .zero, z: CGFloat = 0,
                   anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> SKSpriteNode {
        let node = SKSpriteNode(texture: SKTexture(image: image), size: image.size)
        node.anchorPoint = anchor
        node.position = point
        node.zPosition = z
        (parent ?? self).addChild(node)
        return node
    }

    /// Sahneyi kaplayan arka plan.
    @discardableResult
    func addBackdrop(_ image: UIImage, z: CGFloat = -20) -> SKSpriteNode {
        let node = addSprite(image, z: z, anchor: .zero)
        node.size = size
        return node
    }

    /// Genişleyip kaybolan halka: su dalgası (`squash` ile yassı), patlama, kalkan.
    func ripple(at point: CGPoint, color: UIColor, from start: CGFloat = 10, to end: CGFloat = 90,
                duration: TimeInterval = 0.6, squash: CGFloat = 1, in parent: SKNode? = nil, z: CGFloat = 0) {
        let ring = SKSpriteNode(texture: SKTexture(image: GameArt.shockRing))
        ring.color = color
        ring.colorBlendFactor = 1
        ring.size = CGSize(width: start, height: start * squash)
        ring.position = point
        ring.zPosition = z
        (parent ?? effects).addChild(ring)
        ring.run(.sequence([
            .group([.resize(toWidth: end, height: end * squash, duration: duration).withTiming(.easeOut),
                    .fadeOut(withDuration: duration).withTiming(.easeIn)]),
            .removeFromParent()
        ]))
    }

    /// Kodla kurulan parçacık kaynağı (kabarcık, kıvılcım, duman, toz).
    func makeEmitter(_ image: UIImage, rate: CGFloat, lifetime: CGFloat, speed: CGFloat, angle: CGFloat, spread: CGFloat,
                     scale: CGFloat, scaleSpeed: CGFloat = 0, alpha: CGFloat = 1, alphaSpeed: CGFloat = 0,
                     color: UIColor? = nil, additive: Bool = false) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = SKTexture(image: image)
        e.particleBirthRate = rate
        e.particleLifetime = lifetime
        e.particleLifetimeRange = lifetime * 0.4
        e.particleSpeed = speed
        e.particleSpeedRange = speed * 0.5
        e.emissionAngle = angle
        e.emissionAngleRange = spread
        e.particleScale = scale
        e.particleScaleRange = scale * 0.6
        e.particleScaleSpeed = scaleSpeed
        e.particleAlpha = alpha
        e.particleAlphaSpeed = alphaSpeed
        if let color {
            e.particleColor = color
            e.particleColorBlendFactor = 1
        }
        if additive { e.particleBlendMode = .add }
        return e
    }

    /// Bir kez saçılıp biten parçacıklar.
    func burst(_ emitter: SKEmitterNode, count: Int, at point: CGPoint, z: CGFloat = 0, in parent: SKNode? = nil) {
        emitter.numParticlesToEmit = count
        emitter.particleBirthRate = max(emitter.particleBirthRate, CGFloat(count) * 20)
        emitter.position = point
        emitter.zPosition = z
        (parent ?? effects).addChild(emitter)
        emitter.run(.sequence([.wait(forDuration: Double(emitter.particleLifetime * 1.6) + 0.3), .removeFromParent()]))
    }

    /// Kısa ekran sarsıntısı (çarpma, düşme).
    func quake(_ strength: CGFloat = 7) {
        if camera?.parent == nil {
            let lens = SKCameraNode()
            lens.position = CGPoint(x: size.width / 2, y: size.height / 2)
            addChild(lens)
            camera = lens
        }
        camera?.run(.sequence([
            .moveBy(x: strength, y: -strength * 0.6, duration: 0.04), .moveBy(x: -strength * 1.8, y: strength, duration: 0.06),
            .moveBy(x: strength * 1.3, y: -strength * 0.7, duration: 0.06), .move(to: CGPoint(x: size.width / 2, y: size.height / 2), duration: 0.08)
        ]))
    }

    /// Sürekli hafif salınım (tekne, tabela, çiçek).
    static func sway(_ angle: CGFloat, duration: TimeInterval) -> SKAction {
        .repeatForever(.sequence([.rotate(toAngle: angle, duration: duration).withTiming(.easeInEaseOut),
                                  .rotate(toAngle: -angle, duration: duration).withTiming(.easeInEaseOut)]))
    }

    static func bob(_ height: CGFloat, duration: TimeInterval) -> SKAction {
        .repeatForever(.sequence([.moveBy(x: 0, y: height, duration: duration).withTiming(.easeInEaseOut),
                                  .moveBy(x: 0, y: -height, duration: duration).withTiming(.easeInEaseOut)]))
    }
}
