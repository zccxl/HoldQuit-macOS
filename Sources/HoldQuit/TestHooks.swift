#if DEBUG
import AppKit
import HoldQuitCore

/// 只在调试版里存在，供 scripts/e2e.sh 使用：改用没有实际功能的按键，
/// 并且只对测试应用生效，这样测试绝不会退出正在使用的应用。
enum TestHooks {
    private static let env = ProcessInfo.processInfo.environment
    static let quitKeyCode = env["HOLDQUIT_TEST_KEYCODE"].flatMap(Int64.init)
    private static let onlyTarget = env["HOLDQUIT_TEST_TARGET"]

    static let recordsFrames = env["HOLDQUIT_TEST_PLAY"] != nil
    static let usesDarkAppearance = env["HOLDQUIT_TEST_DARK"] != nil
    static let reducesMotion = env["HOLDQUIT_TEST_CALM"] != nil

    /// 只看其中几种动画，用逗号隔开，不写就是全部。
    private static let styles: [EffectManifest] = {
        var catalog = EffectCatalog()
        catalog.loadBuiltins(in: EffectLibrary.builtinDirectory)
        guard let names = env["HOLDQUIT_TEST_STYLES"] else { return catalog.builtins }
        return names.split(separator: ",").compactMap { catalog.find(String($0)) }
    }()

    static func allows(_ target: HoldMachine.Target) -> Bool {
        onlyTarget == nil || target.isSelf || target.bundleID == onlyTarget
    }

    /// 把每种动画在屏幕中央各播两遍，打印掉帧情况后退出。
    @MainActor static func playEffects() -> Bool {
        guard env["HOLDQUIT_TEST_PLAY"] != nil else { return false }
        guard EffectRenderer.shared != nil else { fatalError("着色器没有编译成功，原因见日志") }
        let hud = HUD()
        Task {
            func megabytes() -> Int {
                var info = rusage_info_v4()
                _ = withUnsafeMutablePointer(to: &info) {
                    $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
                }
                return Int(info.ri_phys_footprint / 1_048_576)
            }
            hud.prepare(for: .current)
            try? await Task.sleep(for: .seconds(0.5))
            print("启动后内存 \(megabytes()) MB")
            for size in [HUDSize.medium, .large] {
                for style in styles {
                    hud.apply(style: style, size: size)
                    hud.view.frames = []
                    EffectRenderer.shared?.gpuSeconds = 0
                    let cpu = cpuSeconds()
                    hud.preview(duration: 0.3)
                    try? await Task.sleep(for: .seconds(0.5))
                    let peak = megabytes()
                    try? await Task.sleep(for: .seconds(0.8))
                    let frames = hud.view.frames
                    let gaps = zip(frames.dropFirst(), frames).map { $0.at - $1.at }
                    guard !gaps.isEmpty else {
                        print(size.title, style.name, "显示帧不足")
                        exit(1)
                    }
                    let usual = gaps.sorted()[gaps.count / 2], late = gaps.filter { $0 > usual * 1.5 }.count
                    let costs = frames.map(\.cost)
                    print("  播一遍共用 CPU \(ms(cpuSeconds() - cpu)) 毫秒，显卡 \(ms(EffectRenderer.shared?.gpuSeconds)) 毫秒")
                    print(
                        size.title, style.name, "\(frames.count) 帧，每帧 \(ms(usual)) 毫秒，迟到 \(late) 帧，最长间隔 \(ms(gaps.max()))，",
                        "绘制平均 \(ms(costs.reduce(0, +) / Double(max(1, costs.count))))，最慢 \(ms(costs.max()))，播放中内存 \(peak) MB，停下后 \(megabytes()) MB",
                        hud.view.isIdle ? "" : "没有停下")
                }
            }
            exit(0)
        }
        NSApp.run()
        return true
    }

    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }

    private static func ms(_ seconds: Double?) -> String { String(format: "%.1f", (seconds ?? 0) * 1000) }

    /// 把每种动画的关键时刻画成一张图，不用在屏幕上播放也能检查。
    /// 上半张是深色背景，下半张是浅色背景，每行一种动画。
    @MainActor static func renderSnapshots() -> Bool {
        guard let folder = env["HOLDQUIT_TEST_SNAPSHOTS"] else { return false }
        let moments: [EffectMoment] = [
            .hold(0.3), .hold(0.65), .hold(0.95), .burst(0.04), .burst(0.12), .burst(0.28), .burst(0.45), .burst(0.7),
        ]
        let side = Int(env["HOLDQUIT_TEST_SIDE"] ?? "") ?? 230, size = Float(side) / 5.4 * 1.6
        for path in (env["HOLDQUIT_TEST_ICONS"] ?? "").split(separator: ":").map(String.init) {
            let name = URL(filePath: path).deletingPathExtension().lastPathComponent
            let begun = CACurrentMediaTime()
            guard let renderer = EffectRenderer.shared else { fatalError("着色器没有编译成功，原因见日志") }
            guard let icon = EffectIcon(path.hasSuffix(".png") ? NSImage(contentsOfFile: path)! : NSWorkspace.shared.icon(forFile: path), seed: name)
            else { return true }
            print(name, "素材 \(Int((CACurrentMediaTime() - begun) * 1000)) 毫秒", icon.art.palette.map { "\($0)" }.first ?? "")
            let rows = styles.count
            let width = side * moments.count, height = side * rows * 2
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return true }
            for half in 0..<2 {
                context.setFillColor(gray: half == 0 ? 0.96 : 0.13, alpha: 1)
                context.fill(CGRect(x: 0, y: half * side * rows, width: width, height: side * rows))
                for (row, style) in styles.enumerated() {
                    for (column, moment) in moments.enumerated() {
                        let frame = EffectScene.frame(style, moment, art: icon.art, size: size, time: 0.37)
                        guard let image = renderer.images([frame], icon: icon.texture, side: side, scale: 1).first else { continue }
                        let y = half * side * rows + (rows - 1 - row) * side
                        context.draw(image, in: CGRect(x: column * side, y: y, width: side, height: side))
                    }
                }
            }
            if let image = context.makeImage() {
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(filePath: folder).appending(path: "\(name).png"))
            }
        }
        return true
    }
}
#endif
