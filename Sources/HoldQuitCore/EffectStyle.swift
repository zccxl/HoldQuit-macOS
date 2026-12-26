import Foundation
import simd

package enum EffectStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case shatter, slash, hole, warp, lightning, burn, dust, crt
    /// 进度条明显的几种。
    case charge, overload, flood, lock, fuse, pixel

    package var id: Self { self }
    package var title: String {
        switch self {
        case .shatter: "碎裂"
        case .hole: "黑洞"
        case .crt: "关机"
        case .slash: "斩击"
        case .warp: "跃迁"
        case .lightning: "雷击"
        case .burn: "燃烧"
        case .dust: "消散"
        case .charge: "充能"
        case .overload: "过载"
        case .flood: "灌注"
        case .lock: "锁定"
        case .fuse: "引信"
        case .pixel: "像素"
        }
    }
    package var displayName: String {
        let english = switch self {
        case .crt: "CRT"
        case .lock: "Lock-on"
        case .hole: "Black Hole"
        default: rawValue.capitalized
        }
        return tr(title, english)
    }

    /// 按满之后那一下的时长。
    package var burstDuration: Double {
        switch self {
        case .crt: 0.46
        case .shatter, .hole, .warp: 0.52
        case .slash, .lightning, .charge, .overload: 0.6
        case .flood, .lock, .fuse, .pixel: 0.7
        case .burn, .dust: 0.75
        }
    }
    /// 画布中心到边缘的距离，以图标边长为单位。够用就好，画布越小越省。
    package var reach: Double {
        switch self {
        case .shatter: 2.7
        case .warp, .lightning, .dust: 2.4
        case .hole, .slash, .charge, .overload, .flood, .fuse, .pixel: 2.2
        case .lock: 2.1
        case .crt, .burn: 2
        }
    }
    /// 设置里的预览图中图标的边长。带进度条的画小一点，把进度条也露出来。
    package var previewSize: Float {
        switch self {
        case .lock: 24
        case .charge, .overload, .fuse, .pixel: 28
        default: 34
        }
    }
    /// 设置里的预览图取最能看出特点的一刻。
    package var highlight: EffectMoment {
        switch self {
        case .shatter: .burst(0.16)
        case .hole: .hold(0.8)
        case .crt: .hold(0.95)
        case .slash: .burst(0.3)
        case .warp: .hold(0.9)
        case .lightning: .hold(1)
        case .burn: .hold(0.9)
        case .dust: .burst(0.28)
        case .charge, .overload, .fuse: .hold(0.7)
        case .flood: .hold(0.55)
        case .lock: .hold(0.85)
        case .pixel: .hold(0.6)
        }
    }
}

/// 动画进行到哪里，数值都是 0 到 1。
package enum EffectMoment: Sendable {
    case hold(Float)
    case burst(Float)
}
