import Foundation
import simd

/// 进度条明显的几种：按住多久，画面上都有一条看得清的进度。
extension EffectScene {
    // MARK: 充能

    /// 能量环绕着图标充满，按满后收成一点再炸开。
    mutating func charge(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, g = p * p, pull = ramp(0, 0.2, b)
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.2, p) : 1 - ramp(0.35, 0.9, b)))
        frame.under.append(glow(size * (1.2 + 0.3 * p), main, 0.55 * p * (1 - pull)))

        if pull < 1 {
            let beat = burst == nil ? sin(time * 38) * 0.012 * g : 0
            frame.over.append(icon(scale: (1 - 0.08 * g + beat) * (1 - pull), alpha: 1, whiten: 0.25 * g * (1 - shown) + pull))
        }

        let a = shown * (1 - ramp(0.17, 0.25, b))
        if a > 0 {
            let ticks = 60, sparks = art.particles.prefix(burst == nil ? 36 : 0)
            frame.over.reserveCapacity(frame.over.count + ticks + 9 + sparks.count)
            let radius = size * 0.86 * (1 - 0.85 * pull), width = size * 0.105 * (1 - 0.4 * pull)
            let start = -Float.pi / 2, span = max(0.001, p) * 2 * .pi
            frame.over.append(ring(radius, width: width + 4 * unit, Self.ink, 0.6 * a, additive: false))
            frame.over.append(ring(radius, width: width, Self.white, 0.14 * a))
            for i in 0..<ticks {
                let progress = Float(i) / Float(ticks)
                let angle = start + progress * 2 * .pi, way = SIMD2(cos(angle), sin(angle)), isLit = progress < p
                frame.over.append(
                    line(
                        from: way * (radius + size * 0.09), to: way * (radius + size * (isLit ? 0.135 : 0.115)), width: 1.6 * unit,
                        isLit ? simd_mix(second, main, SIMD3(repeating: progress)) : Self.white, a * (isLit ? 1 : 0.25),
                        additive: true))
            }
            let dense = 1 + pull
            frame.over.append(arc(radius, width: width * 3.4, start, span, second, main, 0.55 * a * dense, soft: true))
            frame.over.append(arc(radius, width: width, start, span, second, main, a))
            frame.over.append(arc(radius, width: width * 0.3, start, span, Self.white, Self.white, 0.55 * a))
            let head = SIMD2(cos(start + span), sin(start + span)) * radius
            frame.over.append(dot(width / 2, second, a, at: [0, -radius], additive: false))
            frame.over.append(dot(width / 2, Self.white, a, at: head))
            frame.over.append(glow(size * 0.34, main, a * dense, at: head))
            frame.over.append(glow(size * 0.17, Self.white, a, at: head))
            // 环头甩出的火花
            for k in sparks {
                let age = simd_fract(k.decay + time * 2.4), way = SIMD2(cos(k.angle * 5), sin(k.angle * 5))
                let place = head + way * size * age * (0.12 + 0.12 * k.speed)
                frame.over.append(
                    line(
                        from: place - way * size * 0.05 * (1 - age), to: place, width: k.width * 0.5 * unit,
                        simd_mix(k.color, Self.white, SIMD3(repeating: 0.5)), a * (1 - age), additive: true))
            }
        }

        guard b > 0.17 else { return }
        let q = (b - 0.17) / 0.83, e = 1 - pow(1 - q, 3.2), f = 1 - q
        frame.over.append(glow(size * (1.1 + 0.6 * e), Self.white, 1 - ramp(0, 0.4, q)))
        frame.over.append(glow(size * (1.3 + 0.7 * e), main, f * f))
        frame.over.append(ring(size * (0.15 + 1.75 * e), width: size * 0.13 * f * f + 0.4, main, 0.9 * f))
        frame.over.append(ring(size * (0.1 + 1.35 * e), width: size * 0.05 * f + 0.4, second, 0.9 * f))
        let sparks = art.particles.prefix(120)
        frame.over.reserveCapacity(frame.over.count + sparks.count)
        for (i, k) in sparks.enumerated() {
            // 一半是整齐的光芒，一半是乱飞的火花
            let isRay = i < 28, angle = isRay ? Float(i) / 28 * 2 * .pi + 0.1 : k.angle * 3
            let way = SIMD2(cos(angle), sin(angle)), far = isRay ? (i % 2 == 0 ? 1.75 : 1.3) * e : k.speed * 0.9 * e
            let length = (isRay ? 0.5 : 0.2) * f * min(1, q / 0.08), head = way * (0.1 + far)
            frame.over.append(
                line(
                    from: way * max(0.05, 0.1 + far - length) * size, to: head * size, width: (isRay ? 2.6 : k.width * 0.9) * unit * f + 0.3,
                    isRay ? simd_mix(main, Self.white, SIMD3(repeating: 0.5)) : k.color,
                    edgeFade(head) * (1 - ramp(0.4, 1, q)), additive: true))
        }
    }

    // MARK: 过载

    /// 图标下方的霓虹分段条逐格点亮，按满后过载，图标错位崩掉，格子四散。
    mutating func overload(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, g = p * p, e = 1 - pow(1 - b, 3), count = 14
        let cyan = SIMD3<Float>(0.08, 0.85, 1), violet = SIMD3<Float>(0.55, 0.36, 1), pink = SIMD3<Float>(1, 0.16, 0.5)
        func tone(_ x: Float) -> SIMD3<Float> {
            x < 0.5 ? simd_mix(cyan, violet, SIMD3(repeating: x * 2)) : simd_mix(violet, pink, SIMD3(repeating: x * 2 - 1))
        }
        var dice = Dice(seed: UInt64(max(0, floor(time * 24))) &* 6151 &+ 17)
        let now = tone(p)
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.2, p) : 1 - ramp(0.4, 0.9, b)))
        frame.under.append(glow(size * (1 + 0.5 * p), now, 0.6 * p * (1 - ramp(0.15, 0.7, b))))

        let left = 1 - ramp(0.25, 0.6, b)
        if left > 0 {
            let extent = SIMD2<Float>(1.4, 0.56), wild = burst == nil ? 0.75 * g : 1 + 1.3 * ramp(0, 0.5, b)
            frame.over.append(
                quad(10, half: extent * size, Self.white, left, p: [wild, 0, time, size], q: [extent.x, extent.y, 0, 0]))
        }

        let shake = burst == nil ? SIMD2(dice.next() - 0.5, dice.next() - 0.5) * 0.03 * ramp(0.6, 1, p) * size : .zero
        let center = SIMD2(0, size * 0.88) + shake, wide = size * 1.12, tall = size * 0.14, slant: Float = 0.55
        let a = shown * (1 - ramp(0.04, 0.14, b))
        if a > 0 {
            frame.over.append(slab(center, [wide + size * 0.05, tall + size * 0.045], slant: slant, Self.ink, 0.72 * a))
            for side in [Float(-1), 1] {
                let y = side * (tall + size * 0.045)
                let from = SIMD2(-wide - size * 0.05 - y * slant, y), to = SIMD2(wide + size * 0.05 - y * slant, y)
                frame.over.append(line(from: center + from, to: center + to, width: 1.6 * unit, now, 0.9 * a, additive: true))
            }
            let lit = center + SIMD2(-wide + wide * p, 0)
            frame.over.append(glow(max(size * 0.3, wide * p * 1.35), now, 0.75 * a * ramp(0, 0.15, p), at: lit, squash: 0.36 / max(0.3, p * 1.35)))
        }
        let step = wide * 2 / Float(count)
        for i in 0..<count {
            let x = (Float(i) + 0.5) / Float(count), on = simd_clamp(p * Float(count) - Float(i), 0, 1)
            var place = center + SIMD2(-wide + step * (Float(i) + 0.5), 0)
            var half = SIMD2(step * 0.37, tall), alpha = shown
            if burst != nil {
                let rise = simd_fract(Float(i) * 0.618) - 0.5
                place += SIMD2((x - 0.5) * 2.1 * e, rise * 1.9 * e + b * b * 0.4) * size
                half *= 1 - 0.6 * b
                alpha = (1 - ramp(0.35, 0.85, b)) * edgeFade(place / size)
            }
            if on < 1 { frame.over.append(slab(place, half, slant: slant, Self.white, 0.1 * alpha)) }
            guard on > 0 else { continue }
            // 刚点亮的格子先是白的
            let fresh = burst == nil ? 1 - ramp(0, 2.2, p * Float(count) - Float(i)) : 1 - ramp(0.02, 0.3, b)
            frame.over.append(slab(place, half, slant: slant, simd_mix(tone(x), Self.white, SIMD3(repeating: fresh * 0.85)), on * alpha))
        }
        if burst == nil {
            let head = center + SIMD2(-wide + wide * 2 * p, 0)
            frame.over.append(glow(size * 0.5, Self.white, 0.9 * a, at: head, squash: 0.09, angle: .pi / 2 + 0.5))
            frame.over.append(glow(size * 0.26, now, a, at: head))
            // 进度头往图标上放电
            for _ in 0..<3 where p > 0.12 {
                let target = SIMD2((dice.next() - 0.5) * 0.8, 0.15 + dice.next() * 0.3) * size
                frame.over.append(bolt(from: head, to: target, sway: 0.13, width: 1.6, seed: dice.next(), now, a * (0.4 + 0.6 * dice.next())))
            }
            return
        }
        frame.over.append(glow(size * 2, Self.white, 1 - ramp(0, 0.3, b), at: center, squash: 0.1))
        frame.over.append(glow(size * 1.6, pink, 1 - ramp(0.1, 0.6, b), at: center, squash: 0.35))
        frame.over.append(glow(size * (1.1 + 0.5 * e), Self.white, 0.9 * (1 - ramp(0, 0.24, b))))
        if b < 0.45 {
            for i in 0..<7 {
                let x = (Float(i) / 6 - 0.5) * 1.9 * size, top = SIMD2((dice.next() - 0.5) * 2.4, -0.5 - dice.next() * 0.9) * size
                frame.over.append(bolt(from: center + SIMD2(x, 0), to: top, sway: 0.2, width: 2, seed: dice.next(), tone(Float(i) / 6), 1 - ramp(0.15, 0.45, b)))
            }
        }
        let sparks = art.particles.prefix(70)
        frame.over.reserveCapacity(frame.over.count + sparks.count)
        for k in sparks {
            let way = SIMD2(cos(k.angle * 3), sin(k.angle * 3)), place = SIMD2(k.start.x * 1.6, 0.6) + way * k.speed * 0.8 * e
            frame.over.append(
                line(
                    from: (place - way * 0.13 * (1 - b)) * size, to: place * size, width: k.width * 0.7 * unit, tone(k.decay),
                    edgeFade(place) * (1 - ramp(0.4, 0.95, b)), additive: true))
        }
    }

    // MARK: 灌注

    /// 图标褪成灰色，彩色的液面从底部涨上来，灌满后撑破溅开。
    mutating func flood(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, swell = ramp(0, 0.16, b), popped = ramp(0.13, 0.2, b)
        // 黑白图标没有颜色可用，灌蓝色的水
        let water = main.max() - main.min() > 0.2 ? main : SIMD3<Float>(0.16, 0.62, 1)
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.2, p) : 1 - ramp(0.4, 0.95, b)))
        frame.under.append(glow(size * (1.05 + 0.35 * p), water, 0.7 * p * (1 - ramp(0.15, 0.6, b))))

        if popped < 1 {
            let scale = 1 + 0.03 * p + 0.2 * swell, surface = 0.52 - 1.04 * p
            frame.under.append(softShape(half: 0.5 * scale, corner: 0.23, blur: 0.07, water, shown * (0.35 + 0.5 * p) * (1 - popped), additive: true))
            let half = size / 2 * scale
            frame.over.append(
                quad(17, half: [half, half], water, 1 - popped, p: [surface, time, burst == nil ? 1 : 1 - swell, size * scale], q: [shown, 0, 0, 0.7 * swell]))
            if burst == nil {
                for k in art.particles.prefix(26) {
                    let rise = simd_fract(k.decay + time * (0.7 + 0.4 * k.speed)), y = 0.44 - rise * (0.44 - surface)
                    guard y > surface + 0.04 else { continue }
                    let place = SIMD2(k.start.x * 0.78 + sin(time * 9 + k.angle * 7) * 0.012, y) * size, radius = k.width * 0.9 * unit
                    frame.over.append(ring(radius, width: 0.9 * unit, Self.white, 0.75 * shown, at: place))
                }
                let edge = SIMD2(0, surface * size)
                frame.over.append(glow(size * 0.78, Self.white, 0.75 * shown * ramp(0, 0.1, p), at: edge, squash: 0.07))
                frame.over.append(glow(size * 0.85, water, 0.8 * shown * ramp(0, 0.1, p), at: edge, squash: 0.2))
            }
        }

        guard b > 0.13 else { return }
        let q = (b - 0.13) / 0.87, e = 1 - pow(1 - q, 2.4), a = 1 - ramp(0.55, 1, q)
        frame.under.append(ring(size * (0.5 + 1.2 * e), width: size * 0.1 * (1 - q), water, 0.7 * (1 - q)))
        frame.under.append(ring(size * (0.4 + 0.8 * e), width: size * 0.04 * (1 - q), Self.white, 0.6 * (1 - q)))
        let drops = art.particles.prefix(130), bigDrops = 34
        frame.over.reserveCapacity(frame.over.count + drops.count + bigDrops + 1)
        for (i, k) in drops.enumerated() {
            // 大水珠慢，小水珠快
            let isBig = i < bigDrops, push = isBig ? 0.35 + k.speed * 0.45 : k.speed * 0.95
            let way = SIMD2(cos(k.angle), sin(k.angle) - 0.45), velocity = way * push * pow(1 - q, 1.4) * 2.4 + SIMD2(0, 2.6 * q)
            let place = k.start * 0.75 + way * push * e + SIMD2(0, 1.3 * q * q)
            let radius = (isBig ? 5 + k.width * 2.6 : k.width * 1.15) * unit * (1 - 0.55 * q), tail = velocity * (isBig ? 0.03 : 0.05)
            let fade = a * edgeFade(place), tone = simd_mix(water, Self.white, SIMD3(repeating: 0.12 * k.decay))
            frame.over.append(line(from: (place - tail) * size, to: place * size, width: radius * 2, tone, 0.94 * fade))
            if isBig {
                frame.over.append(dot(radius * 0.3, Self.white, 0.85 * fade, at: place * size - SIMD2(radius, radius) * 0.32))
            }
        }
        frame.over.append(glow(size * 1.2, Self.white, 0.8 * (1 - ramp(0, 0.25, q))))
    }

    // MARK: 锁定

    /// 准星收拢，刻度和百分比一起走到 100，锁定后一击打碎。
    mutating func lock(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, hit = ramp(0.2, 0.24, b), after = max(0, (b - 0.22) / 0.78), e = 1 - pow(1 - after, 3)
        let cyan = SIMD3<Float>(0.3, 0.9, 1), red = SIMD3<Float>(1, 0.2, 0.22)
        let tint = burst == nil ? simd_mix(cyan, red, SIMD3(repeating: ramp(0.55, 0.95, p))) : red
        // 锁定的一瞬闪两下
        let blink: Float = burst != nil && b < 0.2 && simd_fract(b / 0.1) > 0.6 ? 0.35 : 1
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.2, p) : 1 - ramp(0.4, 0.9, b)))
        frame.under.append(glow(size * (1.1 + 0.3 * p), tint, 0.5 * p * (1 - ramp(0.2, 0.6, b))))

        if hit < 1 {
            frame.over.append(icon(scale: 1 - 0.06 * p, alpha: 1, whiten: burst == nil ? 0 : 0.25 * blink))
            let sweep = sin(time * 13) * 0.46 * size
            frame.over.append(glow(size * 0.66, tint, 0.9 * shown * ramp(0, 0.2, p), at: [0, sweep], squash: 0.05))
        } else {
            pieces(crack: 0, burst: after, fade: 1 - ramp(0.45, 0.95, after))
        }

        let a = shown * (1 - ramp(0.2, 0.55, b))
        if a > 0 {
            let radius = size * (0.98 + 0.7 * e), count = 48
            // 刻度外还有 3 条环带、19 条框线和 25 个数字及百分号图元。
            frame.over.reserveCapacity(frame.over.count + count + 3 + 19 + 25)
            frame.over.append(ring(radius, width: size * 0.17, Self.ink, 0.5 * a * (1 - hit), additive: false))
            frame.over.append(ring(radius - size * 0.1, width: 1.2 * unit, tint, 0.6 * a))
            frame.over.append(arc(radius, width: size * 0.36, -.pi / 2, max(0.001, p) * 2 * .pi, tint, tint, 0.4 * a, soft: true))
            for i in 0..<count {
                let x = (Float(i) + 0.5) / Float(count), angle = -Float.pi / 2 + x * 2 * .pi, way = SIMD2(cos(angle), sin(angle))
                let on = simd_clamp(p * Float(count) - Float(i), 0, 1), isMajor = i % 12 == 0
                frame.over.append(
                    line(
                        from: way * (radius - size * 0.055), to: way * (radius + size * (isMajor ? 0.09 : 0.055)), width: 3.4 * unit,
                        on > 0 ? tint : Self.white, a * blink * (on > 0 ? 0.35 + 0.65 * on : 0.2), additive: true))
            }

            // 四角的框由外向内收，边转边正
            let near = 1 - pow(1 - p, 2), half = size * (1.3 - 0.66 * near - 0.05 * ramp(0, 0.08, b) + 0.9 * e), turn = (1 - near) * 0.6, arm = size * 0.2
            let u = SIMD2(cos(turn), sin(turn)), v = SIMD2(-sin(turn), cos(turn))
            for (x, y) in [(Float(-1), Float(-1)), (1, -1), (1, 1), (-1, 1)] {
                let corner = u * x * half + v * y * half
                for way in [u * -x, v * -y] {
                    frame.over.append(line(from: corner, to: corner + way * arm, width: 4 * unit, tint, a * blink, additive: true))
                    frame.over.append(line(from: corner, to: corner + way * arm, width: 1.4 * unit, Self.white, 0.8 * a * blink, additive: true))
                }
            }
            for way in [SIMD2<Float>(1, 0), [-1, 0], [0, -1]] {
                frame.over.append(line(from: way * (radius + size * 0.14), to: way * (radius + size * 0.5), width: 1.4 * unit, tint, 0.8 * a, additive: true))
            }
            number(Int((p * 100).rounded(.down)), at: [0, size * 1.44 + size * 0.25 * e], height: size * 0.42, tint, a * blink)
        }

        guard b > 0.18 else { return }
        for angle in [Float.pi / 4, -.pi / 4] {
            frame.over.append(glow(size * 2.5, red, 1 - ramp(0.24, 0.6, b), squash: 0.07, angle: angle))
            frame.over.append(glow(size * 2.5, Self.white, 1 - ramp(0.24, 0.5, b), squash: 0.022, angle: angle))
        }
        frame.over.append(glow(size * 1.5, Self.white, 1 - ramp(0, 0.3, after)))
        frame.over.append(ring(size * (0.2 + 1.6 * e), width: size * 0.07 * (1 - after) + 0.4, red, 0.9 * pow(1 - after, 2)))
        let sparks = art.particles.prefix(80)
        frame.over.reserveCapacity(frame.over.count + sparks.count)
        for k in sparks {
            let way = SIMD2(cos(k.angle), sin(k.angle)), head = way * (0.15 + k.speed * 1.1 * e) + SIMD2(0, after * after * 0.2)
            frame.over.append(
                line(
                    from: (head - way * 0.2 * (1 - after)) * size, to: head * size, width: k.width * 0.8 * unit,
                    simd_mix(red, k.color, SIMD3(repeating: k.decay)), edgeFade(head) * (1 - ramp(0.35, 0.9, after)), additive: true))
        }
    }

    // MARK: 引信

    /// 火花沿着引信一路烧到图标，烧完就炸。
    mutating func fuse(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, g = p * p, orange = SIMD3<Float>(1, 0.5, 0.1), pale = SIMD3<Float>(1, 0.88, 0.6)
        var dice = Dice(seed: UInt64(max(0, floor(time * 36))) &* 4093 &+ 5)
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.2, p) : 1 - ramp(0.45, 0.95, b)))

        guard burst != nil else {
            let path = Self.fusePath, last = Float(path.count - 1), at = p * last
            let head = simd_mix(path[Int(at)], path[min(path.count - 1, Int(at) + 1)], SIMD2(repeating: at - floor(at))) * size
            frame.under.append(glow(size * 1.3, orange, (0.25 + 0.35 * g) * shown, at: head * 0.5))
            let sparks = art.particles.prefix(44)
            frame.over.reserveCapacity((path.count - 1) * 2 + 3 + 16 + sparks.count)
            for i in 0..<(path.count - 1) {
                let from = path[i] * size, to = path[i + 1] * size, gone = at - Float(i)
                if gone < 1 {
                    let start = gone > 0 ? head : from
                    frame.over.append(line(from: start, to: to, width: 12 * unit, Self.ink, 0.75 * shown))
                    frame.over.append(line(from: start, to: to, width: 8.5 * unit, i % 2 == 0 ? [0.93, 0.8, 0.58] : [0.72, 0.55, 0.34], shown))
                } else {
                    // 烧过的地方余烬渐暗，留一道灰
                    let heat = exp(-(gone - 1) * 0.16)
                    frame.over.append(line(from: from, to: to, width: 4 * unit, [0.2, 0.17, 0.16], 0.7 * shown))
                    frame.over.append(line(from: from, to: to, width: 6 * unit * heat + 0.6, orange, heat * shown, additive: true))
                }
            }
            let shake = SIMD2(dice.next() - 0.5, dice.next() - 0.5) * 0.035 * g * size
            frame.over.append(icon(scale: 1 + 0.05 * g, alpha: 1, whiten: 0.3 * ramp(0.75, 1, p) * shown, at: shake))
            frame.over.append(glow(size * 0.7, orange, shown, at: head))
            frame.over.append(glow(size * 0.32, Self.white, shown, at: head))
            for i in 0..<16 {
                let angle = (Float(i) + dice.next()) / 16 * 2 * .pi, way = SIMD2(cos(angle), sin(angle)), far = 0.1 + 0.32 * dice.next()
                frame.over.append(line(from: head + way * 0.03 * size, to: head + way * far * size, width: 2.2 * unit, pale, shown, additive: true))
            }
            for k in sparks {
                let age = simd_fract(k.decay + time * 2.1), way = SIMD2(cos(k.angle * 5), sin(k.angle * 5))
                let place = head + (way * age * (0.2 + 0.2 * k.speed) + SIMD2(0, age * age * 0.4)) * size
                frame.over.append(dot(k.width * 0.6 * unit, simd_mix(orange, pale, SIMD3(repeating: 1 - age)), shown * (1 - age), at: place))
            }
            return
        }

        let e = 1 - pow(1 - b, 3)
        frame.under.append(glow(size * 2, orange, 1 - ramp(0.1, 0.7, b)))
        frame.under.append(quad(18, half: SIMD2(repeating: size * (0.7 + 1.1 * e)), orange, 1 - ramp(0.7, 1, b), p: [b, time, 0, 0]))
        pieces(crack: 0, burst: b, fade: 1 - ramp(0.5, 0.95, b))
        frame.over.reserveCapacity(art.particles.count + 2)
        frame.over.append(ring(size * (0.4 + 1.6 * e), width: size * 0.1 * (1 - b) + 0.4, pale, 0.85 * pow(1 - b, 2)))
        for k in art.particles {
            let way = SIMD2(cos(k.angle), sin(k.angle) - 0.12), head = way * (0.2 + k.speed * 1.05 * e) + SIMD2(0, b * b * 0.7)
            frame.over.append(
                line(
                    from: (head - way * 0.2 * (1 - b)) * size, to: head * size, width: k.width * 0.95 * unit * (1 - 0.5 * b),
                    simd_mix(orange, pale, SIMD3(repeating: k.decay)), edgeFade(head) * (1 - ramp(0.4 + 0.3 * k.decay, 1, b)), additive: true))
        }
        frame.over.append(glow(size * (1.7 + 0.3 * e), Self.white, 1 - ramp(0, 0.24, b)))
    }

    /// 引信的走向，以图标边长为单位，等距取点。
    private static let fusePath: [SIMD2<Float>] = {
        // 从左下角起，在图标下面起伏一段，绕过右侧，从顶上接进图标
        let corners: [SIMD2<Float>] = [
            [-1.12, 0.62], [-0.86, 0.9], [-0.5, 0.7], [-0.14, 0.9], [0.24, 0.72], [0.62, 0.88], [0.92, 0.62], [0.82, 0.24],
            [0.96, -0.16], [0.84, -0.6], [0.5, -0.84], [0.16, -0.78], [0, -0.47],
        ]
        var fine: [SIMD2<Float>] = []
        for i in 0..<(corners.count - 1) {
            let a = corners[max(0, i - 1)], b = corners[i], c = corners[i + 1], d = corners[min(corners.count - 1, i + 2)]
            for k in 0..<16 {
                let t = Float(k) / 16
                let x = (c - a) * t, y = (a * 2 - b * 5 + c * 4 - d) * t * t, z = (b * 3 - a - c * 3 + d) * t * t * t
                fine.append((b * 2 + x + y + z) / 2)
            }
        }
        fine.append(corners.last!)
        let total = zip(fine, fine.dropFirst()).reduce(Float(0)) { $0 + simd_distance($1.0, $1.1) }, step = total / 72
        var path = [fine[0]], walked: Float = 0
        for (a, b) in zip(fine, fine.dropFirst()) {
            let length = simd_distance(a, b)
            while path.count < 72, walked + length >= Float(path.count) * step {
                path.append(simd_mix(a, b, SIMD2(repeating: (Float(path.count) * step - walked) / length)))
            }
            walked += length
        }
        return path + [fine.last!]
    }()

    // MARK: 像素

    /// 图标越来越糊成大方块，下面的像素血条一格格涨满，然后散成一地方块。
    mutating func pixel(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, u = size / 24, e = 1 - pow(1 - b, 2.6)
        let colors: [SIMD3<Float>] = [[0.2, 0.9, 0.45], [0.62, 0.93, 0.25], [1, 0.87, 0.2], [1, 0.55, 0.15], [1, 0.25, 0.32]]
        func snap(_ place: SIMD2<Float>) -> SIMD2<Float> { (place / u).rounded(.toNearestOrAwayFromZero) * u }
        func box(_ place: SIMD2<Float>, _ half: SIMD2<Float>, _ color: SIMD3<Float>, _ alpha: Float) -> EffectQuad {
            quad(6, half: half, color, alpha, at: place)
        }
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.2, p) : 1 - ramp(0.45, 0.95, b)))
        frame.under.append(glow(size * 1.3, main, 0.45 * p * (1 - ramp(0.2, 0.7, b))))

        frame.over.reserveCapacity(burst == nil ? 36 : art.blocks.count + (b < 0.6 ? 56 : 12))
        if burst == nil {
            let cells: Float = p < 0.05 ? 0 : p < 0.2 ? 48 : p < 0.4 ? 32 : p < 0.6 ? 24 : p < 0.8 ? 16 : 12
            let hop = p > 0.8 ? snap([0, sin(time * 60) > 0 ? -u : 0]) : .zero
            frame.over.append(cells == 0 ? icon(scale: 1, alpha: 1) : quad(19, half: [size / 2, size / 2], Self.white, 1, at: hop, p: [cells, 0, 0, 0]))
        } else {
            let blinkOut: Float = b > 0.6 && simd_fract(b * 14) > 0.5 ? 0.25 : 1
            for (i, k) in art.blocks.enumerated() {
                let chance = simd_fract(Float(i) * 0.618), way = simd_normalize(k.start + SIMD2(0.001, -0.12))
                let place = k.start + way * (0.25 + 1.35 * chance) * e + SIMD2(0, 1.5 * b * b)
                let half = size / 24 * (b < 0.3 ? 1.25 : b < 0.6 ? 1 : 0.7), flash = 1 - ramp(0, 0.16, b)
                frame.over.append(
                    box(snap(place * size), [half, half], simd_mix(k.color, Self.white, SIMD3(repeating: flash)), edgeFade(place) * blinkOut * (b > 0.92 ? 0.4 : 1)))
            }
            for i in 0..<28 where b < 0.6 {
                let angle = Float(i) / 28 * 2 * .pi, place = SIMD2(cos(angle), sin(angle)) * (0.35 + 1.3 * e) * size
                frame.over.append(box(snap(place), [u, u] * (b < 0.3 ? 1.25 : 0.75), colors[i % 5], 1 - ramp(0.4, 0.6, b)))
            }
        }

        // 血条：白框缺四个角，十格
        let cells = 10, cell = u * 2, center = SIMD2(0, u * 20), wide = cell * Float(cells) + u * 0.5, tall = u * 3
        let a = shown * (1 - ramp(0.16, 0.2, b)), isFlash = burst != nil && simd_fract(b / 0.08) < 0.5
        if a > 0 {
            frame.over.append(box(center, [wide + u, tall + u], Self.ink, 0.55 * a))
            for s in [Float(-1), 1] {
                frame.over.append(box(center + [0, s * (tall + u * 0.5)], [wide, u * 0.5], Self.white, a))
                frame.over.append(box(center + [s * (wide + u * 0.5), 0], [u * 0.5, tall], Self.white, a))
            }
        }
        // 只有完成信号才能点亮最后一格。
        let lit = burst == nil ? min(cells - 1, Int((p * Float(cells)).rounded(.up))) : cells
        for i in 0..<cells {
            let place = center + SIMD2((Float(i) - Float(cells - 1) / 2) * cell * 2, 0), color = colors[i / 2]
            guard burst == nil || b < 0.16 else {
                // 满格后掉下去
                let t = max(0, b - 0.16 - Float(i % 3) * 0.03), hop = SIMD2((Float(i) - 4.5) * 0.12 * t, 3.4 * t * t - 0.9 * t) * size
                let spot = place + hop
                frame.over.append(box(snap(spot), [cell * 0.8, tall * 0.8] * (b > 0.5 ? 0.6 : 1), color, edgeFade(spot / size) * (1 - ramp(0.6, 0.85, b))))
                continue
            }
            let half = SIMD2(cell - u * 0.25, tall - u * 0.5)
            guard i < lit else { continue }
            frame.over.append(box(place, half, isFlash ? Self.white : color, shown))
            frame.over.append(box(place - [0, half.y * 0.55], [half.x, half.y * 0.25], Self.white, 0.5 * shown))
        }
        if burst == nil {
            // 新亮的一格往上蹦几个小方块
            let head = center + SIMD2((Float(lit - 1) - Float(cells - 1) / 2) * cell * 2, -tall)
            for k in art.particles.prefix(9) {
                let age = simd_fract(k.decay + time * 3), hop = SIMD2(k.start.x * 0.5 * age, age * age * 0.5 - age * 0.55) * size
                frame.over.append(box(snap(head + hop), [u, u] * 0.5, colors[min(4, max(0, lit - 1) / 2)], shown * (age < 0.75 ? 1 : 0)))
            }
        } else {
            frame.over.append(glow(size * 1.4, Self.white, 1 - ramp(0, 0.2, b)))
        }
    }

    // MARK: 图形

    /// 压在进度条底下的深色，浅色背景上也看得清。
    static let ink = SIMD3<Float>(0.03, 0.035, 0.07)

    /// 边缘平滑的平行四边形，`slant` 是向右倾斜的程度。
    private func slab(
        _ center: SIMD2<Float>, _ half: SIMD2<Float>, slant: Float = 0, _ color: SIMD3<Float>, _ alpha: Float
    ) -> EffectQuad {
        EffectQuad(
            center: center, axisX: [half.x, 0], axisY: [-slant * half.y, half.y], kind: 16, color: SIMD4(color, max(0, alpha)))
    }

    /// 从 `start` 起顺时针转过 `span` 的一段环，颜色从 `from` 过渡到 `to`。
    func arc(
        _ radius: Float, width: Float, _ start: Float, _ span: Float, _ from: SIMD3<Float>, _ to: SIMD3<Float>, _ alpha: Float,
        soft: Bool = false
    ) -> EffectQuad {
        let half = radius + width / 2 + 1
        return quad(
            15, half: [half, half], angle: start, from, alpha, p: [radius, width / 2, span, soft ? 1 : 0], q: SIMD4(to, 0), additive: soft)
    }

    /// 七段数码管样式的百分比，没亮的笔画留一点底影。
    private mutating func number(_ value: Int, at center: SIMD2<Float>, height: Float, _ color: SIMD3<Float>, _ alpha: Float) {
        let slant: Float = 0.16, wide = height * 0.52, advance = height * 0.76, thick = height * 0.075
        // 笔画顺序：上、右上、右下、下、左下、左上、中
        let shapes = [0b0111111, 0b0000110, 0b1011011, 0b1001111, 0b1100110, 0b1101101, 0b1111101, 0b0000111, 0b1111111, 0b1101111]
        let percent = min(100, max(0, value))
        var divisor = 100
        frame.over.append(slab(center, [advance * 2.3, height * 0.72], slant: slant, Self.ink, 0.6 * alpha))
        func place(_ x: Float, _ y: Float) -> SIMD2<Float> { center + SIMD2(x - y * slant, y) }
        for column in 0..<3 {
            let x = (Float(column) - 1.5) * advance
            let shape = percent >= divisor || divisor == 1 ? shapes[percent / divisor % 10] : 0
            divisor /= 10
            for k in 0..<7 {
                let on = shape >> k & 1 == 1, isFlat = k == 0 || k == 3 || k == 6
                let dx: Float = isFlat ? 0 : (k == 1 || k == 2 ? wide / 2 : -wide / 2)
                let dy: Float = k == 0 ? -height / 2 : k == 3 ? height / 2 : k == 6 ? 0 : (k == 1 || k == 5 ? -height / 4 : height / 4)
                let half: SIMD2<Float> = isFlat ? [wide / 2 - thick * 0.5, thick] : [thick, height / 4 - thick * 0.6]
                frame.over.append(slab(place(x + dx, dy), half, slant: slant, on ? simd_mix(color, Self.white, SIMD3(repeating: 0.25)) : Self.white, alpha * (on ? 1 : 0.09)))
            }
        }
        let x = advance * 1.5, small = height * 0.075
        frame.over.append(ring(small, width: thick * 1.3, color, alpha, at: place(x - height * 0.15, -height * 0.24)))
        frame.over.append(ring(small, width: thick * 1.3, color, alpha, at: place(x + height * 0.15, height * 0.24)))
        frame.over.append(line(from: place(x - height * 0.15, height * 0.34), to: place(x + height * 0.15, -height * 0.34), width: thick * 1.4, color, alpha))
    }
}
