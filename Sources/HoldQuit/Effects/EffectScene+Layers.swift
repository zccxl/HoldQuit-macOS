import Foundation
import HoldQuitCore
import simd

extension EffectScene {
    /// 执行已经校验过的图层。预设沿用原有的着色器和批次，其他图层共享同一个图标和画布。
    static func frame(
        _ effect: EffectManifest, _ moment: EffectMoment, art: IconArt, size: Float, time: Float,
        reach: Float = 2.7, shadow: Float = 0
    ) -> EffectFrame {
        var frame = compose(effect, moment, art: art, size: size, time: time, reach: reach, shadow: shadow)
        // 图层淡出和发光强度都会改变透明度。合成后统一剔除，保持可见图形的绘制顺序。
        frame.under.removeAll { $0.color.w == 0 }
        frame.over.removeAll { $0.color.w == 0 }
        return frame
    }

    private static func compose(
        _ effect: EffectManifest, _ moment: EffectMoment, art: IconArt, size: Float, time: Float,
        reach: Float, shadow: Float
    ) -> EffectFrame {
        let layers: [EffectManifest.Layer]
        let progress: Float
        let holding: Bool
        switch moment {
        case .hold(let value):
            layers = effect.hold
            progress = value
            holding = true
        case .burst(let value):
            layers = effect.burst
            progress = value
            holding = false
        }
        let tint = effect.tint
        let strength = Float(effect.intensity ?? 1)
        let speed = Float(effect.speed ?? 1)
        let clock = time * speed
        if layers.count == 1, layers.first?.tracks == nil, let preset = layers.first?.style, tint == nil, strength == 1 {
            return frame(preset, moment, art: art, size: size, time: clock, reach: reach, shadow: shadow)
        }
        var scene = EffectScene(art: art, size: size, time: clock, reach: reach, shown: 1 - ramp(0, 0.12, shadow))
        if shadow > 0, !layers.contains(where: { $0.type == .preset }) {
            scene.addShadow(shadow, scale: 1)
        }
        let layerFade = holding ? scene.shown : 1 - ramp(0.68, 1, progress)
        for layer in layers {
            // 碎片在 under 和 over 之间绘制，主体之前的图层连同光效一起放在碎片之下。
            if layer.type == .preset || layer.type == .shatter {
                scene.frame.under.append(contentsOf: scene.frame.over)
                scene.frame.over.removeAll(keepingCapacity: true)
            }
            let p = layer.track(.progress)?.sample(progress) ?? progress
            if let style = layer.style {
                var preset = frame(style, holding ? .hold(p) : .burst(p), art: art, size: size, time: clock, reach: reach, shadow: shadow)
                if let tint {
                    recolor(&preset.under, with: tint)
                    recolor(&preset.over, with: tint)
                }
                scene.frame.under.append(contentsOf: preset.under)
                scene.frame.triangles = preset.triangles
                scene.frame.dust = preset.dust
                scene.frame.over = preset.over
                continue
            }

            let fade: Float = layer.type == .icon || layer.type == .shatter ? 1 : layerFade
            guard fade > 0 else { continue }
            let start = scene.frame.over.count
            scene.draw(layer, progress: p, phaseTime: progress, color: tint ?? scene.main, holding: holding, speed: speed)
            if fade < 1 {
                for index in start..<scene.frame.over.count {
                    scene.frame.over[index].color.w *= fade
                }
            }
        }
        if strength != 1 {
            adjustGlow(&scene.frame.under, strength)
            adjustGlow(&scene.frame.over, strength)
        }
        return scene.frame
    }

    private static func recolor(_ list: inout [EffectQuad], with color: SIMD3<Float>) {
        for i in list.indices where list[i].additive != 0 || list[i].kind == 15 {
            let old = list[i].color
            list[i].color = SIMD4(color * max(old.x, old.y, old.z), old.w)
        }
    }

    private static func adjustGlow(_ list: inout [EffectQuad], _ strength: Float) {
        for i in list.indices where list[i].additive != 0 {
            list[i].color.w *= strength
        }
    }

    private mutating func draw(_ layer: EffectManifest.Layer, progress p: Float, phaseTime: Float, color: SIMD3<Float>, holding: Bool, speed: Float) {
        let fullTurn = Float.pi * 2
        let start = -Float.pi / 2
        let count = layer.amount
        let white = Self.white
        let light = (white + color) / 2
        let radius = size * (layer.track(.radius)?.sample(phaseTime) ?? layer.effectiveRadius)
        let width = size * (layer.track(.width)?.sample(phaseTime) ?? layer.effectiveWidth)
        func direction(_ angle: Float) -> SIMD2<Float> {
            SIMD2(cos(angle), sin(angle))
        }
        func value(_ bounds: [Float]?) -> Float {
            guard let b = bounds else { return 1 }
            return b[0] + (b[1] - b[0]) * p
        }
        switch layer.type {
        case .preset:
            // 预设需要单独合并三角形，已在上层处理。
            break
        case .glow:
            frame.over.append(glow(radius, color, holding ? 0.65 * p : 0.65 * (1 - p)))
        case .progressBar:
            let half = size * 0.78
            let start = SIMD2(-half, size * 0.78)
            let end = SIMD2(half, start.y)
            frame.over.append(line(from: start, to: end, width: width + 4 * unit, [0.08, 0.09, 0.13], 0.85))
            guard p > 0 else { return }
            let tip = start + (end - start) * p
            frame.over.append(line(from: start, to: tip, width: width, color, 1))
            frame.over.append(glow(size * 0.17, light, 0.8, at: tip))
        case .icon:
            let visibility = holding ? shown : 1
            let scale = layer.track(.scale)?.sample(phaseTime) ?? value(layer.scale)
            let opacity = layer.track(.opacity)?.sample(phaseTime) ?? value(layer.opacity)
            let s = 1 + (scale - 1) * visibility
            let a = 1 + (opacity - 1) * visibility
            guard s > 0, a > 0 else { return }
            frame.over.append(glow(size * 1.2, color, (0.1 + 0.3 * p) * a * visibility))
            frame.over.append(icon(scale: s, alpha: a))
        case .progressRing:
            let angle = fullTurn * p
            frame.over.append(ring(radius, width: width, [0.17, 0.26, 0.30], 0.55))
            guard angle > 0 else { return }
            frame.over.append(arc(radius, width: width * 3.5, start, angle, color, light, 0.65, soft: true))
            frame.over.append(arc(radius, width: width, start, angle, color, light, 1))
            let end = direction(start + angle) * radius
            frame.over.append(glow(size * 0.34, color, 1.3, at: end))
            frame.over.append(dot(size * 0.045, white, 1, at: end))
        case .orbits:
            for i in 0..<count {
                let at = start + fullTurn * (Float(i) / Float(count) + p * 0.7 * speed)
                let r = radius + size * 0.06 * sin(2 * at)
                let tail: Float = 0.6 + p * 0.8
                let end = direction(at) * r
                frame.over.append(arc(r, width: size * 0.019, at - tail, tail, color * 0.08, light, 0.85))
                frame.over.append(dot(size * 0.032, white, 0.98, at: end))
                frame.over.append(glow(size * 0.22, color, 0.94, at: end))
            }
        case .segments:
            let litCount = Int(p * Float(count))
            frame.over.reserveCapacity(frame.over.count + count + 2 * litCount)
            for i in 0..<count {
                let v = Float(i) / Float(count)
                let at = start + v * fullTurn
                let dir = direction(at)
                let lit = i < litCount
                let length: Float = lit ? (0.145 + 0.086 * sin(5 * at + p * 10 * speed)) : 0.1
                let a = dir * radius
                let b = a + dir * (length * size)
                let tone = simd_mix(color, light, SIMD3(repeating: v))
                if lit {
                    frame.over.append(glow(size * 0.3, color, 0.52, at: a))
                    frame.over.append(dot(size * 0.014, light, 1, at: b + dir * (size * 0.092)))
                }
                frame.over.append(line(from: a, to: b, width: width, lit ? tone : white, lit ? 1 : 0.15, additive: true))
            }
        case .wave:
            for i in 0..<count {
                let v = min(1, max(0, p - Float(i) * 0.13) * speed)
                let fade = 1 - ramp(0.08, 0.72, v)
                guard v > 0, fade > 0 else { continue }
                let r = size * (0.2 + 1.48 * (1 - pow(1 - v, 2)))
                frame.over.append(ring(r, width: size * 0.052 * (1 - v), light, 0.95 * fade))
                frame.over.append(glow(r * 1.1, color, 0.23 * fade))
            }
        case .sparks:
            if holding {
                guard p > 0 else { return }
                frame.over.reserveCapacity(frame.over.count + count)
                for k in art.particles.prefix(count) {
                    let age = simd_fract(k.decay + time * 1.8)
                    let point = direction(k.angle * 5) * size * (0.62 + age * 0.75)
                    frame.over.append(dot(size * k.width * 0.006, light, p * (1 - age), at: point))
                }
                return
            }
            let fade = 1 - ramp(0.11, 0.88, p)
            guard fade > 0 else { return }
            let e = 1 - pow(1 - p, 3 * speed)
            let flash = 1 - ramp(0, 0.33, p)
            frame.over.reserveCapacity(frame.over.count + 2 * count + (flash > 0 ? 1 : 0))
            if flash > 0 { frame.over.append(glow(size * (1.4 - p), color, 0.9 * flash)) }
            for (i, k) in art.particles.prefix(count).enumerated() {
                let dir = direction(Float(i) * 2.4 + k.angle * 0.12)
                let end = dir * size * (0.19 + e * (0.43 + k.decay * 1.04))
                let tail = dir * (0.14 * sin(Float.pi * e) + 0.02) * size
                let tone = i.isMultiple(of: 3) ? light : color
                frame.over.append(line(from: end - tail, to: end, width: size * 0.017, tone, fade, additive: true))
                frame.over.append(glow(size * 0.09, color, 0.54 * fade, at: end))
            }
        case .shatter:
            pieces(crack: 0.2, burst: p, fade: 1 - ramp(0.15, 0.94, p))
        }
    }
}
