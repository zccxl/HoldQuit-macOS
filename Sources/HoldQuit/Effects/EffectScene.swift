import Foundation
import HoldQuitCore
import simd

/// 把某一时刻的动画变成一组图形。长度以图标边长 `size` 为基准，原点在图标中心，y 向下。
struct EffectScene {
    let art: IconArt
    let size: Float
    let time: Float
    let reach: Float
    /// 线条粗细按中号（150 点）设计，其他尺寸等比缩放。
    var unit: Float { size / 150 }
    /// 进度条的浓度。松早了要让位给文字，弹回时很快淡出。
    let shown: Float
    var frame = EffectFrame()

    static let white = SIMD3<Float>(1, 1, 1)
    var main: SIMD3<Float> { art.palette[0] }
    var second: SIMD3<Float> { art.palette.count > 1 ? art.palette[1] : art.palette[0] }

    /// `reach` 是画布中心到边缘的距离，以图标边长为单位。
    /// `shadow` 是图标投影的浓度，松手弹回时用它平滑过渡到静止的图标。
    static func frame(
        _ style: EffectStyle, _ moment: EffectMoment, art: IconArt, size: Float, time: Float, reach: Float = 2.7,
        shadow: Float = 0
    ) -> EffectFrame {
        var scene = EffectScene(art: art, size: size, time: time, reach: reach, shown: 1 - ramp(0, 0.12, shadow))
        scene.frame.under.reserveCapacity(shadow > 0 ? 3 : 2)
        scene.addShadow(shadow, scale: 1)
        let (hold, burst): (Float, Float?) =
            switch moment {
            case .hold(let v): (v, nil)
            case .burst(let v): (1, v)
            }
        switch style {
        case .shatter: scene.shatter(hold, burst)
        case .hole: scene.hole(hold, burst)
        case .crt: scene.television(hold, burst)
        case .slash: scene.slash(hold, burst)
        case .warp: scene.warp(hold, burst)
        case .lightning: scene.lightning(hold, burst)
        case .burn: scene.burn(hold, burst)
        case .dust: scene.dust(hold, burst)
        case .charge: scene.charge(hold, burst)
        case .overload: scene.overload(hold, burst)
        case .flood: scene.flood(hold, burst)
        case .lock: scene.lock(hold, burst)
        case .fuse: scene.fuse(hold, burst)
        case .pixel: scene.pixel(hold, burst)
        }
        return scene.frame
    }

    /// 静止的图标，配合文字提示使用。
    static func still(art: IconArt, size: Float, scale: Float, alpha: Float) -> EffectFrame {
        var scene = EffectScene(art: art, size: size, time: 0, reach: 2.7, shown: 0)
        scene.addShadow(alpha, scale: scale)
        scene.frame.over.append(scene.icon(scale: scale, alpha: alpha))
        return scene.frame
    }

    init(art: IconArt, size: Float, time: Float, reach: Float, shown: Float) {
        self.art = art
        self.size = size
        self.time = time
        self.reach = reach
        self.shown = shown
    }

    // MARK: 碎裂

    private mutating func shatter(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, e = 1 - pow(1 - b, 3.2), fade = 1 - ramp(0.5, 1, b), g = p * p
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.1, 0.6, b)))
        let warm = 1 - ramp(0.05, 0.5, b)
        frame.under.append(
            glow(size * (0.9 + 0.6 * p + 0.5 * e), main, 0.85 * p * warm, at: [-size * 0.1, size * 0.06]))
        frame.under.append(
            glow(size * (0.8 + 0.4 * p + 0.4 * e), second, 0.7 * p * warm, at: [size * 0.16, -size * 0.1]))

        // 裂缝里透出的光
        if b < 0.07 {
            let a = ramp(0.05, 0.5, p) * (1 - b / 0.07)
            frame.under.append(softShape(half: 0.47, corner: 0.21, blur: 0.02 + 0.16 * p, main, a, additive: true))
            frame.under.append(icon(scale: 0.95, alpha: a, whiten: 1))
        }

        pieces(crack: g, shakes: burst == nil, burst: b, fade: fade, extraQuads: burst == nil ? 0 : art.particles.count + 6)

        guard burst != nil else { return }
        for q in art.particles {
            let direction = SIMD2(cos(q.angle), sin(q.angle))
            let distance = 0.3 + q.speed * 1.25 * e
            let length = (1 - b) * q.speed * 0.22 * min(1, b / 0.06)
            let place = q.start * 0.4 + direction * distance + SIMD2(0, b * b * 0.22), head = place * size
            frame.over.append(
                line(
                    from: head - direction * length * size, to: head, width: q.width * unit * (1 - 0.5 * b), q.color,
                    edgeFade(place) * (1 - ramp(0.35 + 0.3 * q.decay, 1, b)), additive: true))
        }
        frame.over.append(
            ring(size * (0.45 + 1.35 * e), width: size * 0.09 * (1 - b), second, 0.75 * (1 - b) * (1 - b)))
        frame.over.append(glow(size * (1.35 + 0.3 * e), Self.white, 1 - ramp(0, 0.32, b)))
        for (i, angle) in [Float(0.12), 0.9, 1.75, 2.5].enumerated() {
            let radius = size * (i % 2 == 0 ? 1.5 : 2)
            frame.over.append(glow(radius, Self.white, 0.9 * (1 - ramp(0, 0.4, b)), squash: 0.03, angle: angle))
        }
    }

    // MARK: 黑洞

    private mutating func hole(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, suck = ramp(0, 0.42, b), fade = 1 - ramp(0.45, 1, b)
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.4, 1, b)))
        frame.under.append(glow(size * (1.25 - 0.3 * suck), main, 0.5 * p * (1 - suck)))

        // 这组光轨全用加法混合。先画所有圆弧，再按端点位置生成光点。
        let alpha = ramp(0.05, 0.6, p) * (1 - suck * 0.4) * fade
        if alpha > 0 {
            frame.over.reserveCapacity(art.trails.count * 3 + 4 + (b > 0.3 ? 75 : 0))
            var heads: [SIMD2<Float>] = []
            heads.reserveCapacity(art.trails.count)
            for t in art.trails {
                let radius = max(0.6, t.radius * size * (1.25 - 0.25 * p) * (1 - suck * 0.96))
                let base = t.angle + t.speed * (p * 2.6 + suck * 4) + time * 0.6
                let width = t.width * unit, half = radius + width
                frame.over.append(
                    quad(3, half: [half, half], angle: base, t.color, alpha, p: [radius, width / 2, t.length, 0], additive: true))
                heads.append(SIMD2(cos(base + t.length), sin(base + t.length)) * radius)
            }
            for (t, head) in zip(art.trails, heads) {
                let width = t.width * unit
                frame.over.append(dot(width / 2, t.color, alpha, at: head))
                frame.over.append(glow(width * 3.2, Self.white, alpha * 0.8, at: head))
            }
        }

        let scale = (1 - 0.3 * p * p) * (1 - suck)
        if scale > 0.02 {
            let half = size * 0.72 * scale
            frame.over.append(
                quad(9, half: [half, half], Self.white, 1, p: [pow(p, 1.5) * 5.2 + suck * 5, 0.72, 0.22 * p, size]))
        }

        let core = size * 0.2 * pow(p, 1.4) * (1 - suck)
        if core > 0.6 {
            let reach = core + size * 0.16
            frame.over.append(
                quad(
                    7, half: [reach, reach], main, 0.9 * p, p: [core + size * 0.04, core + size * 0.04, size * 0.11, 0],
                    additive: true))
            frame.over.append(dot(core, [0.016, 0.016, 0.04], 1, additive: false))
            frame.over.append(ring(core, width: (1.5 + 2.2 * p) * unit, [1, 0.98, 0.94], p))
        }

        guard b > 0.3 else { return }
        let q = (b - 0.3) / 0.7, e = 1 - pow(1 - q, 3), f = 1 - q
        frame.over.append(glow(size * (0.5 + 1.1 * f), Self.white, f * f))
        frame.over.append(glow(size * (1.1 + 1.1 * e), second, f, squash: 0.018 + 0.02 * f))
        frame.over.append(glow(size * (0.7 + 0.6 * e), Self.white, f, squash: 0.018 + 0.02 * f))
        frame.over.append(ring(size * 1.5 * e + 1, width: size * 0.05 * f + 0.4, main, 0.95 * f * f))
        frame.over.append(ring(size * 1.15 * e + 1, width: size * 0.022 * f + 0.4, second, 0.95 * f * f))
        for k in art.particles.prefix(70) {
            let distance = size * (0.05 + k.speed * 0.75 * e)
            frame.over.append(
                dot((k.width * 0.8 * f + 0.2) * unit, k.color, f, at: SIMD2(cos(k.angle * 3), sin(k.angle * 3)) * distance))
        }
    }

    // MARK: 关机

    private mutating func television(_ p: Float, _ burst: Float?) {
        let b = burst ?? 0, squash = ramp(0, 0.34, b), pinch = ramp(0.34, 0.62, b), fade = 1 - ramp(0.72, 1, b), g = p * p
        frame.under.append(spotlight(burst == nil ? ramp(0, 0.3, p) : 1 - ramp(0.6, 1, b)))
        frame.under.append(glow(size * 1.25 * (1 - squash * 0.4), main, 0.5 * p * (1 - pinch)))

        if pinch < 1 {
            let x = (1 + 0.04 * g) * (1 + 0.95 * squash) * (1 - pinch * 0.985)
            let y = (1 + 0.03 * g) * (1 - squash * 0.986)
            let extent = SIMD2<Float>(1.2, 0.8667)
            frame.over.append(
                quad(
                    10, half: extent * SIMD2(x, y) * size, Self.white, 1, p: [p, squash, time, size],
                    q: [extent.x, extent.y, 0, 0]))
        }

        guard squash > 0.35 else { return }
        let length = size * (1.25 * (1 - pinch) + 0.05), a = ramp(0.35, 1, squash) * fade
        let flat = 0.07 + 0.05 * (1 - pinch)
        frame.over.append(glow(length * 1.5, main, a, squash: flat))
        frame.over.append(glow(length * 1.3, second, a * 0.8, squash: flat))
        frame.over.append(glow(length, Self.white, a, squash: flat))

        let f = pinch * fade, q = ramp(0.62, 1, b)
        guard f > 0 else { return }
        frame.over.append(glow(size * (0.34 + 0.5 * q), main, f))
        frame.over.append(glow(size * (0.16 + 0.1 * q), Self.white, f))
        for angle in [Float(0), .pi / 2] {
            frame.over.append(glow(size * (0.5 + 0.8 * q), Self.white, f, squash: 0.022, angle: angle))
        }
        let sparks = art.particles.prefix(46)
        frame.over.reserveCapacity(frame.over.count + sparks.count)
        for k in sparks {
            let distance = size * (0.06 + k.speed * 0.62 * (1 - pow(1 - q, 2)))
            let side = (k.width * 1.5 * (1 - q) + 0.3) * unit
            frame.over.append(
                quad(
                    6, half: [side * 0.8, side / 2], k.color, f,
                    at: SIMD2(cos(k.angle * 2.3), sin(k.angle * 2.3)) * distance, additive: true))
        }
    }

    // MARK: 图形

    /// 飞到画布边缘前淡出，不会被齐刷刷切掉。
    func edgeFade(_ place: SIMD2<Float>) -> Float {
        1 - ramp(reach - 0.6, reach - 0.1, max(abs(place.x), abs(place.y)))
    }

    func quad(
        _ kind: UInt32, half: SIMD2<Float>, angle: Float = 0, _ color: SIMD3<Float>, _ alpha: Float,
        at center: SIMD2<Float> = .zero, p: SIMD4<Float> = .zero, q: SIMD4<Float> = .zero, additive: Bool = false
    ) -> EffectQuad {
        EffectQuad(
            center: center, axisX: SIMD2(cos(angle), sin(angle)) * half.x, axisY: SIMD2(-sin(angle), cos(angle)) * half.y,
            kind: kind, additive: additive ? 1 : 0, color: SIMD4(color, max(0, alpha)), p: p, q: q)
    }

    func glow(
        _ radius: Float, _ color: SIMD3<Float>, _ alpha: Float, at center: SIMD2<Float> = .zero,
        squash: Float = 1, angle: Float = 0
    ) -> EffectQuad {
        quad(0, half: [radius, radius * squash], angle: angle, color, alpha, at: center, additive: true)
    }

    func spotlight(_ alpha: Float) -> EffectQuad {
        quad(1, half: [size * 1.75, size * 1.75], [0.04, 0.043, 0.086], alpha)
    }

    func ring(
        _ radius: Float, width: Float, _ color: SIMD3<Float>, _ alpha: Float, at center: SIMD2<Float> = .zero, additive: Bool = true
    ) -> EffectQuad {
        let half = radius + width / 2 + 1
        return quad(2, half: [half, half], color, alpha, at: center, p: [radius, width / 2, 0, 0], additive: additive)
    }

    func dot(
        _ radius: Float, _ color: SIMD3<Float>, _ alpha: Float, at center: SIMD2<Float> = .zero, additive: Bool = true
    ) -> EffectQuad {
        quad(5, half: [radius + 1, radius + 1], color, alpha, at: center, p: [radius, 0, 0, 0], additive: additive)
    }

    func line(
        from a: SIMD2<Float>, to b: SIMD2<Float>, width: Float, _ color: SIMD3<Float>, _ alpha: Float,
        additive: Bool = false
    ) -> EffectQuad {
        let d = b - a, length = simd_length(d), half = length / 2
        // 直接从端点得到切向和法向。刚出现、尚未拉长的火花仍是圆点。
        let way = length > 0 ? d / length : SIMD2<Float>(1, 0)
        return EffectQuad(
            center: (a + b) / 2, axisX: way * (half + width / 2 + 1), axisY: SIMD2(-way.y, way.x) * (width / 2 + 1),
            kind: 4, additive: additive ? 1 : 0, color: SIMD4(color, max(0, alpha)), p: [half, width / 2, 0, 0])
    }

    /// 图标的碎片。`g` 是还没炸开时裂缝张开的程度，`b` 是炸开的进度。
    mutating func pieces(crack g: Float, shakes: Bool = false, burst b: Float, fade: Float, extraQuads: Int = 0) {
        guard fade > 0 else { return }
        let e = 1 - pow(1 - b, 3.2)
        let drawEdges = g > 0.01, light = ramp(0, 0.45, g)
        // n 个顶点围成 n − 2 个三角形，每条边至多绘制一条裂缝。
        let points = art.shards.reduce(0) { $0 + $1.points.count }
        frame.triangles.reserveCapacity(3 * (points - 2 * art.shards.count))
        if drawEdges { frame.over.reserveCapacity(frame.over.count + points + extraQuads) }
        for s in art.shards {
            let shake = shakes ? sin(time * 46 + s.phase) * g * 0.008 : 0
            let offset =
                s.center * (1 + g * 0.17) + SIMD2(shake, cos(time * 41 + s.phase) * shake)
                + s.direction * s.speed * 1.3 * e + SIMD2(0, b * b * 0.35)
            let alpha = fade * edgeFade(offset)
            guard alpha > 0 else { continue }
            let scale = (1 - 0.045 * g) * (1 + (s.zoom - 1) * e) * (1 - ramp(0.35, 1, b) * 0.75)
            let angle = s.spin * e + s.spin * 0.02 * g
            let flip = scale * cos(s.spin * e * 0.7)
            let axisX = SIMD2(cos(angle), sin(angle)), axisY = SIMD2(-sin(angle), cos(angle))
            // 按多边形边界走一圈，三角扇和裂缝共用相邻的变换结果。
            func vertex(_ i: Int) -> EffectVertex {
                let point = s.points[i], d = point - s.center
                let position = (offset + axisX * d.x * flip + axisY * d.y * scale) * size
                return EffectVertex(position: position, uv: point + 0.5, alpha: alpha)
            }
            let first = vertex(0)
            var from = first
            for i in s.points.indices {
                let closing = i + 1 == s.points.count
                let to = closing ? first : vertex(i + 1)
                if i > 0, !closing {
                    frame.triangles.append(first)
                    frame.triangles.append(from)
                    frame.triangles.append(to)
                }
                if drawEdges, s.edges[i] > 0.05 {
                    frame.over.append(
                        line(from: from.position, to: to.position, width: 0.8 * unit, Self.white, alpha * 0.9 * light * s.edges[i]))
                }
                from = to
            }
        }
    }

    func icon(scale: Float, alpha: Float, whiten: Float = 0, at center: SIMD2<Float> = .zero) -> EffectQuad {
        let half = size / 2 * scale
        return quad(8, half: [half, half], Self.white, alpha, at: center, q: [0, 0, 0, whiten])
    }

    /// 尺寸都以图标边长为单位。
    func softShape(
        half: Float, corner: Float, blur: Float, _ color: SIMD3<Float>, _ alpha: Float,
        at center: SIMD2<Float> = .zero, additive: Bool
    ) -> EffectQuad {
        let reach = (half + blur) * size
        return quad(
            7, half: [reach, reach], color, alpha, at: center, p: SIMD4(half, art.isSquare ? corner : half, blur, 0) * size,
            additive: additive)
    }

    mutating func addShadow(_ alpha: Float, scale: Float) {
        guard alpha > 0 else { return }
        frame.under.append(
            softShape(
                half: 0.5 * scale, corner: 0.3 * scale, blur: 0.24, [0.03, 0.035, 0.07], 0.45 * alpha,
                at: [0, size * 0.09], additive: false))
    }
}

/// `x` 从 `a` 走到 `b` 时，结果从 0 平滑升到 1。
func ramp(_ a: Float, _ b: Float, _ x: Float) -> Float { simd_smoothstep(a, b, x) }
