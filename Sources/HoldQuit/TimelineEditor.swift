import HoldQuitCore
import SwiftUI

private extension EffectManifest.Property {
    var title: String {
        switch self {
        case .progress: tr("动画进度", "Progress")
        case .scale: tr("缩放", "Scale")
        case .opacity: tr("透明度", "Opacity")
        case .radius: tr("半径", "Radius")
        case .width: tr("线宽", "Width")
        }
    }
}

private extension EffectManifest.Curve {
    var title: String {
        switch self {
        case .linear: tr("线性", "Linear")
        case .easeIn: tr("缓入", "Ease in")
        case .easeOut: tr("缓出", "Ease out")
        case .easeInOut: tr("缓入缓出", "Ease in/out")
        case .step: tr("阶跃", "Step")
        }
    }
}

struct TimelineEditor: View {
    typealias Track = EffectManifest.Track
    typealias Property = EffectManifest.Property
    @Binding var layers: [EffectManifest.Layer]
    @Binding var playhead: Float
    @State private var selectedLayer = 0
    @State private var selectedProperty: Property = .scale

    private var index: Int { min(selectedLayer, layers.count - 1) }
    private var layer: EffectManifest.Layer { layers[index] }
    private var property: Property { layer.properties.contains(selectedProperty) ? selectedProperty : .progress }
    private var stored: Track? { layer.track(property) }
    private var track: Track { stored ?? layer.baseTrack(property) }
    private var frameIndex: Int? { track.frames.firstIndex { abs($0.time - playhead) < 0.0001 } }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Picker(tr("图层", "Layer"), selection: Binding(get: { index }, set: { next in
                    guard layers.indices.contains(next) else { return }
                    selectedLayer = next
                    selectedProperty = layers[next].tracks?.first?.property ?? (layers[next].type == .icon ? .scale : .progress)
                })) {
                    ForEach(Array(layers.enumerated()), id: \.offset) { i, item in
                        Text("\(i + 1) · \(item.type.title)" + (item.tracks?.isEmpty == false ? " ◆" : "")).tag(i)
                    }
                }
                Picker(tr("属性", "Property"), selection: Binding(get: { property }, set: { selectedProperty = $0 })) {
                    ForEach(layer.properties, id: \.self) { option in
                        Text(option.title + (layer.track(option) == nil ? "" : " ◆")).tag(option)
                    }
                }
                .labelsHidden()
                .frame(width: 132)
                Button(tr("添加关键帧", "Add Keyframe"), systemImage: "plus.diamond") { add() }
                    .disabled(track.frames.contains { abs($0.time - playhead) < 0.00999 } || track.frames.count >= Track.limit)
                Button(tr("重置轨道", "Reset Track")) { layers[index].setTrack(nil, for: property) }
                    .disabled(stored == nil)
            }
            HStack(spacing: 16) {
                VStack(spacing: 5) {
                    graph.frame(height: 68).padding(.trailing, 50)
                    HStack(spacing: 8) {
                        Slider(value: $playhead, in: 0...1, step: 0.01) { Text(tr("时间轴", "Timeline")) }
                            .labelsHidden()
                        Text("\(Int((playhead * 100).rounded()))%").monospacedDigit().frame(width: 42)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    if let i = frameIndex {
                        let frame = track.frames[i]
                        HStack {
                            Text(tr("数值", "Value"))
                            Slider(value: Binding(get: { frame.value }, set: { value in
                                update(i) { $0.value = value }
                            }), in: property.range, step: property == .width ? 0.001 : 0.01)
                            .accessibilityLabel(tr("关键帧数值", "Keyframe value"))
                            Text(String(format: "%.3f", frame.value)).monospacedDigit()
                        }
                        if i + 1 < track.frames.count {
                            Picker(tr("到下一帧", "To next"), selection: Binding(get: { frame.easing }, set: { curve in
                                update(i) { $0.easing = curve }
                            })) {
                                ForEach(EffectManifest.Curve.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                        }
                        if i > 0 && i + 1 < track.frames.count {
                            HStack {
                                Stepper(tr("时间", "Time"), onIncrement: { move(i, 0.01) }, onDecrement: { move(i, -0.01) })
                                Button(tr("删除帧", "Remove")) {
                                    var next = track
                                    next.frames.remove(at: i)
                                    layers[index].setTrack(next, for: property)
                                }
                            }
                        }
                    } else {
                        Text(tr("拖动时间轴，点菱形编辑关键帧。", "Scrub the timeline or click a diamond to edit a keyframe."))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 225, height: 101, alignment: .leading)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .onAppear {
            selectedLayer = layers.firstIndex { $0.tracks?.isEmpty == false }
                ?? layers.firstIndex { $0.type == .icon } ?? 0
            selectedProperty = layer.tracks?.first?.property ?? (layer.type == .icon ? .scale : .progress)
        }
    }

    private var graph: some View {
        let current = track
        let limits = property.range
        return Canvas { context, size in
            func point(_ t: Float, _ value: Float) -> CGPoint {
                let normalized = (value - limits.lowerBound) / (limits.upperBound - limits.lowerBound)
                return CGPoint(x: 8 + CGFloat(t) * (size.width - 16), y: 8 + CGFloat(1 - normalized) * (size.height - 16))
            }
            var path = Path()
            for n in 0...200 {
                let time = Float(n) / 200
                let p = point(time, current.sample(time))
                if n == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            context.stroke(path, with: .color(.accentColor), lineWidth: 2)
            let x = point(playhead, 0).x
            context.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.primary))
            for frame in current.frames {
                let p = point(frame.time, frame.value)
                let diamond = Path { path in
                    path.move(to: CGPoint(x: p.x, y: p.y - 6))
                    path.addLine(to: CGPoint(x: p.x + 6, y: p.y))
                    path.addLine(to: CGPoint(x: p.x, y: p.y + 6))
                    path.addLine(to: CGPoint(x: p.x - 6, y: p.y))
                    path.closeSubpath()
                }
                context.fill(diamond, with: .color(abs(playhead - frame.time) < 0.0001 ? .primary : .accentColor))
            }
        }
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            GeometryReader { proxy in
                Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { event in
                    let t = Float((event.location.x - 8) / max(1, proxy.size.width - 16))
                    let nearest = current.frames.min { abs($0.time - t) < abs($1.time - t) }
                    if let nearest, abs(nearest.time - t) < 0.019 {
                        playhead = nearest.time
                    } else {
                        playhead = min(1, max(0, (t * 100).rounded() / 100))
                    }
                })
            }
        }
    }

    private func add() {
        var next = track
        guard next.frames.count < Track.limit, next.frames.allSatisfy({ abs($0.time - playhead) >= 0.00999 }),
            let i = next.frames.firstIndex(where: { $0.time > playhead }) else { return }
        let value = next.sample(playhead)
        next.frames.insert(.init(time: playhead, value: value), at: i)
        layers[index].setTrack(next, for: property)
    }

    private func update(_ i: Int, _ change: (inout EffectManifest.Keyframe) -> Void) {
        var next = track
        guard next.frames.indices.contains(i) else { return }
        change(&next.frames[i])
        layers[index].setTrack(next, for: property)
    }

    private func move(_ i: Int, _ delta: Float) {
        guard i > 0, i + 1 < track.frames.count else { return }
        let next = ((playhead + delta) * 100).rounded() / 100
        guard next - track.frames[i - 1].time >= 0.00999, track.frames[i + 1].time - next >= 0.00999 else { return }
        update(i) { $0.time = next }
        playhead = next
    }
}
