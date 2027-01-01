import Foundation
import simd

extension EffectScene {
    // MARK: 斩击

    /// 蓄力时刀光沿对角线聚拢，按满后连斩两刀，图标裂成四块滑开。
    mutating func slash(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, fade = 1 - ramp(0.5, 0.95, b), g = p * p
        let first: Float = -0.62, second: Float = 0.5
        func direction(_ a: Float) -> SIMD2<Float> { SIMD2(cos(a), sin(a)) }
        func normal(_ a: Float) -> SIMD2<Float> { SIMD2(-sin(a), cos(a)) }

        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.3, 0.8, b)))
        frame.under.append(glow(size * (0.9 + 0.4 * p), main, 0.45 * p * fade))

        guard burst != nil else {
            let sparks = art.particles.prefix(40)
            frame.over.reserveCapacity(1 + sparks.count + 2)
            let shake = SIMD2(sin(time * 61), cos(time * 53)) * g * 0.006 * size
            frame.over.append(icon(scale: 1 - 0.06 * g, alpha: 1, at: shake))
            // 光点沿刀的方向收拢
            for k in sparks {
                let flow = simd_fract(k.decay + time * (0.9 + k.speed * 0.5))
                let along = (1 - flow) * (k.angle > 0 ? 1.3 : -1.3), across = k.start.y * 0.5 * (1 - flow)
                let head = (direction(first) * along + normal(first) * across) * size
                let tail = head + direction(first) * (along > 0 ? 1 : -1) * 0.16 * (1 - flow) * size
                frame.over.append(line(from: tail, to: head, width: k.width * 0.9 * unit, simd_mix(k.color, Self.white, SIMD3(repeating: 0.3)), min(1, p * 1.6) * flow, additive: true))
            }
            frame.over.append(glow(size * (0.4 + 1.6 * p), Self.white, ramp(0.05, 0.7, p), squash: 0.028, angle: first))
            frame.over.append(glow(size * (0.4 + 1.5 * p), main, ramp(0.1, 0.8, p), squash: 0.13, angle: first))
            return
        }

        let cut1 = 1 - pow(1 - b, 3), late = max(0, (b - 0.16) / 0.84), cut2 = 1 - pow(1 - late, 3)
        for side1 in [Float(1), -1] {
            // 第二刀落下前只分两块，免得提前露出切缝
            for side2 in late > 0 ? [Float(1), -1] : [0] {
                let n1 = normal(first) * side1, n2 = normal(second) * side2
                let slide1 = (n1 * 0.2 + direction(first) * side1 * 0.3) * cut1
                let slide2 = (n2 * 0.3 - direction(second) * side2 * 0.12) * cut2
                let place = slide1 + slide2 + SIMD2(0, late * late * 0.3)
                let half = size / 2 * 0.94
                frame.over.append(
                    quad(
                        12, half: [half, half], angle: (side1 * 0.12 + side2 * 0.2) * cut2, Self.white, fade, at: place * size,
                        p: [n1.x, n1.y, n2.x, n2.y],
                        q: [1 - ramp(0.1, 0.7, b), late > 0 ? 1 - ramp(0.1, 0.7, late) : 0, size, 0]))
            }
        }

        // 两道刀光
        for (angle, age, tint) in [(first, b, main), (second, late, self.second)] where age > 0 {
            let sweep = 1 - pow(1 - min(1, age / 0.16), 2), a = 1 - ramp(0.12, 0.55, age)
            let center = direction(angle) * (sweep - 1) * 1.1 * size
            frame.over.append(glow(size * 2.1 * max(0.1, sweep), tint, a, at: center, squash: 0.13, angle: angle))
            frame.over.append(glow(size * 2.1 * max(0.1, sweep), Self.white, a, at: center, squash: 0.04, angle: angle))
        }
        frame.over.append(glow(size * 1.2, Self.white, 0.75 * (1 - ramp(0, 0.16, b))))
        if late > 0 { frame.over.append(glow(size * 1.5, Self.white, 1 - ramp(0, 0.22, late))) }

        // 沿切口飞出的火花
        let sparks = art.particles.prefix(110)
        frame.over.reserveCapacity(frame.over.count + (late > 0 ? sparks.count : sparks.count / 2))
        for (i, k) in sparks.enumerated() {
            let isFirst = i % 2 == 0, age = isFirst ? b : late
            guard age > 0 else { continue }
            let e = 1 - pow(1 - age, 3), base = isFirst ? first : second
            let way = direction(base + (k.decay - 0.5) * 0.5) * (k.start.x > 0 ? 1 : -1)
            let head = (direction(base) * k.start.x * 0.9 + way * k.speed * 0.75 * e + SIMD2(0, age * age * 0.25)) * size
            frame.over.append(
                line(
                    from: head - way * k.speed * 0.16 * (1 - age) * size, to: head, width: k.width * 0.8 * unit * (1 - 0.5 * age),
                    simd_mix(k.color, Self.white, SIMD3(repeating: 0.4)), edgeFade(head / size) * (1 - ramp(0.3, 0.95, age)),
                    additive: true))
        }
    }

    // MARK: 跃迁

    /// 星光向外加速，图标被拉出残影，按满后冲进远处的一点。
    mutating func warp(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, g = p * p, rush = b * b * (3 - 2 * b), gone = ramp(0.05, 0.42, b)
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.4, 0.9, b)))
        frame.under.append(glow(size * (1 + 0.5 * p), main, 0.5 * p * (1 - gone)))

        let fade = 1 - ramp(0.45, 0.95, b), blue = SIMD3<Float>(0.62, 0.8, 1)
        frame.under.reserveCapacity(frame.under.count + art.particles.count)
        for k in art.particles {
            // 每颗星循环地从中心飞向边缘，越远越快。
            let flow = simd_fract(k.decay + time * 0.5 + (g * 0.9 + rush * 1.6) * (0.5 + k.speed * 0.4))
            let distance = 0.35 + flow * flow * 2
            let length = (0.02 + 0.3 * g + 0.75 * sin(min(1, b * 1.4) * .pi)) * (0.3 + flow)
            let way = SIMD2(cos(k.angle * 7), sin(k.angle * 7))
            let head = way * min(distance + length, reach - 0.05)
            frame.under.append(
                line(
                    from: way * distance * size, to: head * size, width: k.width * 0.75 * unit * (0.4 + flow),
                    simd_mix(k.color, blue, SIMD3(repeating: 0.45)), ramp(0.05, 0.4, p) * min(1, flow * 4) * edgeFade(head) * fade,
                    additive: true))
        }

        if gone < 1 {
            let stretch = 0.02 + 0.42 * g + 2.4 * gone, scale = (1 - 0.12 * g) * pow(1 - gone, 1.6)
            let extent = 0.5 * (1 + stretch)
            let half = size * scale * extent
            frame.over.append(
                quad(
                    14, half: [half, half], Self.white, 1, p: [stretch, 0.12 * g + gone, 0, size * scale],
                    q: [extent, extent, 0, gone * 0.6]))
        }

        guard b > 0.2 else { return }
        let q = (b - 0.2) / 0.8, e = 1 - pow(1 - q, 3), f = 1 - q
        frame.over.append(glow(size * (0.5 + 0.9 * f), Self.white, f * f * ramp(0.2, 0.36, b)))
        frame.over.append(glow(size * (1 + 1.2 * e), blue, f, squash: 0.02 + 0.03 * f))
        frame.over.append(glow(size * (0.6 + 0.7 * e), Self.white, f, squash: 0.016 + 0.02 * f))
        frame.over.append(ring(size * 1.7 * e + 1, width: size * 0.04 * f + 0.4, blue, 0.8 * f * f))
        frame.over.append(ring(size * 1.25 * e + 1, width: size * 0.015 * f + 0.4, main, 0.9 * f * f))
    }

    // MARK: 雷击

    /// 电弧在图标上越爬越密，按满后一道雷从上方劈下来。
    mutating func lightning(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, g = p * p, electric = SIMD3<Float>(0.45, 0.62, 1)
        let tint = simd_mix(electric, main, SIMD3(repeating: 0.25))
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.4, 0.9, b)))
        frame.under.append(glow(size * (1 + 0.5 * p), tint, 0.65 * p * (1 - ramp(0.1, 0.7, b))))

        // 每秒换 24 次形状
        let beat = floor(time * 24)
        var dice = Dice(seed: UInt64(max(0, beat)) &* 7919 &+ 31)

        let shake = SIMD2(dice.next() - 0.5, dice.next() - 0.5) * (burst == nil ? g * 0.035 : 0) * size
        let left = 1 - ramp(0.12, 0.42, b)
        if left > 0 {
            let flicker = burst == nil ? (dice.next() > 0.75 ? 0.35 * g : 0) : 1 - 0.3 * b
            frame.over.append(icon(scale: (1 - 0.04 * g) * (1 + 0.25 * ramp(0.1, 0.42, b)), alpha: left, whiten: flicker, at: shake))
        }

        for i in 0..<7 where Float(i) < 1 + 6 * p {
            guard b < 0.3 else { break }
            let from = dice.next() * 2 * .pi, to = from + (0.7 + dice.next() * 1.5) * (dice.next() > 0.5 ? 1 : -1)
            let a = outline(from) * (1 + 0.2 * p * dice.next()), c = outline(to) * (1 + 0.2 * p * dice.next())
            frame.over.append(
                bolt(from: a * size + shake, to: c * size + shake, sway: 0.26, width: 1.5 + 1.3 * g, seed: dice.next(), tint,
                    ramp(0, 0.3, p) * (0.5 + 0.5 * dice.next())))
        }

        guard burst != nil else { return }
        // 主雷闪三下
        let strike = b < 0.34 ? (b < 0.12 || (b > 0.16 && b < 0.22) || b > 0.26 ? 1 : 0.25) * (1 - ramp(0.24, 0.34, b)) : 0
        if strike > 0 {
            let top = SIMD2((dice.next() - 0.5) * 0.5, -reach + 0.02) * size
            frame.over.append(bolt(from: top, to: .zero, sway: 0.24, width: 3.4, seed: dice.next(), tint, strike))
            for _ in 0..<2 {
                let start = top * (0.35 + dice.next() * 0.4)
                let end = start + SIMD2((dice.next() - 0.5) * 1.8, 0.4 + dice.next() * 0.5) * size
                frame.over.append(bolt(from: start, to: end, sway: 0.14, width: 1.4, seed: dice.next(), tint, strike * 0.8))
            }
        }
        // 落地后向四周窜开的电弧
        let spread = 1 - pow(1 - min(1, b / 0.5), 2), arcFade = 1 - ramp(0.3, 0.72, b)
        if arcFade > 0 {
            for i in 0..<9 {
                let angle = (Float(i) + dice.next() * 0.7) / 9 * 2 * .pi, way = SIMD2(cos(angle), sin(angle))
                let length = 0.5 + spread * (0.6 + dice.next() * 0.7)
                frame.over.append(
                    bolt(from: way * 0.45 * spread * size, to: way * length * size, sway: 0.15, width: 1.7, seed: dice.next(), tint, arcFade))
            }
        }
        let e = 1 - pow(1 - b, 3)
        frame.over.append(glow(size * (1.5 + 0.4 * e), Self.white, 1 - ramp(0, 0.26, b)))
        frame.over.append(glow(size * (0.8 + 0.6 * e), tint, 1 - ramp(0.2, 0.8, b)))
        frame.over.append(ring(size * (0.4 + 1.4 * e), width: size * 0.05 * (1 - b), tint, 0.8 * (1 - b) * (1 - b)))
        let sparks = art.particles.prefix(80)
        frame.over.reserveCapacity(frame.over.count + sparks.count)
        for k in sparks {
            let way = SIMD2(cos(k.angle), sin(k.angle)), head = (way * (0.2 + k.speed * 0.85 * e) + SIMD2(0, b * b * 0.35)) * size
            frame.over.append(
                line(
                    from: head - way * 0.1 * (1 - b) * size, to: head, width: k.width * 0.7 * unit,
                    simd_mix(k.color, electric, SIMD3(repeating: 0.5)), edgeFade(head / size) * (1 - ramp(0.4, 1, b)), additive: true))
        }
    }

    // MARK: 燃烧

    /// 从下往上烧起来，火星往上飘，按满后烧完。
    mutating func burn(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, orange = SIMD3<Float>(1, 0.42, 0.08)
        let amount = burst == nil ? 0.5 * p : 0.5 + 0.95 * (1 - pow(1 - b, 1.6))
        let heat = ramp(0, 0.35, p) * (1 - ramp(0.55, 0.95, b)), level = 0.5 - amount * 0.8
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.45, 0.95, b)))
        frame.under.append(
            glow(size * (1.1 + 0.4 * p), orange, 0.6 * heat * (0.88 + 0.12 * sin(time * 31)), at: [0, max(-0.4, level) * size * 0.6]))

        let extent = SIMD2<Float>(0.72, 0.95)
        frame.over.append(
            quad(11, half: extent * size, Self.white, 1, p: [amount, time, heat, size], q: [extent.x, extent.y, 0, 0]))

        guard heat > 0 else { return }
        let sparks = art.particles.prefix(90)
        frame.over.reserveCapacity(frame.over.count + sparks.count * 2)
        for k in sparks {
            let age = simd_fract(k.decay * 3 + time * (0.55 + k.speed * 0.25))
            let sway = sin(time * 5 + k.angle * 9) * 0.07 * age
            let place = SIMD2(k.start.x * 0.9 + sway, max(-0.45, level) + 0.1 - age * (0.6 + k.speed * 0.45))
            guard place.y > -reach else { continue }
            let a = heat * (1 - age) * min(1, age * 8), radius = k.width * 0.55 * unit * (1.2 - age)
            frame.over.append(dot(radius, simd_mix(orange, [1, 0.85, 0.5], SIMD3(repeating: 1 - age)), a, at: place * size))
            frame.over.append(glow(radius * 5, orange, a * 0.6, at: place * size))
        }
    }

    // MARK: 消散

    /// 图标从一角化成细粉，被风吹走。
    mutating func dust(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.35, 0.95, b)))
        frame.under.append(glow(size * (1.1 + 0.3 * p), main, 0.4 * p * (1 - ramp(0.2, 0.8, b))))
        let progress = burst == nil ? 0.06 + 0.5 * p * p : 0.56 + 1.0 * b
        frame.dust = [progress, time, size, 1 - ramp(0.8, 1, b)]
        for k in art.particles.prefix(60) {
            let age = simd_clamp((progress - 0.25 - k.decay * 0.75) / 0.5, 0, 1)
            guard age > 0, age < 1 else { continue }
            let drift = SIMD2(1.5 + k.speed * 0.4, -0.95 - k.speed * 0.2) * pow(age, 1.5)
            let place = k.start * 0.9 + drift + SIMD2(sin(time * 3 + k.angle * 5), cos(time * 2.6 + k.angle * 4)) * 0.08 * age
            frame.over.append(
                glow(k.width * 3.2 * unit, simd_mix(k.color, Self.white, SIMD3(repeating: 0.4)), sin(age * .pi) * edgeFade(place), at: place * size))
        }
    }

    // MARK: 图形

    func bolt(
        from a: SIMD2<Float>, to b: SIMD2<Float>, sway: Float, width: Float, seed: Float, _ color: SIMD3<Float>, _ alpha: Float
    ) -> EffectQuad {
        let d = b - a, half = max(1, simd_length(d) / 2), swing = sway * size
        return quad(
            13, half: [half, swing + size * 0.12], angle: atan2(d.y, d.x), color, alpha, at: (a + b) / 2,
            p: [half, swing, seed, width * unit], additive: true)
    }

    /// 图标边缘上某个方向的点，圆角方形或圆形。
    private func outline(_ angle: Float) -> SIMD2<Float> {
        let way = SIMD2(cos(angle), sin(angle))
        guard art.isSquare else { return way * 0.5 }
        return way * 0.5 / pow(pow(abs(way.x), 5) + pow(abs(way.y), 5), 0.2)
    }
}
