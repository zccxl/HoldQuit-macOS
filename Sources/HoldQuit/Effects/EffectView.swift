import HoldQuitCore
import AppKit
import Metal
import QuartzCore

/// 一个应用的动画素材，切到前台时就准备好。
struct EffectIcon {
    let art: IconArt
    let texture: any MTLTexture

    init?(_ prepared: IconArt.Prepared) {
        guard let texture = EffectRenderer.shared?.texture(for: prepared) else { return nil }
        self.art = prepared.art
        self.texture = texture
    }

    /// 预热时把缩略层一起写进纹理，避免为没有播放动画的应用启动 GPU 命令。
    init?(prewarming prepared: consuming IconArt.Prepared) {
        guard let device = EffectRenderer.shared?.device else { return nil }
        let side = IconArt.side
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: true)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }

        art = prepared.art
        var pixels = prepared.pixels
        pixels.withUnsafeMutableBytes { bytes in
            for level in 0..<texture.mipmapLevelCount {
                let width = side >> level
                if level > 0 { Self.downsample(bytes, to: width) }
                texture.replace(
                    region: MTLRegionMake2D(0, 0, width, width), mipmapLevel: level,
                    withBytes: bytes.baseAddress!, bytesPerRow: width * 4)
            }
        }
        self.texture = texture
    }

    /// 预乘 RGBA 的 2×2 均值原地写回。每次读取两行中相邻的两个像素，写入位置始终在它们之前。
    private static func downsample(_ bytes: UnsafeMutableRawBufferPointer, to width: Int) {
        let rowBytes = width * 2 * 4
        for y in 0..<width {
            for x in 0..<width {
                let i = y * 2 * rowBytes + x * 8
                let top = bytes.loadUnaligned(fromByteOffset: i, as: SIMD8<UInt8>.self)
                let bottom = bytes.loadUnaligned(fromByteOffset: i + rowBytes, as: SIMD8<UInt8>.self)
                let columns = SIMD8<UInt16>(truncatingIfNeeded: top) &+ SIMD8<UInt16>(truncatingIfNeeded: bottom)
                let sum = columns.lowHalf &+ columns.highHalf
                // 恰好一半时舍入到偶数，避免多级缩小后整体变亮。
                let rounding = (sum &>> 2) & 1
                let average = SIMD4<UInt8>(truncatingIfNeeded: (sum &+ 1 &+ rounding) &>> 2)
                bytes.storeBytes(of: average, toByteOffset: (y * width + x) * 4, as: SIMD4<UInt8>.self)
            }
        }
    }

    @MainActor init?(_ image: NSImage, seed: String) {
        guard let bitmap = IconArt.bitmap(image) else { return nil }
        self.init(IconArt.Prepared(icon: bitmap, seed: seed))
    }

    @MainActor static var sampleImage: NSImage {
        NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
    }
}

/// 屏幕正中央的动画。只在播放时运行，播完就停下。
@MainActor
final class EffectView: NSView {
    private enum Phase {
        case idle
        case hold(Double)
        case burst
        /// 松早了：从按到的进度弹回原样，再显示文字。
        case back(Float)
        /// 静止的图标加文字，持续指定的秒数。
        case still(Double)
        case leaving
    }

    var style = EffectManifest(preset: .shatter)
    var iconSize: CGFloat = 150
    var onIdle: () -> Void = {}

    var isIdle: Bool { if case .idle = phase { true } else { false } }
    var isBursting: Bool { if case .burst = phase { true } else { false } }

    /// 画布有几十兆，只在播放时存在。
    private var metal: CAMetalLayer?
    private let capsule = MessageView()
    private let progressBar = NSProgressIndicator()
    private var holdMessage = ""
    private var calm = false
    private var icon: EffectIcon?
    private var phase = Phase.idle
    private var startedAt = 0.0
    private var progress: Float = 0
    /// 图标已经静止并且画好了，后面只改透明度，不用重画。
    private var isSettled = false
    private var link: CADisplayLink?
    private var resumeTimer: Timer?
    private var afterBurst: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        addSubview(capsule)
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.isHidden = true
        addSubview(progressBar)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: 播放

    func hold(_ icon: EffectIcon?, message: String, duration: Double, startedAt: Double) {
        self.icon = icon
        holdMessage = message
        calm = isCalm
        if icon == nil { capsule.setText(message, scale: iconSize / 150) }
        start(.hold(duration), at: startedAt)
    }

    func supply(_ icon: EffectIcon) {
        guard case .hold = phase, self.icon == nil else { return }
        self.icon = icon
        isSettled = false
        layoutContents()
        draw(at: CACurrentMediaTime())
    }

    func burst() {
        if icon == nil { capsule.setText(tr("已按满", "Hold complete"), scale: iconSize / 150) }
        start(.burst, reuseStill: calm && isSettled)
    }

    func bounceBack(_ message: String) {
        capsule.setText(message, scale: iconSize / 150)
        start(.back(max(progress, 0.1)))
    }

    /// 正在炸开时先等它播完。
    func show(_ message: String, icon: EffectIcon?, seconds: Double) {
        guard !isBursting else {
            afterBurst = { [weak self] in self?.show(message, icon: icon, seconds: seconds) }
            return
        }
        self.icon = icon
        capsule.setText(message, scale: iconSize / 150)
        start(.still(seconds))
    }

    func leave() {
        if !isIdle { start(.leaving) }
    }

    func reset() {
        afterBurst = nil
        stop()
    }

    private func start(_ phase: Phase, at start: Double = CACurrentMediaTime(), reuseStill: Bool = false) {
        self.phase = phase
        startedAt = start
        afterBurst = nil
        isSettled = reuseStill
        progressBar.isHidden = true
        layoutContents()
        if link == nil {
            link = displayLink(target: self, selector: #selector(tick))
            // 高刷屏上隔一帧画一次，看着仍然流畅，占用减半。60Hz 的屏幕不受影响。
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: 48, maximum: 80, preferred: 72)
            link?.add(to: .main, forMode: .common)
        }
        setRefreshing(true)
        draw(at: CACurrentMediaTime())
    }

    private func stop() {
        let next = afterBurst
        afterBurst = nil
        phase = .idle
        setRefreshing(false)
        progressBar.isHidden = true
        icon = nil
        progress = 0
        if let next { return next() }
        metal?.removeFromSuperlayer()
        metal = nil
        onIdle()
    }

    private func setRefreshing(_ active: Bool) {
        resumeTimer?.invalidate()
        resumeTimer = nil
        link?.isPaused = !active
    }

    /// 图标和文字都静止后暂停逐帧回调，提前两帧恢复，淡出仍按阶段开始时间计算。
    private func pauseUntilFade(at offset: Double) {
        guard let link, resumeTimer == nil else { return }
        let delay = startedAt + offset - CACurrentMediaTime() - 2 * link.duration
        guard delay > 0.05 else { return }
        link.isPaused = true
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.setRefreshing(true) }
        }
        resumeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        #if DEBUG
        let begun = CACurrentMediaTime()
        draw(at: link.targetTimestamp)
        if TestHooks.recordsFrames {
            frames.append((link.targetTimestamp, CACurrentMediaTime() - begun, link.duration))
        }
        #else
        draw(at: link.targetTimestamp)
        #endif
    }

    #if DEBUG
    /// 每一帧的显示时间、绘制耗时和屏幕的刷新间隔，用来检查有没有掉帧。
    var frames: [(at: Double, cost: Double, interval: Double)] = []
    #endif

    // MARK: 每一帧

    private func draw(at now: Double) {
        let s = Float(max(0, now - startedAt)), size = Float(iconSize), reach = Float(bounds.width) / 2 / size
        let time = Float(now.truncatingRemainder(dividingBy: 1000))
        var opacity: Float = 1, textAlpha: Float = 0
        var build: (IconArt) -> EffectFrame = { EffectScene.still(art: $0, size: size, scale: 1, alpha: 1) }

        switch phase {
        case .idle:
            return
        case .hold(let duration):
            // 异常丢失终止回调时，停止请求新帧。
            guard s < Float(duration) + 1 else { return stop() }
            let p = min(1, s / Float(duration))
            progress = p
            opacity = min(1, 0.4 + s / 0.05)
            if icon == nil || calm {
                textAlpha = icon == nil ? 1 : 0
                progressBar.doubleValue = Double(p)
                progressBar.isHidden = false
            } else {
                progressBar.isHidden = true
            }
            if !calm { build = { [style] in EffectScene.frame(style, .hold(p), art: $0, size: size, time: time, reach: reach) } }
        case .burst:
            let b = s / Float(calm ? 0.16 : style.burstDuration)
            guard b < 1 else { return stop() }
            if calm || icon == nil {
                textAlpha = icon == nil ? 1 : 0
                opacity = 1 - b
            } else {
                build = { [style] in EffectScene.frame(style, .burst(b), art: $0, size: size, time: time, reach: reach) }
            }
        case .back(let from):
            guard s < 1.4 else { return stop() }
            opacity = 1 - ramp(1.2, 1.4, s)
            textAlpha = ramp(0.05, 0.2, s)
            if s >= 0.2, isSettled || icon == nil { pauseUntilFade(at: 1.2) }
            if !calm, s < 0.5 {
                let swing = abs(from * exp(-13 * s) * cos(26 * s))
                build = { [style] in
                    EffectScene.frame(style, .hold(swing), art: $0, size: size, time: time, reach: reach, shadow: ramp(0, 0.5, s))
                }
            }
        case .still(let seconds):
            let end = Float(seconds)
            guard s < end + 0.2 else { return stop() }
            opacity = ramp(0, 0.16, s) * (1 - ramp(end, end + 0.2, s))
            textAlpha = 1
            if s >= 0.16, isSettled || icon == nil { pauseUntilFade(at: seconds) }
            let scale = calm ? 1 : 1 + 0.14 * exp(-9 * s) * cos(20 * s)
            build = { EffectScene.still(art: $0, size: size, scale: scale, alpha: 1) }
        case .leaving:
            guard s < 0.12 else { return stop() }
            fade(metal: 1 - s / 0.12, text: min(Float(capsule.alphaValue), 1 - s / 0.12))
            return
        }

        fade(metal: opacity, text: textAlpha * opacity)
        guard !isSettled else { return }
        switch phase {
        case .hold, .burst: isSettled = calm
        case .back: isSettled = calm || s >= 0.5
        case .still: isSettled = calm || s >= 0.8
        default: break
        }
        if let icon, let metal, let renderer = EffectRenderer.shared {
            if !renderer.draw(build(icon.art), icon: icon.texture, in: metal) {
                self.icon = nil
                self.metal?.removeFromSuperlayer()
                self.metal = nil
                if case .hold = phase { capsule.setText(holdMessage, scale: iconSize / 150) }
                if case .burst = phase { capsule.setText(tr("已按满", "Hold complete"), scale: iconSize / 150) }
                layoutContents()
                isSettled = false
                draw(at: now)
            }
        }
    }

    /// 系统打开了“减弱动态效果”时，只淡入淡出图标。
    private var isCalm: Bool {
        #if DEBUG
        if TestHooks.reducesMotion { return true }
        #endif
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func fade(metal opacity: Float, text: Float) {
        guard metal?.opacity != opacity || Float(capsule.alphaValue) != text else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metal?.opacity = opacity
        capsule.alphaValue = CGFloat(text)
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if !isIdle {
            isSettled = false
            layoutContents()
            setRefreshing(true)
        }
    }

    private func makeCanvas() -> CAMetalLayer {
        let canvas = CAMetalLayer()
        canvas.isOpaque = false
        canvas.pixelFormat = .bgra8Unorm
        canvas.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        canvas.device = EffectRenderer.shared?.device
        layer?.insertSublayer(canvas, at: 0)
        metal = canvas
        return canvas
    }

    private func canvasFrame(_ canvas: CAMetalLayer) -> CGRect {
        switch phase {
        case .leaving: return canvas.frame
        case .still: break
        default: if !calm { return bounds }
        }
        // 静止提示和减弱动态效果只画图标与投影，给最大回弹留出余量，按整点对齐。
        let inset = max(0, (bounds.width / 2 - iconSize).rounded(.down))
        return bounds.insetBy(dx: inset, dy: inset)
    }

    private func layoutContents() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = window?.backingScaleFactor ?? 2
        if icon != nil {
            let canvas = metal ?? makeCanvas()
            let frame = canvasFrame(canvas)
            canvas.frame = frame
            canvas.contentsScale = scale
            canvas.drawableSize = CGSize(width: frame.width * scale, height: frame.height * scale)
        } else {
            metal?.removeFromSuperlayer()
            metal = nil
        }
        CATransaction.commit()

        let size = capsule.frame.size
        let bottom = icon == nil ? bounds.midY - size.height / 2 : bounds.midY - iconSize * 0.74 - size.height
        capsule.setFrameOrigin(NSPoint(x: (bounds.midX - size.width / 2).rounded(), y: bottom.rounded()))
        let width = min(bounds.width - 30, max(160, iconSize * 1.3))
        let y = icon == nil ? bottom - 24 : bounds.midY - iconSize * 0.8
        progressBar.frame = NSRect(x: bounds.midX - width / 2, y: y, width: width, height: 16)
    }
}

/// 图标下面的文字。底色固定为深色，盖在任何内容上都看得清。
@MainActor
private final class MessageView: NSView {
    private let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = CGColor(srgbRed: 0.047, green: 0.051, blue: 0.078, alpha: 0.88)
        layer?.cornerCurve = .continuous
        label.textColor = .white
        label.alignment = .center
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byTruncatingTail
        alphaValue = 0
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setText(_ text: String, scale: CGFloat) {
        let font = max(13, 15 * scale)
        label.font = .systemFont(ofSize: font, weight: .semibold)
        label.stringValue = text
        label.sizeToFit()
        let inset = NSSize(width: font * 1.15, height: font * 0.6)
        if let parent = superview {
            label.setFrameSize(NSSize(width: min(label.frame.width, max(1, parent.bounds.width - 2 * inset.width - 16)), height: label.frame.height))
        }
        label.setFrameOrigin(NSPoint(x: inset.width, y: inset.height))
        let height = label.frame.height + inset.height * 2
        setFrameSize(NSSize(width: label.frame.width + inset.width * 2, height: height))
        layer?.cornerRadius = text.contains("\n") ? font * 1.1 : height / 2
    }
}
