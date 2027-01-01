import AppKit
import simd

/// 从应用图标里取出动画要用的主色、碎片形状和粒子。
struct IconArt: Sendable {
    /// 预乘透明度的 RGBA 只在准备素材和上传纹理时使用，图标缓存只保留分析结果和纹理。
    struct Prepared: Sendable {
        let pixels: [UInt8]
        let art: IconArt

        init(icon: CGImage, seed: String) {
            pixels = IconArt.render(icon)
            art = IconArt(pixels: pixels, seed: seed)
        }
    }

    struct Shard {
        let points: [SIMD2<Float>]
        /// 每条边所在位置图标的不透明度。不是方形的图标，空白处不画裂缝。
        let edges: [Float]
        let center: SIMD2<Float>
        let direction: SIMD2<Float>
        let speed, spin, zoom, phase: Float
    }
    struct Particle {
        let start: SIMD2<Float>
        let angle, speed, width, decay: Float
        let color: SIMD3<Float>
    }
    struct Trail {
        let radius, angle, length, width, speed: Float
        let color: SIMD3<Float>
    }

    struct Block {
        let start: SIMD2<Float>
        let color: SIMD3<Float>
    }

    static let side = 256

    /// 图标是不是圆角方形。圆形或异形图标的投影和柔光用圆的。
    let isSquare: Bool
    let palette: [SIMD3<Float>]
    let shards: [Shard]
    let particles: [Particle]
    let trails: [Trail]
    /// 图标缩成 12×12 的像素画，空白处没有。
    let blocks: [Block]

    /// 在持有图像的线程上完成转换，跨任务只传递不可变的 CGImage。
    static func bitmap(_ image: NSImage) -> CGImage? {
        var rect = NSRect(x: 0, y: 0, width: side, height: side)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    private init(pixels: [UInt8], seed: String) {
        let number = seed.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        var dice = Dice(seed: number)
        isSquare = [SIMD2<Float>(0.13, 0.13), [0.87, 0.13], [0.13, 0.87], [0.87, 0.87]]
            .allSatisfy { Self.color(pixels, $0.x, $0.y).w > 0.5 }
        palette = Self.palette(pixels, &dice)
        let palette = palette
        shards = Self.shards(pixels, &dice)
        blocks = Self.blocks(pixels)

        particles = (0..<170).map { i in
            let u = dice.next(), v = dice.next()
            let c = Self.color(pixels, u, v)
            let isVivid = c.w > 0.78 && max(c.x, c.y, c.z) > 0.35
            return Particle(
                start: [u - 0.5, v - 0.5],
                angle: atan2(v - 0.5, u - 0.5) + (dice.next() - 0.5) * 0.9,
                speed: 0.5 + pow(dice.next(), 2) * 1.9,
                width: 1 + dice.next() * 2.6,
                decay: dice.next(),
                color: isVivid ? [c.x, c.y, c.z] : palette[i % palette.count])
        }
        trails = (0..<34).map { i in
            Trail(
                radius: 0.62 + pow(dice.next(), 1.3) * 0.62, angle: dice.next() * 2 * .pi,
                length: 0.5 + dice.next() * 1.7, width: 1 + dice.next() * 4.5,
                speed: 1.4 + dice.next() * 1.6, color: palette[i % palette.count])
        }
    }

    // MARK: 图像

    private static func render(_ icon: CGImage) -> [UInt8] {
        let whole = CGRect(x: 0, y: 0, width: side, height: side)
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            context.interpolationQuality = .high
            context.draw(icon, in: whole)

            // 测出系统图标的留白后，直接在同一块位图上从原图重画。
            guard let rect = drawRect(UnsafeRawBufferPointer(buffer)), rect != whole else { return }
            context.clear(whole)
            context.draw(icon, in: rect)
        }
        return bytes
    }

    private static func drawRect(_ bytes: UnsafeRawBufferPointer) -> CGRect? {
        var minX = side, maxX = -1, minY = side, maxY = -1
        for y in 0..<side {
            let row = y * side * 4 + 3
            guard let left = (0..<side).first(where: { bytes[row + $0 * 4] > 128 }) else { continue }
            var right = side - 1
            while right > left, bytes[row + right * 4] <= 128 { right -= 1 }
            minX = min(minX, left)
            maxX = max(maxX, right)
            minY = min(minY, y)
            maxY = y
        }
        guard maxX > minX, maxY > minY else { return nil }
        let content = CGFloat(max(maxX - minX, maxY - minY) + 1)
        let scale = CGFloat(side - 2) / content
        let midX = CGFloat(minX + maxX + 1) / 2, midY = CGFloat(side) - CGFloat(minY + maxY + 1) / 2
        return CGRect(
            x: CGFloat(side) / 2 - midX * scale, y: CGFloat(side) / 2 - midY * scale,
            width: CGFloat(side) * scale, height: CGFloat(side) * scale)
    }

    private static func offset(_ u: Float, _ v: Float) -> Int {
        let x = min(side - 1, Int(u * Float(side))), y = min(side - 1, Int(v * Float(side)))
        return (y * side + x) * 4
    }

    private static func color(_ pixels: [UInt8], _ u: Float, _ v: Float) -> SIMD4<Float> {
        color(pixels, at: offset(u, v))
    }

    private static func color(_ pixels: [UInt8], at i: Int) -> SIMD4<Float> {
        SIMD4(Float(pixels[i]), Float(pixels[i + 1]), Float(pixels[i + 2]), Float(pixels[i + 3])) / 255
    }

    // MARK: 主色

    /// 越鲜艳的颜色权重越高，再提亮到适合发光。
    private static func palette(_ pixels: [UInt8], _ dice: inout Dice) -> [SIMD3<Float>] {
        // 每个通道分 8 档，直接用 RGB 的高三位寻址，避免逐个样本查哈希表。
        var bins = [SIMD4<Float>](repeating: .zero, count: 8 * 8 * 8)
        for _ in 0..<2600 {
            let i = offset(dice.next(), dice.next())
            guard pixels[i + 3] > UInt8(0.78 * 255) else { continue }
            let c = color(pixels, at: i)
            let weight = 0.05 + max(c.x, c.y, c.z) - min(c.x, c.y, c.z)
            let key = Int(pixels[i] >> 5) * 64 + Int(pixels[i + 1] >> 5) * 8 + Int(pixels[i + 2] >> 5)
            bins[key] += SIMD4(c.x * weight, c.y * weight, c.z * weight, weight)
        }
        let colors = bins.filter { $0.w > 0 }
            .sorted { ($0.w, $0.x, $0.y) > ($1.w, $1.x, $1.y) }
            .prefix(6)
            .map { SIMD3($0.x, $0.y, $0.z) / $0.w }
            .map { c -> SIMD3<Float> in
                let brightest = c.max()
                // 黑色提不亮，换成冷白，黑白图标也有光。
                if brightest < 0.25 { return [0.72, 0.80, 1] }
                return simd_min(c * max(1, 0.84 / brightest), .one)
            }
        return colors.isEmpty ? [[0.72, 0.80, 1]] : colors
    }

    // MARK: 像素画

    // 每格沿两个方向各采 8 个点，所有图标都用同一组坐标。
    private static let blockSamples = (0..<12).map { cell in
        (0..<8).map { sample in
            let position = Float(cell) / 12 + (Float(sample) + 0.5) / 8 / 12
            return Int(position * Float(side))
        }
    }

    private static func blocks(_ pixels: [UInt8]) -> [Block] {
        let count = blockSamples.count
        var blocks: [Block] = []
        blocks.reserveCapacity(count * count)
        for i in 0..<count * count {
            let x = i % count, y = i / count
            var sum = SIMD4<Float>.zero
            for row in blockSamples[y] {
                for column in blockSamples[x] {
                    sum += color(pixels, at: (row * side + column) * 4)
                }
            }
            guard sum.w > 32 else { continue }
            let corner = SIMD2(Float(x), Float(y)) / Float(count)
            blocks.append(Block(start: corner + 0.5 / Float(count) - 0.5, color: SIMD3(sum.x, sum.y, sum.z) / sum.w))
        }
        return blocks
    }

    // MARK: 碎片

    private static let outline: [SIMD2<Float>] = {
        let corner: Float = 0.23
        var outline: [SIMD2<Float>] = []
        for (k, sign) in [SIMD2<Float>(1, 1), [-1, 1], [-1, -1], [1, -1]].enumerated() {
            for j in 0...7 {
                let a = (Float(k) + Float(j) / 7) * .pi / 2
                outline.append(sign * (0.5 - corner) + SIMD2(cos(a), sin(a)) * corner)
            }
        }
        return outline
    }()

    /// 从圆角方形开始，用随机点切成 Voronoi 碎片，越靠近中心越碎。
    private static func shards(_ pixels: [UInt8], _ dice: inout Dice) -> [Shard] {
        let sites = (0..<46).map { _ -> SIMD2<Float> in
            let a = dice.next() * 2 * .pi, r = pow(dice.next(), 0.62) * 0.78
            return [cos(a) * r, sin(a) * r]
        }
        var result: [Shard] = []
        result.reserveCapacity(sites.count)
        var clipped: [SIMD2<Float>] = []
        for (i, site) in sites.enumerated() {
            var points = outline
            for (j, other) in sites.enumerated() where i != j {
                clip(&points, near: site, awayFrom: other, into: &clipped)
                if points.isEmpty { break }
            }
            guard points.count > 2 else { continue }
            let center = points.reduce(.zero, +) / Float(points.count)
            let angle = atan2(center.y, center.x) + (dice.next() - 0.5) * 0.7
            let edges = points.indices.map { k in
                let middle = (points[k] + points[(k + 1) % points.count]) / 2
                let inner = middle + (center - middle) * 0.12 + 0.5
                return color(pixels, inner.x, inner.y).w
            }
            result.append(
                Shard(
                    points: points, edges: edges, center: center, direction: [cos(angle), sin(angle)],
                    speed: 0.55 + dice.next() * 1.05, spin: (dice.next() - 0.5) * 5,
                    zoom: 0.8 + dice.next() * 0.9, phase: dice.next() * 2 * .pi))
        }
        return result
    }

    private static func clip(
        _ points: inout [SIMD2<Float>], near a: SIMD2<Float>, awayFrom b: SIMD2<Float>, into kept: inout [SIMD2<Float>]
    ) {
        let middle = (a + b) / 2, normal = b - a
        // 大多数分界线不会切到这块碎片，直接复用原来的顶点。
        guard points.contains(where: { simd_dot($0 - middle, normal) > 0 }) else { return }
        // 沿边走一圈，下一条边复用上一个端点到分界线的距离。
        kept.removeAll(keepingCapacity: true)
        kept.reserveCapacity(points.count + 1)
        var p = points[0], d = simd_dot(p - middle, normal)
        for i in 1...points.count {
            let q = points[i == points.count ? 0 : i]
            let e = simd_dot(q - middle, normal)
            if d <= 0 { kept.append(p) }
            if d * e < 0 { kept.append(p + (q - p) * (d / (d - e))) }
            p = q
            d = e
        }
        swap(&points, &kept)
    }
}

/// 固定种子的随机数，同一个应用每次的碎法一致。
struct Dice {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    /// 0 到 1 之间。
    mutating func next() -> Float {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Float((z ^ (z >> 31)) >> 40) / Float(1 << 24)
    }
}
