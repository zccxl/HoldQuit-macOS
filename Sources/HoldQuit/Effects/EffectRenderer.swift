import AppKit
import Metal
import QuartzCore
import simd

/// 与着色器里的 Quad 内存布局一致。
struct EffectQuad {
    var center: SIMD2<Float> = .zero
    var axisX: SIMD2<Float> = .zero
    var axisY: SIMD2<Float> = .zero
    var unused: SIMD2<Float> = .zero
    var color: SIMD4<Float> = .one
    var p: SIMD4<Float> = .zero
    var q: SIMD4<Float> = .zero
    var kind: UInt32 = 0
    var additive: UInt32 = 0
    var pad: SIMD2<UInt32> = .zero

    /// 圆环和光轨。
    var isArc: Bool { kind == 2 || kind == 3 || kind == 15 }
}

struct EffectVertex {
    var position: SIMD2<Float>
    var uv: SIMD2<Float>
    var alpha: Float
    var pad: Float = 0
}

/// 一帧画面：先画 `under`，再画图标碎片，最后画 `over`。
struct EffectFrame {
    var under: [EffectQuad] = []
    var triangles: [EffectVertex] = []
    var over: [EffectQuad] = []
    /// 化成粉末的图标：进度、时间、边长、不透明度。
    var dust: SIMD4<Float>?
}

final class EffectRenderer: Sendable {
    static let shared = EffectRenderer()

    let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let quads: any MTLRenderPipelineState
    private let arcs: any MTLRenderPipelineState
    private let triangles: any MTLRenderPipelineState
    private let dust: any MTLRenderPipelineState
    #if DEBUG
    /// 显卡累计工作的时间。
    @MainActor var gpuSeconds = 0.0
    #endif

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        do {
            let library = try device.makeLibrary(source: EffectShaders.source, options: nil)
            // 抗锯齿都在着色器里按距离算好，不需要多重采样。
            func pipeline(_ name: String, fragment: String) throws -> any MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = library.makeFunction(name: name + "Vertex")
                d.fragmentFunction = library.makeFunction(name: fragment + "Fragment")
                let c = d.colorAttachments[0]!
                c.pixelFormat = .bgra8Unorm
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSource1Alpha
                c.destinationAlphaBlendFactor = .oneMinusSource1Alpha
                return try device.makeRenderPipelineState(descriptor: d)
            }
            quads = try pipeline("quad", fragment: "quad")
            arcs = try pipeline("arc", fragment: "quad")
            triangles = try pipeline("triangle", fragment: "triangle")
            dust = try pipeline("dust", fragment: "triangle")
        } catch {
            LogFile.shared.write("动画初始化失败：\(error.localizedDescription)")
            return nil
        }
    }

    func texture(for prepared: IconArt.Prepared) -> (any MTLTexture)? {
        let side = IconArt.side
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: true)
        guard let texture = device.makeTexture(descriptor: d), let commands = queue.makeCommandBuffer(),
            let blit = commands.makeBlitCommandEncoder()
        else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: prepared.pixels, bytesPerRow: side * 4)
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        commands.commit()
        return texture
    }

    func draw(_ frame: EffectFrame, icon: any MTLTexture, in layer: CAMetalLayer) -> Bool {
        guard let drawable = layer.nextDrawable(), let commands = queue.makeCommandBuffer(),
            encode(frame, icon: icon, to: drawable.texture, side: Float(layer.bounds.width), commands)
        else { return false }
        commands.present(drawable)
        #if DEBUG
        commands.addCompletedHandler { done in
            let seconds = done.gpuEndTime - done.gpuStartTime
            DispatchQueue.main.async { MainActor.assumeIsolated { EffectRenderer.shared?.gpuSeconds += seconds } }
        }
        #endif
        commands.commit()
        return true
    }

    /// 多张缩略图共用渲染目标，一次提交、一次等待。仅从后台或离屏测试调用。
    func images(_ frames: [EffectFrame], icon: any MTLTexture, side: Int, scale: Int) -> [CGImage] {
        let pixels = side * scale
        let row = (pixels * 4 + 255) & ~255
        let stride = row * pixels
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: pixels, height: pixels, mipmapped: false)
        d.usage = .renderTarget
        // Intel/AMD GPU 不支持 shared 纹理。通过共享缓冲区把绘制结果交回 CPU。
        d.storageMode = .private
        guard !frames.isEmpty, let target = device.makeTexture(descriptor: d),
            let output = device.makeBuffer(length: stride * frames.count, options: .storageModeShared),
            let commands = queue.makeCommandBuffer() else { return [] }
        for (index, frame) in frames.enumerated() {
            guard encode(frame, icon: icon, to: target, side: Float(side), commands),
                let blit = commands.makeBlitCommandEncoder() else { return [] }
            blit.copy(
                from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
                sourceSize: MTLSize(width: pixels, height: pixels, depth: 1),
                to: output, destinationOffset: index * stride, destinationBytesPerRow: row, destinationBytesPerImage: stride)
            blit.endEncoding()
        }
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return [] }

        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little)
        return frames.indices.compactMap { index in
            let bytes = Data(bytes: output.contents().advanced(by: index * stride), count: stride)
            guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
            return CGImage(
                width: pixels, height: pixels, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider,
                decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }

    private func encode(
        _ frame: EffectFrame, icon: any MTLTexture, to target: any MTLTexture, side: Float, _ commands: any MTLCommandBuffer
    ) -> Bool {
        let pass = MTLRenderPassDescriptor()
        let color = pass.colorAttachments[0]!
        color.texture = target
        color.loadAction = .clear
        color.clearColor = MTLClearColor()
        color.storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        defer { encoder.endEncoding() }

        var info = SIMD2<Float>(side / 2, side / Float(target.width))
        encoder.setVertexBytes(&info, length: MemoryLayout.size(ofValue: info), index: 1)
        encoder.setFragmentBytes(&info, length: MemoryLayout.size(ofValue: info), index: 1)
        encoder.setFragmentTexture(icon, index: 0)

        func drawQuads(_ list: [EffectQuad]) -> Bool {
            guard !list.isEmpty else { return true }
            let length = list.count * MemoryLayout<EffectQuad>.stride
            // Metal 可直接复制小于 4 KiB 的临时数据，省下每帧为小批次创建缓冲区的开销。
            if length < 4096 {
                encoder.setVertexBytes(list, length: length, index: 0)
                encoder.setFragmentBytes(list, length: length, index: 0)
            } else {
                guard let buffer = buffer(list) else { return false }
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.setFragmentBuffer(buffer, offset: 0, index: 0)
            }
            // 前后顺序不能变，所以把连续的同类图形并成一批。
            var start = 0
            while start < list.count {
                let isArc = list[start].isArc
                var end = start + 1
                while end < list.count, list[end].isArc == isArc { end += 1 }
                encoder.setRenderPipelineState(isArc ? arcs : quads)
                encoder.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: isArc ? 82 : 4, instanceCount: end - start,
                    baseInstance: start)
                start = end
            }
            return true
        }
        guard drawQuads(frame.under) else { return false }
        if !frame.triangles.isEmpty {
            guard let buffer = buffer(frame.triangles) else { return false }
            encoder.setRenderPipelineState(triangles)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: frame.triangles.count)
        }
        if var info = frame.dust {
            encoder.setRenderPipelineState(dust)
            encoder.setVertexBytes(&info, length: MemoryLayout.size(ofValue: info), index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 72 * 72)
        }
        return drawQuads(frame.over)
    }

    private func buffer<T: BitwiseCopyable>(_ list: [T]) -> (any MTLBuffer)? {
        device.makeBuffer(bytes: list, length: MemoryLayout<T>.stride * list.count, options: .storageModeShared)
    }
}
